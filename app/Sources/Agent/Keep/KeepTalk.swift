import Foundation

/// 整理收藏时和 AI 来回（知识库第 42 张）：每一步要的都是一个 JSON。读不出来、要紧的格子空着，说缺什么再要一回；说太长了，材料减半再来一回。
/// 说到一半会话没了的，另开一段：fresh 是这一问前面什么都没说过，要把开头那条一起带上
struct KeepTalk: Sendable {
    /// 交来的不合用：缺什么，说给它听
    struct Miss: Error { let why: String }

    private var side: SideTalk
    private var isOpen = false
    private var room: Int

    init(library: Library, line: AssistantRecords.Line, asker: any AIAsker, room: Int) {
        (side, self.room) = (SideTalk(library: library, line: line, asker: asker), room)
    }

    /// text 是要说的话：给的是材料一共带多少字、是不是 fresh
    mutating func want<Answer: Sendable>(_ did: AssistantHands.Did, _ text: @Sendable (Int, Bool) async -> String,
                                         read: @Sendable (KeepFields) throws -> Answer) async -> Result<Answer, AIClient.Failure> {
        var retried = (fresh: false, shorter: false)
        while true {
            let fresh = !isOpen
            if fresh, let failure = await side.open(KeepScript.rules) { return .failure(failure) }
            isOpen = true
            let result = await asked(did, await text(room, fresh), read)
            guard case .failure(let failure) = result, !Task.isCancelled else { return result }
            if failure.reach == .shorter, !retried.shorter {
                (retried.shorter, room) = (true, room / 2)
            } else if !fresh, !retried.fresh, failure.reach == .unsure, failure.temporary == nil {
                retried.fresh = true
            } else {
                return result
            }
            await close()
        }
    }

    private mutating func asked<Answer: Sendable>(_ did: AssistantHands.Did, _ text: String,
                                                  _ read: @Sendable (KeepFields) throws -> Answer) async -> Result<Answer, AIClient.Failure> {
        var text = text, did = did
        for left in [1, 0] {
            switch await side.ask(text, did: did, { _ in }) {
            case .failure(let failure): return .failure(failure)
            case .success(let reply):
                do {
                    guard let fields = KeepFields(reply: reply) else { throw Miss(why: "没有读到 JSON，或者里面的引号、括号没有配上") }
                    return .success(try read(fields))
                } catch let miss as Miss where left > 0 {
                    text = "刚才交的不能用：\(miss.why)。改好，整个 JSON 重新交一遍，前后不写别的字。"
                    did.seen = []
                } catch {
                    AgentLog.write("整理收藏：模型交的读不出来：\((error as? Miss)?.why ?? "\(error)")")
                }
            }
        }
        return .failure(.init(message: "模型的回复格式有误，已停止。请再试一次，或换一个模型"))
    }

    mutating func close() async {
        await side.close()
        isOpen = false
    }
}

/// 它交来的一个 JSON，一格一格取。格子写成别的样子（一个字符串当一串、数字当字）的照样认
struct KeepFields: Sendable {
    let raw: JSONValue
    /// 写给用户看的格子里带着收藏的编号（他不认得）的，换成名字：编号 → 是谁的、叫什么
    var names: [String: String] = [:]

    init(_ raw: JSONValue, names: [String: String] = [:]) { (self.raw, self.names) = (raw, names) }

    func naming(_ materials: [(key: String, name: String)]) -> KeepFields {
        .init(raw, names: Dictionary(materials.map { ($0.key, $0.name) }, uniquingKeysWith: { a, _ in a }))
    }

    init?(reply: String) {
        guard let open = reply.firstIndex(of: "{"), let close = reply.lastIndex(of: "}"), open < close,
              let raw = MendedJSON.parse(String(reply[open...close])), raw.isObject else { return nil }
        self.raw = raw
    }

    /// 照抄的一格（编号、表里的名字）：换行、连着的空格并成一个
    func text(_ key: String) -> String { Self.line(raw[key], .max) }
    /// 写给用户看的一格。most 是最多留多少字
    func text(_ key: String, most: Int) -> String {
        var text = Self.line(raw[key], .max)
        for (key, name) in names {
            text = text.replacing(key, with: name)
            // 只写了斜杠后面那一截的。太短的会撞上别的数，不换
            if let bare = key.split(separator: "/").last, bare.count >= 8 { text = text.replacing(bare, with: name) }
        }
        return text.count > most ? text.prefix(most - 1) + "…" : text
    }
    /// 换行照留
    func whole(_ key: String) -> String { (raw[key].string ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }

    func texts(_ key: String, most: Int = .max) -> [String] {
        (raw[key].array ?? (raw[key].string.map { [.string($0)] } ?? [])).map { Self.line($0, most) }.filter { !$0.isEmpty }
    }

    func rows(_ key: String) -> [KeepFields] {
        (raw[key].array ?? (raw[key].isObject ? [raw[key]] : [])).filter(\.isObject).map { KeepFields($0, names: names) }
    }

    func flag(_ key: String) -> Bool {
        switch raw[key] {
        case .bool(let value): value
        case .string(let value): ["是", "true", "对"].contains(value)
        default: false
        }
    }

    func number(_ key: String) -> Int? { raw[key].int.map(Int.init) ?? raw[key].string.flatMap { $0.firstMatch(of: /[0-9]+/).flatMap { Int($0.output) } } }

    private static func line(_ value: JSONValue, _ most: Int) -> String {
        let text = value.string ?? value.int.map(String.init) ?? "", line = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return line.count > most ? line.prefix(most - 1) + "…" : line
    }
}
