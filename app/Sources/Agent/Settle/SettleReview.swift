import Foundation

/// 一条收藏归进树上的几句，各站不站得住。查证的最后一问照它写总评；它没写出来的、一句要查的都没有的，照这几句的记号写。
struct SettleReview: Sendable, Equatable {
    struct Said: Sendable, Equatable {
        /// 这条收藏里是怎么说的
        var text: String
        /// 它落在树上的那一句的记号；没查的没有
        var mark: Knowledge.Mark?
        var relation = Knowledge.Relation.same
        var fault: Knowledge.Fault?
        var note = ""
    }

    private(set) var said: [Said] = []

    init(_ said: [Said]) { self.said = said }

    /// 一份归好的里头，这个条目自己的几句。asking 是正要问的，还没有结果，不算
    init(_ plan: SettlePlan, of entry: String, fresh: [Int: SettlePlan.Verdict], old: [String: SettlePlan.Verdict], asking: Set<VerifyQuestion.Key> = []) {
        func add(_ one: Knowledge.Pending.Said, _ verdict: SettlePlan.Verdict?, _ known: Knowledge.Mark?, _ relation: Knowledge.Relation) {
            let remark = verdict?.remarks.first { $0.said == one.id }
            said.append(.init(text: one.text, mark: verdict?.mark ?? known, relation: relation, fault: remark?.fault, note: remark?.note ?? ""))
        }
        for (index, one) in plan.fresh.enumerated() where one.entry == entry && !asking.contains(.fresh(index)) {
            add(one.said, fresh[index], one.said.kind == .opinion ? .opinion : nil, .same)
        }
        for hold in plan.holds where !asking.contains(.old(hold.claim.id)) { add(hold.said, old[hold.claim.id], hold.claim.mark, hold.relation) }
    }

    // MARK: - 给查证的最后一问看

    /// 水温从 88 度提到 92 度，酸味会轻［已证实］有遗漏：没说是浅烘的豆子
    var lines: [String] {
        said.map { one in
            let mark = one.mark?.name ?? "没查"
            let about = one.relation == .against ? "［和树上一句说得相反，那一句\(mark)］" : "［\(mark)］"
            return one.text + about + (one.fault.map { $0.name + (one.note.isEmpty ? "" : "：" + one.note) } ?? "")
        }
    }

    // MARK: - 照记号写

    private enum Standing: CaseIterable {
        case confirmed, single, disputed, wrong, outdated, unchecked, opinion

        var name: String {
            switch self {
            case .confirmed: "已证实"
            case .single: "单一来源"
            case .disputed: "有争议"
            case .wrong: "有误"
            case .outdated: "已过时"
            case .unchecked: "未查证"
            case .opinion: "观点"
            }
        }
    }

    /// 要查的一句都没查成（没有上网的工具、交回来的凭据都不认）：AI 写的总评没凭没据，不用
    var isBlind: Bool {
        let facts = said.map(Self.standing).filter { $0 != .opinion }
        return !facts.isEmpty && facts.allSatisfy { $0 == .unchecked }
    }

    /// 能信多少。一句都没归进树上的是 nil
    var summary: VerifyAnswer.Review? {
        guard !said.isEmpty else { return nil }
        let counts = Dictionary(grouping: said, by: Self.standing).mapValues(\.count), missing = said.count { $0.fault == .missing }
        var tally = Standing.allCases.compactMap { standing in counts[standing].map { "\(standing.name) \($0) 句" } }
        if missing > 0 { tally.append("其中有遗漏 \(missing) 句") }
        return .init(text: Self.verdict(counts, missing), why: tally.joined(separator: "，"))
    }

    private static func verdict(_ counts: [Standing: Int], _ missing: Int) -> String {
        func count(_ standing: Standing) -> Int { counts[standing] ?? 0 }
        let facts = counts.values.reduce(0, +) - count(.opinion), bad = count(.wrong) + count(.outdated)
        if facts == 0 { return "个人看法" }
        if count(.unchecked) == facts { return "未查证" }
        if bad > 0 { return "\(bad) 处不准" }
        if count(.disputed) > 0 { return "\(count(.disputed)) 处有争议" }
        if count(.confirmed) == facts { return missing > 0 ? "可信，有遗漏" : "可信" }
        return count(.confirmed) > 0 ? "部分已证实" : "单一来源"
    }

    private static func standing(_ one: Said) -> Standing {
        if one.fault == .wrong { return .wrong }
        if one.fault == .outdated { return .outdated }
        guard let mark = one.mark else { return .unchecked }
        // 说得相反的：树上那一句对，它就不对
        if one.relation == .against { return mark == .confirmed ? .wrong : mark == .wrong ? .confirmed : .disputed }
        switch mark {
        case .confirmed: return .confirmed
        case .single: return .single
        case .disputed: return .disputed
        case .wrong: return .wrong
        case .opinion: return .opinion
        }
    }
}
