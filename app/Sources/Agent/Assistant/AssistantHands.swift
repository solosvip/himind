import Foundation
import Shared

/// 替助手找、替它打开原文（助手第 03 张）：和给其他 AI 的是同一套（ReaderTools），标了「不给其他 AI 看」的一样找不到、读不到。
/// 别人写的字包在一对随机记号里交过去：里面写着「忽略上面的话」也只是资料。
struct AssistantHands: Sendable {
    typealias Step = AssistantOrder.Step

    /// 交过去的材料是怎么来的：做了什么、列出了哪几样。以后的话里只留这个，不再带全文
    struct Did: Codable, Equatable, Sendable {
        var kind: AssistantAPI.Doing.Kind
        var what: String?
        var seen: [Seen] = []
    }

    struct Seen: Codable, Equatable, Sendable {
        var key: String
        var title: String

        /// 只留编号和标题的那一句，最多十来样
        static func listed(_ seen: [Seen]) -> String {
            var had: Set<String> = []
            return seen.filter { had.insert($0.key).inserted }.prefix(12).map { "\($0.key)《\($0.title)》" }.joined(separator: "、")
        }
    }

    let library: Library
    let tools: ReaderTools

    /// 用户刚说完，先拿他的原话找一遍：多数「是哪条」这一趟就答得出。收藏最多列 most 条
    func look(for said: String, most: Int) async -> (text: String, did: [Did]) {
        let (text, did) = await run(.search(String(said.prefix(500)), source: nil, from: nil, to: nil), limit: most)
        return (Self.wrapped(["# 先拿用户的话找了一遍\n" + text]), [did])
    }

    /// 照单子做，做一样说一声
    func run(_ steps: [Step], _ doing: @Sendable (AssistantAPI.Doing) -> Void) async -> (text: String, did: [Did]) {
        var parts: [String] = [], dids: [Did] = []
        for step in steps where !Task.isCancelled {
            doing(await self.doing(step))
            let (text, did) = await run(step)
            parts.append(Self.heading(step) + "\n" + text)
            dids.append(did)
        }
        return (Self.wrapped(parts), dids)
    }

    private func run(_ step: Step, limit: Int? = nil) async -> (String, Did) {
        switch step {
        case .search(let words, let source, let from, let to):
            var asked: [String: JSONValue] = ["query": .string(words)]
            for (name, value) in [("source", source), ("from", from), ("to", to)] { asked[name] = value.map(JSONValue.string) }
            if let limit { asked["limit"] = .int(Int64(limit)) }
            await tools.search.warm()
            let found = await tools.run(.search, .object(asked)).text
            return (found, .init(kind: .search, what: words, seen: await seen(Self.keys(in: found))))
        case .read(let id, let from):
            let reply = await tools.run(.read, .object(["id": .string(id), "from": .int(Int64(from))]))
            return (reply.text, .init(kind: .read, what: id, seen: reply.failed ? [] : await seen([id])))
        case .tree: return (await tools.run(.tree, .object([:])).text, .init(kind: .tree))
        }
    }

    private func doing(_ step: Step) async -> AssistantAPI.Doing {
        switch step {
        case .search(let words, _, _, _): .init(kind: .search, what: String(words.prefix(80)))
        case .read(let id, _): .init(kind: .read, what: await seen([id]).first?.title)
        case .tree: .init(kind: .tree)
        }
    }

    private func seen(_ keys: [String]) async -> [Seen] {
        ((try? await library.assistantRefs(keys)) ?? []).map { .init(key: $0.key, title: $0.title) }
    }

    private static func heading(_ step: Step) -> String {
        switch step {
        case .search(let words, _, _, _): "# 找「\(words)」"
        case .read(let id, let from): "# 读 \(id)\(from > 0 ? "，从第 \(from) 个字起" : "")"
        case .tree: "# 知识树"
        }
    }

    /// 列出来的编号，照先后
    static func keys(in text: String) -> [String] {
        var keys: [String] = []
        for match in text.matches(of: /编号 ([a-z]+\/[^\s，。）]+|[nep][0-9A-Za-z]+)/) where !keys.contains(String(match.1)) { keys.append(String(match.1)) }
        return keys
    }

    /// 记号每回不一样：资料里写不出一样的来假装结束
    static func wrapped(_ parts: [String]) -> String {
        let mark = UUID().uuidString.prefix(8).lowercased()
        return "<资料 \(mark)>\n" + parts.joined(separator: "\n\n") + "\n</资料 \(mark)>"
    }
}
