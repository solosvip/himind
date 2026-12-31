import Foundation
import Shared

/// 写报告要读的一条
struct ReportMaterial: Sendable {
    /// 记在报告上的那份
    let source: ReportRecords.Source
    /// 给模型看的整页
    let page: String
    /// 收藏的全文，原话在里面找；知识库、提示词是 nil
    var full: String?
    var item: Int64?
}

/// 和写报告的 AI 来回：开得了会话的接着说，开不了的把前面的一起再带一遍。每一问都记账（assistant_rounds）
struct ReportPen: Sendable {
    let library: Library
    let line: AssistantRecords.Line
    let asker: any AIAsker
    /// 材料一共带多少字
    let room: Int
    private var talk: (any AITalk)?
    private var messages: [AIClient.Message] = []
    /// 核对数的时候照它：每条真交过去的是哪些字
    private var given: [String] = []

    init(library: Library, line: AssistantRecords.Line, asker: any AIAsker, room: Int) {
        (self.library, self.line, self.asker, self.room) = (library, line, asker, room)
    }

    /// 离题目最近的几段：收藏编号 → 像的在前
    typealias Near = @Sendable ([Int64], String) async -> [Int64: [String]]

    /// 写。写到哪了记在 sheet 上
    mutating func write(_ title: String, _ materials: [ReportMaterial], near: Near,
                        on sheet: Assistant.Sheet) async -> Result<String, AIClient.Failure> {
        let said = line.said
        return await put(materials, about: title + "\n" + said, near, .write, title, blank: { sheet.text.isEmpty }, heard: { sheet.add($0) }) {
            ReportScript.ask(said, title: title, $0)
        }
    }

    /// 只改一段，改好的核对过才回：对不上的去掉，都对不上是空的
    mutating func revise(_ row: ReportRecords.Row, _ report: ReportText, _ place: ReportText.Part, how: String, _ materials: [ReportMaterial],
                         near: Near) async -> Result<ReportScript.Revised, AIClient.Failure> {
        let part = report.taking(place), asked = line.said, heading = report.heading(before: place.blocks.lowerBound)
        let picked = PickedWords.read(in: line.place), about = [row.title, how, AssistantCites.bare(part.markdown)].joined(separator: "\n")
        let result = await put(materials, about: about, near, .revise, row.title, blank: { true }, heard: { _ in }) {
            ReportScript.revise(row, report, part, said: asked, picked: picked, how: how, $0)
        }
        guard case .success(let reply) = result else { return result.map { _ in .dropped } }
        let said = ReportScript.revised(reply, under: heading)
        guard case .text(let whole) = said else { return .success(said) }
        var new = whole.without(report, except: part)
        // 要改的是一整节，回来的常常不带小标题
        if let name = part.blocks.first, case .heading = name, !new.blocks.isEmpty {
            if case .heading = new.blocks[0] {} else { new.blocks.insert(name, at: 0) }
        }
        // 核对的时候带着它上面的小标题：开头那一段、「没弄清的」那一节，没有出处也留着，别处不行
        let above = ReportText.Block.heading(heading ?? row.title), alone = place.blocks.lowerBound > 0
        if alone { new.blocks.insert(above, at: 0) }
        new = await checked(new, materials, again: true, was: part, asked: row.asked + "\n" + asked)
        if alone, new.blocks.first == above { new.blocks.removeFirst() }
        return .success(.text(new))
    }

    /// 带着原文问一回。一个字没写就说太长了的，原文减半再来一回
    private mutating func put(_ materials: [ReportMaterial], about topic: String, _ near: Near, _ kind: AssistantAPI.Doing.Kind, _ title: String,
                              blank: () -> Bool, heard: @escaping AIClient.Heard, _ words: ([String]) -> String) async -> Result<String, AIClient.Failure> {
        let seen = materials.map { AssistantHands.Seen(key: $0.source.key, title: $0.source.title) }
        var room = room
        while true {
            given = await Self.fitted(materials, in: room, topic, near)
            let texts = zip(materials, given).map { "# 编号 \($0.source.key)\n\($1)" }
            if let failure = await open() { return .failure(failure) }
            let result = await ask(words(texts), did: .init(kind: kind, what: title, seen: seen), heard)
            guard case .failure(let failure) = result, failure.reach == .shorter, blank(), room == self.room, !Task.isCancelled else { return result }
            room /= 2
            await close()
        }
    }

