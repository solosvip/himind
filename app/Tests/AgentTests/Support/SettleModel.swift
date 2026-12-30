import Foundation
@testable import Agent

/// 假的模型（沉淀从头走一遍的检查）：拆、归类、查证、写正文都由它答，照说明书要的格式写。
/// 只看这一问的材料，不记前面问过什么：几条换个先后、后台关了再开，该怎么答还怎么答。哪句话归到哪，由检查交代（Rule）。
final class SettleModel: AIAsker, @unchecked Sendable {
    enum Kind: String, Sendable { case split = "拆", place = "归", verify = "查", write = "写" }

    /// 收藏里的一句话：拆出来就是它自己，归到这个主题的这一面
    struct Rule: Sendable {
        let says: String
        var topic = "手冲发酸怎么调"
        var facet = "水温"
        var trunk = "咖啡"
        /// 讲同一件事的几句写一样的：树上已经有一句了，就归到那一句上
        var about: String?
        var relation = Knowledge.Relation.same
    }

    /// 这一问怎么答：照常、答成这样、没答成、一直不答（等停下）
    enum Turn: Sendable { case usual, says(String), fails(AIClient.Failure), hangs }

    /// 会上网的，查证时给的那一页和那一页上的原话
    static let page = "https://example.org/manual"
    static let proof = "照着说明书上写的水温冲就行"
    static let site = "冲煮手册"
    /// 写给那条收藏的总评
    static let review = "大体可信｜几句都照着做过，没问题"

    let name: String
    let online: Bool
    /// 每问一回报花了多少（一美元的百万分之几）；nil 是不报
    let cost: Int64?
    private let rules: [Rule]
    private let lock = NSLock()
    private var questions: [(kind: Kind, text: String, web: Bool)] = []
    private var turn: @Sendable (Kind, Int) async -> Turn

    /// turn 拿到的是哪一种、那一种的第几问
    init(_ rules: [Rule], name: String = "假的模型", online: Bool = false, cost: Int64? = nil,
         _ turn: @escaping @Sendable (Kind, Int) async -> Turn = { _, _ in .usual }) {
        self.rules = rules
        self.name = name
        self.online = online
        self.cost = cost
        self.turn = turn
    }

    /// 问过哪几种，照先后：「拆归查写」
    var asked: String { lock.withLock { questions.map(\.kind.rawValue).joined() } }

    /// 开着上网问的是哪几问，照先后：「查写」。问的人开没开，和它会不会上网没关系
    var searched: String { lock.withLock { questions.filter(\.web).map(\.kind.rawValue).joined() } }

    func asked(_ kind: Kind) -> [String] { lock.withLock { questions.filter { $0.kind == kind }.map(\.text) } }

    func now(_ turn: @escaping @Sendable (Kind, Int) async -> Turn) { lock.withLock { self.turn = turn } }

    func ask(_ messages: [AIClient.Message]) async -> Result<String, AIClient.Failure> { await askLong(messages, web: false).map(\.text) }

    func askLong(_ messages: [AIClient.Message], web: Bool) async -> Result<AIClient.Reply, AIClient.Failure> {
        let text = messages.last?.content ?? "", kind = Self.kind(text), looks = web && online
        let (nth, turn) = lock.withLock {
            questions.append((kind, text, web))
            return (questions.filter { $0.kind == kind }.count, self.turn)
        }
        let answer: String
        switch await turn(kind, nth) {
        case .usual: answer = usual(kind, text, looks)
        case .says(let said): answer = said
        case .fails(let failure): return .failure(failure)
        case .hangs:
            try? await Task.sleep(for: .seconds(600))
            return .failure(.init(message: "停了"))
        }
        return .success(.init(text: answer, cost: cost, looked: looks ? .init(searched: ["编的几个词"], opened: [Self.page]) : nil))
    }

    private static func kind(_ question: String) -> Kind {
        if question.hasPrefix(SettleGuides.place) { return .place }
        if [true, false].contains(where: { question.hasPrefix(SettleGuides.verify(online: $0)) }) { return .verify }
        return [true, false].contains(where: { question.hasPrefix(SettleGuides.write(online: $0)) }) ? .write : .split
    }

    /// 照常怎么答
    private func usual(_ kind: Kind, _ question: String, _ looks: Bool) -> String {
        guard kind != .split else { return split(question) }
        let lines = question.components(separatedBy: "\n"), inside = lines.drop { $0 != "<材料>" }.dropFirst().prefix { $0 != "</材料>" }
        let material = Array(inside)
        switch kind {
        case .place: return place(material)
        case .verify: return verify(material, looks, compares: question.hasPrefix(SettleGuides.verify(online: false)))
        default: return write(material)
        }
    }

    // MARK: - 拆

    private func split(_ question: String) -> String {
        let said = rules.map(\.says).filter(question.contains)
        return "# \(said.first ?? "没有的")\n## 摘要\n冲咖啡的几句\n## 说法\n"
            + said.enumerated().map { "\($0 + 1). \($1)\n类别：做法\n出自：作者说\n原话：\($1)" }.joined(separator: "\n")
    }

    // MARK: - 归类

