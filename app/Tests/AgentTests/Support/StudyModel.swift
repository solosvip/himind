import Foundation
@testable import Agent

/// 假的模型（每存一条自己读一遍的检查）：读收藏的那两问由它答，照说明书要的 JSON 交。拆和旧的归、查、写转给另一个（SettleModel）。
/// 只看这一问的材料：收藏里有哪句（Fact.says），就照那一条写；要动的旧说法不在材料里，就当是新的写。
final class StudyModel: AIAsker, @unchecked Sendable {
    enum Kind: String, Sendable { case read = "读", glance = "看", other = "旧" }

    /// 收藏里的一句话，读到了怎么写
    struct Fact: Sendable {
        /// 收藏里的原话
        let says: String
        /// 写成什么；空的照原话
        var text = ""
        var on = ["手冲咖啡"]
        var section = "水温"
        var label = ""
        var short = ""
        var event = ""
        var who = ""
        var opinion = false
        /// 碰到这条旧的，怎样；改成的写 text
        var old = ""
        var how = StudyAnswer.How.same
    }

    /// 要新开一页时怎么写
    struct Page: Sendable {
        let name: String
        var aliases: [String] = []
        var what = ""
        var under = "咖啡"
        var maybe = ""
    }

    /// 交回来的那一份
    struct Reply: Sendable {
        var things: [JSONValue] = []
        var aliases: [JSONValue] = []
        var joins: [JSONValue] = []
        var claims: [JSONValue] = []
        var turned: [JSONValue] = []

        var json: String {
            let value = JSONValue.object(["东西": .array(things), "补别名": .array(aliases), "合并": .array(joins), "说法": .array(claims),
                                          "动旧的": .array(turned)])
            return "```json\n" + ((try? value.encoded()).map { String(decoding: $0, as: UTF8.self) } ?? "") + "\n```"
        }
    }

    /// 这一问的材料
    struct Material: Sendable {
        let text: String
        /// 新存的那一份（头一遍）、这次新写的（再看一眼）
        let fresh: String

        init(_ question: String) {
            text = question.components(separatedBy: "\n=====\n<材料>\n").last?.components(separatedBy: "\n</材料>").first ?? ""
            let head = text.contains("\n# 新存的") ? "\n# 新存的" : "\n# 这次新写的"
            let from = text.components(separatedBy: head).dropFirst().joined(separator: head)
            fresh = head.hasSuffix("新写的") ? from.components(separatedBy: "\n# ").first ?? "" : from
        }

        /// 叫这个名字的那一页编成了几号
        func page(_ name: String) -> String? {
            text.components(separatedBy: "\n").first { $0.hasPrefix("## \(name) [t") }.flatMap { line in
                line.dropFirst("## \(name) [".count).split(separator: "]").first.map(String.init)
            }
        }

        /// 这句旧说法编成了几号
        func claim(_ said: String) -> String? {
            let old = fresh.isEmpty ? text : text.replacingOccurrences(of: fresh, with: "")
            return old.components(separatedBy: "\n").first { $0.contains(" " + said) && $0.hasPrefix("c") }?.components(separatedBy: " ").first
        }
    }

    /// 这一问怎么答：照常、照常的改几处、答成这样、没答成、一直不答（等停下）
    enum Turn: Sendable {
        case usual, says(String), fails(AIClient.Failure), hangs
        case edits(@Sendable (inout Reply, Material) -> Void)
    }

    let name = "假的读收藏的模型"
    private let facts: [Fact], pages: [Page], others: SettleModel, cost: Int64?
    private let lock = NSLock()
    private var questions: [(kind: Kind, text: String)] = []
    private var turn: @Sendable (Kind, Int) async -> Turn

    /// turn 拿到的是哪一种、那一种的第几问
    init(_ facts: [Fact], pages: [Page] = [], others: SettleModel = SettleModel([]), cost: Int64? = nil,
         _ turn: @escaping @Sendable (Kind, Int) async -> Turn = { _, _ in .usual }) {
        (self.facts, self.pages, self.others, self.cost, self.turn) = (facts, pages, others, cost, turn)
    }

    /// 问过哪几种，照先后：「读看读」
    var asked: String { lock.withLock { questions.map(\.kind.rawValue).joined() } }
    func asked(_ kind: Kind) -> [String] { lock.withLock { questions.filter { $0.kind == kind }.map(\.text) } }
    func now(_ turn: @escaping @Sendable (Kind, Int) async -> Turn) { lock.withLock { self.turn = turn } }

