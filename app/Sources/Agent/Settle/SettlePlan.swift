import Foundation

/// 一份条目归好了、还没交给「存」：哪句去哪、要新建什么。查证的结果添在这上面，再一起变成一步步（SettleSteps）。
struct SettlePlan: Sendable, Equatable {
    /// 已有的主题（真的号），或者这一回要新建的（N1）
    enum Topic: Sendable, Hashable {
        case there(String), new(String)
    }

    /// 哪个主题的哪一面。已经有的那一面带着号
    struct Spot: Sendable, Hashable {
        var topic: Topic
        var facet: String
        var id: String?
    }

    struct NewTopic: Sendable, Equatable {
        struct Related: Sendable, Equatable {
            var topic: Topic
            var why: String
        }

        /// N1
        var code: String
        var name: String
        /// 挂在哪一处（真的号）；要开新分支的，开在它下面
        var under: String
        var branch: PlaceAnswer.Trunk?
        var related: [Related] = []
    }

    /// 要放上树的一句
    struct Fresh: Sendable, Equatable {
        var said: Knowledge.Pending.Said
        /// 它是哪个条目的：从待归类里带上来的，是别的条目
        var entry: String
        var spot: Spot
    }

    /// 撑着树上的一句，或者反着它
    struct Hold: Sendable, Equatable {
        var claim: SettleGround.Claim
        var said: Knowledge.Pending.Said
        var relation: Knowledge.Relation
    }

    /// 查证给一句定的
    struct Verdict: Sendable, Equatable {
        /// 收藏里原来那句差在哪。没写 fault 的是对得上了，以前记的去掉
        struct Remark: Sendable, Equatable {
            /// 条目里那一句的号
            var said: String
            var fault: Knowledge.Fault?
            var note = ""
        }

        /// 没有的是没查
        var mark: Knowledge.Mark?
        var why: String
        /// 改准、改对以后的那句
        var text: String?
        var checked: [Knowledge.Check] = []
        /// 树上的老句子以前核过、还作数的几处：和这回的一起存回去，改对的那一句不带
        var earlier: [Knowledge.Check] = []
        var remarks: [Remark] = []
    }

    var topics: [NewTopic] = []
    var fresh: [Fresh] = []
    var holds: [Hold] = []
    /// 待归类、不上树的：不用查证，照交
    var rest: [Knowledge.Settle.Step] = []
}

/// 归好的一份、加上查证的结果，变成交给「存」的一步步
struct SettleSteps {
    typealias Step = Knowledge.Settle.Step

    private(set) var steps: [Step] = []
    private var count = 0
    /// 这一回建的几样各叫什么（$1）
    private var branches: [String: String] = [:]
    private var topics: [String: String] = [:]
    private var facets: [SettlePlan.Spot: String] = [:]

    /// fresh 照 plan.fresh 里第几句，old 照树上那句的号；review 是这个条目的总评
    init(_ plan: SettlePlan, fresh: [Int: SettlePlan.Verdict] = [:], old: [String: SettlePlan.Verdict] = [:], review: VerifyAnswer.Review? = nil) {
        for topic in plan.topics { open(topic) }
        for (index, one) in plan.fresh.enumerated() { plant(one, fresh[index]) }
        var held: Set<String> = []
        for claim in plan.holds.map(\.claim) where held.insert(claim.id).inserted {
            hold(claim, plan.holds.filter { $0.claim.id == claim.id }, old[claim.id])
        }
        for topic in plan.topics {
            for other in topic.related { steps.append(Step(op: .relate, topics: [real(.new(topic.code)), real(other.topic)], why: other.why)) }
        }
        steps += plan.rest
        if let review { steps.append(Step(op: .review, text: review.text, why: review.why)) }
    }

    private mutating func ref() -> String {
        count += 1
        return "$\(count)"
    }

    private func real(_ topic: SettlePlan.Topic) -> String {
        switch topic {
        case .there(let id): id
        case .new(let code): topics[code] ?? code
        }
    }

