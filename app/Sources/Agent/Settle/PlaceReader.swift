import Foundation

/// 把「放哪」的回话照材料认一遍：号对不对得上、该写的写了没有。认得的变成 SettlePlan；认不得的说清错在哪，退回去再问一回。
struct PlaceReader {
    /// 一个主题最多几个方面；主题的名字最多几个字
    static let mostFacets = 7
    static let longestName = 20

    private(set) var plan = SettlePlan()
    /// 不改就收不了的
    private(set) var must: [String] = []
    /// 能收，可是最好改的：头一回一起告诉它，第二回还这样就照收
    private(set) var better: [String] = []
    /// 不对的是第几句、哪几段（N1、P1、W2）：退回去只要这些。句数都不对的，分不出是哪一句，只能整份重交
    private(set) var numbered: Set<Int> = []
    private(set) var coded: Set<String> = []
    private(set) var isMiscounted = false

    let answer: PlaceAnswer
    private let question: PlaceQuestion
    private var numbers: SettleNumbers
    /// 每个主题到这一句为止有哪几面
    private var facets: [SettlePlan.Topic: [SettlePlan.Spot]] = [:]
    /// 要新建的主题和它带上的几格
    private var opened: [String: [String]] = [:]

    init(_ answer: String, for question: PlaceQuestion) { self.init(.read(answer), for: question) }

    init(_ answer: PlaceAnswer, for question: PlaceQuestion) {
        self.question = question
        self.answer = answer
        numbers = question.numbers
        for (code, block) in self.answer.blocks where code.first != "W" {
            numbers.add(code, call: PlaceAnswer.noted(block["名字"] ?? block["先叫"] ?? "新的一处"))
        }
        guard let lines = ordered() else { return }
        let spots = lines.map { PlaceAnswer.spot($0.spot) }
        for (index, spot) in spots.enumerated() where spot == nil {
            wrong(index, "第 \(index + 1) 句的「归到」" + (lines[index].spot.isEmpty ? "没写" : "写的是「\(lines[index].spot)」，不是那几种写法里的一种"))
        }
        for case .facet(let code, _, _) in spots.compactMap({ $0 }) where code.first == "N" && opened[code] == nil { open(code) }
        var cells: [(code: String, lines: [Int])] = []
        for (index, spot) in spots.enumerated() {
            if lines[index].why.isEmpty { nicer(index, "第 \(index + 1) 句没写「为什么」") }
            let said = question.entry.claims[index]
            switch spot {
            case .hold(let code, let relation): hold(index, code, relation)
            case .facet(let code, let name, let fresh):
                if let spot = place(index, code, name, fresh) { plan.fresh.append(.init(said: said, entry: question.entry.entry, spot: spot)) }
            case .cell(let code):
                if let at = cells.firstIndex(where: { $0.code == code }) { cells[at].lines.append(index) } else { cells.append((code, [index])) }
            case .skip: plan.rest.append(.init(op: .skip, claims: [said.id], why: shown(lines[index].why)))
            case nil: break
            }
        }
        for cell in cells { wait(cell.code, cell.lines, lines) }
        bring()
    }

    /// 给用户看的话：里头露了号的，换成那一处叫什么
    private func shown(_ text: String?) -> String { numbers.spoken(text ?? "", source: question.source) }

    /// 第几句（从 0 数）、哪一段不对
    private mutating func wrong(_ index: Int, _ trouble: String) {
        numbered.insert(index + 1)
        must.append(trouble)
    }

    private mutating func wrong(_ code: String, _ trouble: String) {
        coded.insert(code)
        must.append(trouble)
    }

    private mutating func nicer(_ index: Int, _ trouble: String) {
        numbered.insert(index + 1)
        better.append(trouble)
    }

    private mutating func nicer(_ code: String, _ trouble: String) {
        coded.insert(code)
        better.append(trouble)
    }

    // MARK: - 一句一段