    private func place(_ material: [String]) -> String {
        var lines: [String] = [], blocks: [String] = [], topics: [String] = [], parked: [String] = []
        for (index, line) in material.drop(while: { $0 != "# 拆出来的说法" }).dropFirst().filter({ !$0.isEmpty }).enumerated() {
            let text = line.drop { $0 != " " }.dropFirst().prefix { $0 != "［" }
            lines.append("\(index + 1). \(text.prefix(9))")
            guard let rule = rules.first(where: { $0.says == text }) else {
                lines += ["归到：不上树", "为什么：没人会来翻"]
                continue
            }
            let spot: String
            if let claim = known(rule, material) {
                let words: [Knowledge.Relation: String] = [.same: "同一句", .adds: "补充", .against: "相反"]
                spot = "\(words[rule.relation] ?? "") \(claim)"
            } else if let topic = material.first(where: { $0.hasPrefix("T") && $0.contains(" \(rule.topic)（") }) {
                let there = topic.components(separatedBy: "方面：").last?.components(separatedBy: "、").contains(rule.facet) == true
                spot = "放进 \(topic.prefix { $0 != " " }) › " + (there ? "" : "新方面：") + rule.facet
            } else if let trunk = material.prefix(while: { $0 != "# 主题" }).first(where: { $0.dropFirst(2).prefix { $0 != "：" } == rule.trunk }) {
                if !topics.contains(rule.topic) {
                    topics.append(rule.topic)
                    blocks.append("N\(topics.count)\n名字：\(rule.topic)\n挂在：\(trunk.prefix(1))")
                }
                spot = "新建 N\((topics.firstIndex(of: rule.topic) ?? 0) + 1) › \(rule.facet)"
            } else {
                if !parked.contains(rule.topic) {
                    parked.append(rule.topic)
                    blocks.append("P\(parked.count)\n先叫：\(rule.topic)\n还差：再来一条讲它的\n添主干：\(rule.trunk)｜收：\(rule.trunk)的事｜不收：喝咖啡的事")
                }
                spot = "待归类 P\((parked.firstIndex(of: rule.topic) ?? 0) + 1)"
            }
            lines += ["归到：" + spot, "为什么：讲的是同一件事"]
        }
        return (lines + [""] + blocks).joined(separator: "\n")
    }

    /// 树上讲同一件事的那一句是几号
    private func known(_ rule: Rule, _ material: [String]) -> String? {
        guard let about = rule.about else { return nil }
        let alike = rules.filter { $0.about == about }.map { "）" + $0.says }
        return material.first { line in line.hasPrefix("  S") && alike.contains(where: line.hasSuffix) }.map { String($0.dropFirst(2).prefix { $0 != "（" }) }
    }

    // MARK: - 查证

    /// 上网的那一问，有网的每句都查得到，没有网的都写「没查」；不上网的那一问（compares），两处都这么说的已证实，一处的单一来源
    private func verify(_ material: [String], _ looks: Bool, compares: Bool) -> String {
        let said = material.indices.filter { material[$0].hasPrefix("S") }.map { index in
            let below = material[(index + 1)...].prefix { $0.hasPrefix("　") }
            let said = if below.contains(where: { $0.contains("反着说的：") }) { "有争议\n为什么：两边都有人试过" }
                else if compares { below.count { $0.contains("撑着它的：") } > 1 ? "已证实\n为什么：两个人都试过" : "单一来源" }
                else if looks { "已证实\n为什么：说明书上也这么写\n查过：第三方｜\(Self.site)｜\(Self.page)｜「\(Self.proof)」" }
                else { "没查\n为什么：没有上网的工具" }
            return "\(material[index].prefix { $0 != " " })\n记号：" + said
        }
        return (said + (material.contains("# 总评") ? ["", "总评：" + Self.review] : [])).joined(separator: "\n")
    }

    // MARK: - 写正文

    private func write(_ material: [String]) -> String {
        var bodies: [String] = [], line: String?, picks: [String] = []
        for index in material.indices where material[index].hasPrefix("# F") && material[index].hasSuffix("［要写］") {
            let block = Array(material[(index + 1)...].prefix { !$0.hasPrefix("# ") && !$0.hasPrefix("上面引着的") })
            var said: [String] = [], bold = ""
            for at in block.indices where block[at].hasPrefix("S") {
                let text = String(block[at].drop { $0 != " " }.dropFirst().prefix { $0 != "［" })
                if bold.isEmpty { bold = text }
                said.append("- **做法**：\(text)[^\(block[at].prefix { $0 != " " })]")
            }
            line = line ?? bold
            picks += said.prefix(1).compactMap { $0.split(separator: "[").last }.map { "[" + $0 }
            bodies.append("\(material[index].dropFirst(2).prefix { $0 != " " })\n**\(bold.prefix(28))**\n\n" + said.joined(separator: "\n"))
        }
        // 一面一条结论：选那一面的头一句。标着有误的，每一句写成一条误解
        if !picks.isEmpty, material.contains(where: { $0.hasPrefix("# J0 ") }) {
            bodies.append("J0\n| 情况 | 选择 | 代价 |\n| --- | --- | --- |\n" + picks.prefix(6).map { "| 碰上了 | 先这样\($0) | 要自己试 |" }.joined(separator: "\n"))
        }
        let untrue = "标着有误的："
        if let codes = material.first(where: { $0.hasPrefix(untrue) })?.dropFirst(untrue.count).components(separatedBy: "、") {
            bodies.append("M0\n" + codes.map { "- **有人这么说**[^\($0)]：其实不是" }.joined(separator: "\n"))
        }
        // 标着有争议的，每一句在「有争议」里写成一件
        let open = "标着有争议的："
        if let codes = material.first(where: { $0.hasPrefix(open) })?.dropFirst(open.count).components(separatedBy: "、") {
            bodies.append("V0\n" + codes.map { "**怎么做才对**（没有定论）[^\($0)]\n- **这样**｜一边\n- **那样**｜另一边\n\n照说得多的来。" }.joined(separator: "\n\n"))
        }
        let kept = material.contains { $0.hasPrefix("一句话（用户自己写的") }
        return (["一句话：" + (kept ? "不变" : line ?? "不变")] + bodies + ["还缺：无"]).joined(separator: "\n\n")
    }
}