    private mutating func open(_ topic: SettlePlan.NewTopic) {
        var under = topic.under
        if let branch = topic.branch {
            let key = under + " " + SettleText.letters(branch.name)
            if branches[key] == nil {
                let made = ref()
                branches[key] = made
                steps.append(Step(op: .branch, to: under, name: branch.name, takes: branch.takes, excludes: branch.excludes, ref: made))
            }
            under = branches[key]!
        }
        let made = ref()
        topics[topic.code] = made
        steps.append(Step(op: .topic, to: under, name: topic.name, ref: made))
    }

    /// 那一面：已经有的是它的号，没有的先开出来
    private mutating func facet(_ spot: SettlePlan.Spot) -> String {
        if let there = spot.id ?? facets[spot] { return there }
        let made = ref()
        facets[spot] = made
        steps.append(Step(op: .facet, topic: real(spot.topic), name: spot.facet, ref: made))
        return made
    }

    private mutating func plant(_ one: SettlePlan.Fresh, _ verdict: SettlePlan.Verdict?) {
        let facet = facet(one.spot)
        guard let verdict, let mark = verdict.mark else {
            // 观点、没查的：标成什么由「存」照类别定
            steps.append(Step(op: .claim, facet: facet, said: one.said.id, why: verdict?.why))
            return
        }
        // 有误的：原来那句照放，改对的那句另添
        let wrong = mark == .wrong
        steps.append(Step(op: .claim, facet: facet, said: one.said.id, text: wrong ? nil : verdict.text, mark: mark, why: verdict.why,
                          checked: verdict.checked))
        remark(verdict)
        if wrong { right(verdict, one.said.kind, in: facet) }
    }

    /// 收藏里原来的几句差在哪：等它们都放上树了再记
    private mutating func remark(_ verdict: SettlePlan.Verdict) {
        for one in verdict.remarks { steps.append(Step(op: .remark, said: one.said, fault: one.fault, why: one.fault == nil ? nil : one.note)) }
    }

    /// 改对的那一句：没有哪条收藏这么说，出处是查到的那几处。said 是正好这么说的那一句
    private mutating func right(_ verdict: SettlePlan.Verdict, _ kind: Knowledge.Kind, in facet: String, said: String? = nil) {
        guard let text = verdict.text, !verdict.checked.isEmpty else { return }
        steps.append(Step(op: .claim, facet: facet, said: said, text: text, kind: kind, mark: .confirmed, why: verdict.why,
                          checked: verdict.checked))
    }

    private mutating func hold(_ claim: SettleGround.Claim, _ holds: [SettlePlan.Hold], _ verdict: SettlePlan.Verdict?) {
        let wrong = verdict?.mark == .wrong
        // 老句子错了，说得对的正是这一回新来的那句：改对的那句就由它撑着
        let right = wrong ? holds.first { $0.relation == .against && Self.says($0.said.text, verdict?.text ?? "") } : nil
        for hold in holds where hold != right { steps.append(Step(op: .support, claim: claim.id, said: hold.said.id, relation: hold.relation)) }
        guard let verdict, let mark = verdict.mark else { return }
        steps.append(Step(op: .check, claim: claim.id, text: wrong ? nil : verdict.text, mark: mark, why: verdict.why,
                          checked: verdict.earlier + verdict.checked))
        if wrong { self.right(verdict, claim.kind, in: claim.facet, said: right?.said.id) }
        remark(verdict)
    }

    /// 两句是不是一个意思：数都在里头，字也重了一多半。拿不准的不算：宁可不写「这条收藏这么说」，不写错
    static func says(_ one: String, _ other: String) -> Bool {
        let numbers = { (text: String) in Set(text.matches(of: /[0-9]+(?:\.[0-9]+)?/).map { String($0.output) }) }
        guard numbers(one).isSubset(of: numbers(other)) else { return false }
        let pairs = { (text: String) in
            let letters = Array(SettleText.letters(text))
            return Set(zip(letters, letters.dropFirst()).map { String([$0, $1]) })
        }
        let a = pairs(one), b = pairs(other), less = min(a.count, b.count)
        return less > 0 && a.intersection(b).count * 2 > less
    }
}
