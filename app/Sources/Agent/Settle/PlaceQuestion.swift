import Foundation

/// 「放哪」的一问：一份条目问一回，它的几句说法各归到树上哪一处。材料里有树的样子、和这几句最像的说法、待归类的几格。
/// 主题几百个以内全给，再多给最像的；说法只给最像的。主干 A、分支 A1、下级分支 A1.1、主题 T、说法 S、待归类 W，都是这一问里临时编的号。
struct PlaceQuestion: Sendable {
    /// 主题多到几个就只挑像的给；待归类的格子也是
    static let mostTopics = 300
    static let mostCells = 100
    /// 树上的说法不到这么多句，全给
    static let fewClaims = 100
    /// 一句挑几处最像的
    static let closest = 20

    let entry: Knowledge.Pending
    let ground: SettleGround
    private(set) var material = ""
    private(set) var numbers = SettleNumbers()
    /// 号 → 那一处。是哪一层看号：主干没有数，分支有数，下级分支有点
    private(set) var limbs: [String: SettleGround.Limb] = [:]
    private(set) var topics: [String: SettleGround.Topic] = [:]
    private(set) var claims: [String: SettleGround.Claim] = [:]
    private(set) var cells: [String: SettleGround.Cell] = [:]
    /// 每一处写在主题后面的样子：「A1 咖啡 › 冲煮」
    private var places: [String: String] = [:]

    init(_ entry: Knowledge.Pending, on ground: SettleGround) {
        self.entry = entry
        self.ground = ground
        var lines = ["# 主干和分支"]
        for (index, trunk) in ground.trunks.enumerated() { lines += show(trunk, SettleNumbers.trunk(index)) }

        let asked = entry.claims.map(\.text), near = Dictionary(grouping: Self.near(asked, ground), by: \.facet)
        let shown = Self.topics(asked + [entry.title], Set(near.keys), ground)
        lines += ["", "# 主题"] + (shown.isEmpty ? ["（还没有）"] : [])
        for topic in shown { lines += show(topic, near) }

        let waiting = Self.cells(asked, ground.cells)
        lines += ["", "# 待归类的"] + (waiting.isEmpty ? ["（还没有）"] : [])
        for cell in waiting {
            let code = "W\(cells.count + 1)"
            cells[code] = cell
            numbers.add(code, call: cell.name)
            lines.append(SettleText.line("\(code) \(cell.name)" + (cell.trunk.map { "（要添主干「\($0)」）" } ?? "") + "："
                + cell.said.map { "「\($0.said.text)」" }.joined()))
        }

        lines += ["", "# 这条收藏", SettleText.line(entry.title), SettleText.line(entry.summary)]
        if let stake = entry.stake, !stake.isEmpty { lines.append(SettleText.line("利害关系：" + stake)) }
        lines += ["", "# 拆出来的说法"]
        for (index, said) in entry.claims.enumerated() {
            let notes = [said.kind.rawValue, said.from?.said(by: said.who)].compactMap { $0 }.joined(separator: "，")
            lines.append("\(index + 1). " + SettleText.line(said.text + "［\(notes)］"))
        }
        material = lines.joined(separator: "\n")
    }

    /// 这条收藏自己的字：里头本来就写着的「S3」不当成号
    var source: String { ([entry.title, entry.summary] + entry.claims.map(\.text)).joined(separator: "\n") }

    // MARK: - 编号

    private mutating func show(_ limb: SettleGround.Limb, _ code: String, above: String = "", level: Int = 0) -> [String] {
        limbs[code] = limb
        numbers.add(code, call: limb.name)
        places[limb.id] = code + " " + above + limb.name
        let rules = [limb.takes.isEmpty ? nil : "收「\(limb.takes)」", limb.excludes.isEmpty ? nil : "不收「\(limb.excludes)」"].compactMap { $0 }
        let said = SettleText.line(code + " " + limb.name + (rules.isEmpty ? "" : "：" + rules.joined(separator: "，")))
        var lines = [String(repeating: "  ", count: level) + said]
        for (index, next) in limb.below.enumerated() {
            lines += show(next, code + (level == 0 ? "" : ".") + String(index + 1), above: above + limb.name + " › ", level: level + 1)
        }
        return lines
    }