    /// 一句一段，照开头几个字认是哪一句：先后换了的换回来
    private mutating func ordered() -> [PlaceAnswer.Line]? {
        let lines = answer.lines, said = question.entry.claims.map { SettleText.letters($0.text) }
        guard lines.count == said.count else {
            isMiscounted = true
            must.append("拆出来 \(said.count) 句，你交了 \(lines.count) 句：一句一段，照原来的先后，一句不多一句不少")
            return nil
        }
        let heads = lines.map { String(SettleText.letters($0.head).prefix(6)) }
        let places = heads.enumerated().map { index, head -> Int? in
            if !head.isEmpty, said[index].hasPrefix(head) { return index }
            let found = said.indices.filter { !head.isEmpty && said[$0].hasPrefix(head) }
            return found.count == 1 ? found[0] : nil
        }
        let known = places.compactMap { $0 }
        if known.count == lines.count, Set(known).count == lines.count { return said.indices.map { lines[places.firstIndex(of: $0)!] } }
        for (index, place) in places.enumerated() where place != index {
            if let place {
                wrong(index, "第 \(index + 1) 段抄的开头是第 \(place + 1) 句的：一句一段，照原来的先后")
            } else {
                nicer(index, "第 \(index + 1) 段抄的开头「\(lines[index].head)」，和第 \(index + 1) 句对不上")
            }
        }
        return lines
    }

    private mutating func hold(_ index: Int, _ code: String, _ relation: Knowledge.Relation) {
        guard let claim = question.claims[code] else {
            wrong(index, "第 \(index + 1) 句写的 \(code)，材料里没有这个号")
            return
        }
        plan.holds.append(.init(claim: claim, said: question.entry.claims[index], relation: relation))
    }

    /// 哪个主题的哪一面。名字对得上的是已经有的那一面，对不上的开新的
    private mutating func place(_ index: Int, _ code: String, _ name: String, _ fresh: Bool) -> SettlePlan.Spot? {
        let topic: SettlePlan.Topic
        if code.first == "T" {
            guard let there = question.topics[code] else {
                wrong(index, "第 \(index + 1) 句写的 \(code)，材料里没有这个号")
                return nil
            }
            topic = .there(there.id)
            if facets[topic] == nil { facets[topic] = there.facets.map { .init(topic: topic, facet: $0.name, id: $0.id) } }
        } else {
            guard opened[code] != nil else { return nil }
            topic = .new(code)
        }
        if let there = facets[topic]?.first(where: { SettleText.letters($0.facet) == SettleText.letters(name) }) { return there }
        let spot = SettlePlan.Spot(topic: topic, facet: name)
        facets[topic, default: []].append(spot)
        if code.first == "T", !fresh { nicer(index, "第 \(index + 1) 句：\(code) 里没有「\(name)」这个方面。放进已有的，照抄它的名字；真要开新的，写「新方面：\(name)」") }
        if facets[topic]!.count == Self.mostFacets + 1 { nicer(index, "\(code) 超过 \(Self.mostFacets) 个方面了：放进最近的那个") }
        if ["其他", "其它", "杂项"].contains(name) || SettleText.width(name) > 10 { nicer(index, "第 \(index + 1) 句的方面叫「\(name)」：起两到六个字的名字，说清是哪一面") }
        if KnowledgePage.sections.contains(name) { nicer(index, "第 \(index + 1) 句的方面叫「\(name)」：这个名字页上另有用处，换一个说清是哪一面的") }
        return spot
    }

    // MARK: - 要新建的主题

    private mutating func open(_ code: String) {
        opened[code] = PlaceAnswer.codes(answer.blocks[code]?["带上"], "W")
        guard let block = answer.blocks[code] else {
            wrong(code, "用了 \(code)，后面没有写 \(code) 那一段")
            return
        }
        let name = PlaceAnswer.noted(block["名字"] ?? "")
        if name.isEmpty { wrong(code, "\(code) 没写「名字」") }
        if SettleText.width(name) > Self.longestName { nicer(code, "\(code) 的名字「\(name)」太长：\(Self.longestName) 个字以内") }
        if let same = question.topics.first(where: { SettleText.letters($0.value.name) == SettleText.letters(name) })?.key, !name.isEmpty {
            nicer(code, "\(code) 和 \(same) 同名：答的是同一件事就放进 \(same)，不是就换个分得清的名字")
        }
        guard let under = block["挂在"].flatMap(PlaceAnswer.under), let limb = question.limbs[under.code] else {
            wrong(code, "\(code) 的「挂在」" + (block["挂在"].map { "写的是「\($0)」，材料里没有这个号" } ?? "没写"))
            return
        }
        if under.branch != nil, under.code.contains(".") { wrong(code, "\(code) 挂在下级分支 \(under.code) 下面，那儿不能再开分支：直接写 \(under.code)") }
        if under.branch == nil, !under.code.contains(where: \.isNumber), !limb.below.isEmpty {
            nicer(code, "\(code) 直接挂在主干 \(under.code) 上：挂到收它的那个分支下面，都装不下就开新分支")
        }
        let (codes, why) = Self.related(block["有关"])
        let related = codes.compactMap { other -> SettlePlan.NewTopic.Related? in
            let why = numbers.spoken(why, source: question.source)
            if let there = question.topics[other] { return .init(topic: .there(there.id), why: why) }
            return answer.blocks[other] == nil || other == code ? nil : .init(topic: .new(other), why: why)
        }
        plan.topics.append(.init(code: code, name: name, under: limb.id, branch: under.branch, related: related))
    }