    func ask(_ messages: [AIClient.Message]) async -> Result<String, AIClient.Failure> { await askLong(messages, web: false).map(\.text) }

    func askLong(_ messages: [AIClient.Message], web: Bool) async -> Result<AIClient.Reply, AIClient.Failure> {
        let text = messages.last?.content ?? ""
        let kind: Kind = text.hasPrefix(StudyGuide.read) ? .read : text.hasPrefix(StudyGuide.glance) ? .glance : .other
        let (nth, turn) = lock.withLock {
            questions.append((kind, text))
            return (questions.filter { $0.kind == kind }.count, self.turn)
        }
        if kind == .other { return await others.askLong(messages, web: web) }
        let material = Material(text)
        var reply = kind == .read ? read(material) : glance(material)
        switch await turn(kind, nth) {
        case .usual: break
        case .edits(let edit): edit(&reply, material)
        case .says(let said): return .success(.init(text: said, cost: cost))
        case .fails(let failure): return .failure(failure)
        case .hangs:
            try? await Task.sleep(for: .seconds(600))
            return .failure(.init(message: "停了"))
        }
        return .success(.init(text: reply.json, cost: cost))
    }

    // MARK: - 照常怎么答

    private func read(_ material: Material) -> Reply {
        var reply = Reply(), made: [String: String] = [:]
        func code(_ name: String) -> String {
            if let known = material.page(name) ?? made[name] { return known }
            let id = "新\(made.count + 1)", page = pages.first { $0.name == name } ?? Page(name: name)
            made[name] = id
            let under = material.page(page.under) ?? made[page.under] ?? page.under
            reply.things.append(Self.thing(id, page, under: under, maybe: material.page(page.maybe) ?? ""))
            return id
        }
        for (index, fact) in facts.filter({ material.fresh.contains($0.says) }).enumerated() {
            let old = fact.old.isEmpty ? nil : material.claim(fact.old), id = "a\(index + 1)"
            let spots = fact.on.map { Self.spot(code($0), fact) }
            if let old, fact.how == .same || fact.how == .changed {
                reply.turned.append(Self.turned(old, fact, quote: fact.says, spots: spots))
                continue
            }
            reply.claims.append(Self.said(id, fact, spots))
            if let old { reply.turned.append(Self.turned(old, fact, by: id)) }
        }
        return reply
    }

    /// 新写的里有哪一条，旧的里有它要动的那条，就动
    private func glance(_ material: Material) -> Reply {
        var reply = Reply()
        for fact in facts where fact.how != .same {
            guard let old = material.claim(fact.old) else { continue }
            let new = material.fresh.components(separatedBy: "\n").first { $0.contains(" " + (fact.text.isEmpty ? fact.says : fact.text)) }
            if let new { reply.turned.append(Self.turned(old, fact, by: new.components(separatedBy: " ").first ?? "")) }
        }
        return reply
    }

    // MARK: - 一格一格

    static func thing(_ id: String, _ page: Page, under: String? = nil, maybe: String = "") -> JSONValue {
        .object(["id": .string(id), "名": .string(page.name), "别名": .array(page.aliases.map(JSONValue.string)), "是什么": .string(page.what),
                 "归在哪下面": .string(under ?? page.under), "可能就是": .string(maybe)])
    }

    static func spot(_ page: String, _ fact: Fact) -> JSONValue {
        .object(["页": .string(page), "节": .string(fact.section), "小名字": .string(fact.label), "短句": .string(fact.short), "时间线": .string(fact.event)])
    }

    static func said(_ id: String, _ fact: Fact, _ spots: [JSONValue]) -> JSONValue {
        .object(["id": .string(id), "内容": .string(fact.text.isEmpty ? fact.says : fact.text), "谁说的": .string(fact.who), "看法": .bool(fact.opinion),
                 "原话": .string(fact.says), "放在": .array(spots)])
    }

    static func turned(_ code: String, _ fact: Fact, by: String = "", quote: String = "", spots: [JSONValue] = []) -> JSONValue {
        .object(["id": .string(code), "怎样": .string(fact.how.rawValue), "内容": .string(fact.how == .changed ? fact.text : ""), "从": .string("2026-11-09"),
                 "凭": .string(by), "原话": .string(quote), "放在": .array(spots), "为什么": .string("新的这份说了")])
    }
}