    /// near：方面 → 里头挑中的几句
    private mutating func show(_ topic: SettleGround.Topic, _ near: [String: [SettleGround.Claim]]) -> [String] {
        let code = "T\(topics.count + 1)"
        topics[code] = topic
        numbers.add(code, call: topic.name)
        var lines = [SettleText.line("\(code) \(topic.name)（\(places[topic.under] ?? "")）｜方面：" + topic.facets.map(\.name).joined(separator: " / "))]
        for facet in topic.facets {
            for claim in near[facet.id] ?? [] {
                let code = "S\(claims.count + 1)"
                claims[code] = claim
                numbers.add(code, call: String(KnowledgeTurn.brief(claim.text).dropFirst().dropLast()))
                lines.append("  " + SettleText.line("\(code)（\(facet.name)）\(claim.text)"))
            }
        }
        return lines
    }

    // MARK: - 挑给它看哪些

    /// 树上最像的说法：每一句各挑几处，合起来去掉重的，照树上的先后
    private static func near(_ asked: [String], _ ground: SettleGround) -> [SettleGround.Claim] {
        guard ground.claims.count > fewClaims else { return ground.claims }
        let similar = SettleSimilar(ground.claims.map(\.text))
        return Set(asked.flatMap { similar.best($0, closest) }).sorted().map { ground.claims[$0] }
    }

    /// 主题太多时：挑中的说法在哪几个主题里，加上名字、方面最像的
    private static func topics(_ asked: [String], _ holding: Set<String>, _ ground: SettleGround) -> [SettleGround.Topic] {
        guard ground.topics.count > mostTopics else { return ground.topics }
        let similar = SettleSimilar(ground.topics.map(\.words)), picked = Set(asked.flatMap { similar.best($0, closest) })
        return ground.topics.enumerated().filter { picked.contains($0.offset) || $0.element.facets.contains { holding.contains($0.id) } }.map(\.element)
    }

    private static func cells(_ asked: [String], _ cells: [SettleGround.Cell]) -> [SettleGround.Cell] {
        guard cells.count > mostCells else { return cells }
        let similar = SettleSimilar(cells.map { ([$0.name] + $0.said.map(\.said.text)).joined(separator: " ") })
        return Set(asked.flatMap { similar.best($0, closest) }).sorted().map { cells[$0] }
    }

    // MARK: - 要新建的先拦一下

    /// 要新建的几个主题，照名字和里头的几句，在没给它看过的主题里再找最像的五个。有像的，带上它们再问一句；给它看过的它已经比过了，不再问。
    /// 树不大的时候主题全给它看过，这一句就不用问
    func doubt(_ plan: SettlePlan) -> (question: PlaceQuestion, ask: String)? {
        let seen = Set(topics.values.map(\.id)), unseen = ground.topics.filter { !seen.contains($0.id) }
        guard !unseen.isEmpty, !plan.topics.isEmpty else { return nil }
        let similar = SettleSimilar(unseen.map(\.words))
        var wider = self, asks: [String] = [], added: Set<String> = []
        for topic in plan.topics {
            let said = plan.fresh.filter { $0.spot.topic == .new(topic.code) }.map(\.said.text)
            let alike = ([topic.name] + said).flatMap { similar.best($0, 5) }.reduce(into: [Int]()) { if !$0.contains($1) { $0.append($1) } }
                .prefix(5).map { unseen[$0] }.filter { added.insert($0.id).inserted }
            guard !alike.isEmpty else { continue }
            let holding = Set(alike.flatMap(\.facets).map(\.id)), inside = ground.claims.filter { holding.contains($0.facet) }
            let close = SettleSimilar(inside.map(\.text)), near = Set(said.flatMap { close.best($0, 5) }).sorted().map { inside[$0] }
            asks.append("你要新建「\(topic.name)」。照这个名字又找了一遍，树上最像的是这几个：\n"
                + alike.flatMap { wider.show($0, Dictionary(grouping: near, by: \.facet)) }.joined(separator: "\n"))
        }
        guard !asks.isEmpty else { return nil }
        return (wider, asks.joined(separator: "\n\n") + "\n\n有一个答的就是这件事，就照「归到已有的主题」那一节改，只交改了的那几句，一句还是四行，号照原来的；都不是，只回两个字：新建。")
    }
}