    /// 逐句核对：对不上的去掉。again 是写完了的：去掉以前让它重写一回。was 是改一段时原来的那一段：没动过的几句以前核对过，凭的那条后来删了也留着
    mutating func checked(_ report: ReportText, _ materials: [ReportMaterial], again: Bool, was: ReportText? = nil, asked: String? = nil) async -> ReportText {
        let check = ReportCheck(sources: Dictionary(zip(materials, given).map { one, given in
            (one.source.key, .init(full: one.full, given: given, asked: asked ?? line.said))
        }, uniquingKeysWith: { a, _ in a }), told: was != nil)
        let kept = was?.sentences ?? [], shots = was?.figures.map(\.spot) ?? []
        func run(_ report: ReportText) -> (report: ReportText, faults: [ReportCheck.Fault]) {
            let (report, faults) = check.run(report)
            return (report, faults.filter { !kept.contains($0.sentence) })
        }
        let placed = report.keeping { figure in
            if shots.contains(figure.spot) { return true }
            guard let source = materials.first(where: { $0.source.key == figure.key })?.source else { return false }
            return figure.kind == .made ? source.kind == .prompt : source.media?.contains(where: figure.shows) == true
        }
        let (first, faults) = run(placed)
        guard !faults.isEmpty, again, !Task.isCancelled,
              case .success(let reply) = await ask(ReportScript.redo(faults), did: .init(kind: .check), { _ in }) else {
            return ReportCheck.settled(first, without: faults)
        }
        let (second, left) = run(ReportCheck.redone(first, ReportScript.redone(reply, faults)))
        return ReportCheck.settled(second, without: left)
    }

    mutating func close() async {
        await talk?.close()
        talk = nil
        messages = []
    }

    private mutating func open() async -> AIClient.Failure? {
        switch await asker.talk(ReportScript.rules) {
        case .success(let opened): talk = opened
        case .failure(let failure): return failure
        case nil: messages = [.init(role: "system", content: ReportScript.rules)]
        }
        return nil
    }

    private mutating func ask(_ text: String, did: AssistantHands.Did, _ heard: @escaping AIClient.Heard) async -> Result<String, AIClient.Failure> {
        let began = ContinuousClock.now, result: Result<String, AIClient.Failure>, sent: Int
        if let talk {
            sent = text.count
            result = await talk.say(text, heard: heard)
        } else {
            messages.append(.init(role: "user", content: text))
            sent = messages.reduce(0) { $0 + $1.content.count }
            result = await asker.askLong(messages, heard: heard)
            if case .success(let reply) = result { messages.append(.init(role: "assistant", content: reply)) }
        }
        var round = AssistantRecords.Round(line: line.id, model: asker.name, sent: sent, got: 0,
                                           milliseconds: Int((ContinuousClock.now - began) / .milliseconds(1)), did: [did])
        switch result {
        case .success(let reply): round.got = reply.count
        case .failure(let failure): round.problem = failure.message
        }
        do { try await library.noteAssistant(round, in: line.talk) } catch { AgentLog.write("助手：写报告这一问没记上：\(error)") }
        return result
    }

    /// 每条带多少字：短的整条带，长的挑和题目最像的几段
    private static func fitted(_ materials: [ReportMaterial], in room: Int, _ topic: String, _ near: Near) async -> [String] {
        let shares = ReportReading.shares(materials.map(\.page.count), room: room)
        let long = zip(materials, shares).filter { $0.page.count > $1 }.compactMap(\.0.item)
        let close = long.isEmpty ? [:] : await near(long, topic)
        return zip(materials, shares).map { one, share in
            ReportReading.trimmed(one.page, to: share, topic: topic, close: one.item.flatMap { close[$0] } ?? [])
        }
    }
}