    /// 「T4｜一句为什么」
    private static func related(_ value: String?) -> (codes: [String], why: String) {
        let parts = SettleText.parts(value ?? "")
        return (parts[0].matches(of: /[TN][0-9]+/).map { String($0.output) }, parts.dropFirst().joined(separator: "，"))
    }

    /// 带上的几格：里头的每一句都放进新主题的头一面，写那一页的时候再分到该去的那一面
    private mutating func bring() {
        var taken: Set<String> = []
        // 有关的那个新主题没建成的，不连
        let made = Set(plan.topics.map(\.code))
        for index in plan.topics.indices {
            plan.topics[index].related.removeAll { if case .new(let code) = $0.topic { !made.contains(code) } else { false } }
            let code = plan.topics[index].code
            guard let first = facets[.new(code)]?.first else { continue }
            for wanted in opened[code] ?? [] {
                guard let cell = question.cells[wanted] else {
                    wrong(code, "\(code) 要带上 \(wanted)，材料里没有这个号")
                    continue
                }
                guard taken.insert(wanted).inserted else {
                    wrong(code, "\(wanted) 带了两回：一格只能带进一个主题")
                    continue
                }
                for one in cell.said { plan.fresh.append(.init(said: one.said, entry: one.entry, spot: first)) }
            }
        }
    }

    // MARK: - 待归类

    private mutating func wait(_ code: String, _ indices: [Int], _ lines: [PlaceAnswer.Line]) {
        let said = indices.map { question.entry.claims[$0].id }, block = answer.blocks[code], name = PlaceAnswer.noted(block?["先叫"] ?? "")
        if code.first == "W" {
            guard let cell = question.cells[code] else {
                wrong(indices[0], "第 \(indices[0] + 1) 句写的 \(code)，材料里没有这个号")
                return
            }
            // 那一格正好要带进新主题：这几句讲的是同一件事，跟着一起进去
            if let into = plan.topics.first(where: { opened[$0.code]?.contains(code) == true })?.code, let first = facets[.new(into)]?.first {
                for index in indices { plan.fresh.append(.init(said: question.entry.claims[index], entry: question.entry.entry, spot: first)) }
                return
            }
            plan.rest.append(.init(op: .wait, to: cell.id, claims: said, name: name.isEmpty || name == cell.name ? nil : name))
            return
        }
        guard let block, !name.isEmpty else {
            wrong(code, "用了 \(code)，后面" + (block == nil ? "没有写 \(code) 那一段" : "那一段没写「先叫」"))
            return
        }
        let trunk = block["添主干"].flatMap { PlaceAnswer.trunk(SettleText.parts($0)) }
        let near = PlaceAnswer.codes(block["靠近"], "*").compactMap { question.topics[$0]?.id ?? question.limbs[$0]?.id }
        let missing = block["还差"] ?? ""
        if missing.isEmpty { nicer(code, "\(code) 没写「还差」") }
        if trunk == nil, near.isEmpty { nicer(code, "\(code) 的「靠近」和「添主干」都没写，写一样") }
        if let trunk, let there = question.limbs.first(where: { !$0.key.contains(where: \.isNumber) && $0.value.name == trunk.name })?.key {
            nicer(code, "\(code) 要添的主干「\(trunk.name)」已经有了，就是 \(there)")
        }
        let why = KnowledgeWording.joined([lines[indices[0]].why, Self.lacking(missing)].map(shown))
        plan.rest.append(.init(op: .wait, claims: said, near: near, name: name, why: why,
                               trunk: trunk.map { .init(name: $0.name, takes: $0.takes, excludes: $0.excludes) }))
    }

    /// 「还差」那一栏接在「为什么」后面怎么说。说明书教它写「再来一条讲……的」，接成「还差一条讲……的」；别的写法（「内容够了，添上主干就能新建」）原样接
    private static func lacking(_ missing: String) -> String {
        guard let again = missing.prefixMatch(of: /再[来有加收添]/) else { return missing }
        return "还差" + missing[again.range.upperBound...]
    }
}
