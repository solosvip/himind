import Foundation
import Shared

/// 他交出来以后要做的：写哪几件、各照哪几条写、想法和吩咐（知识库第 42 张）。另写的话分清了（KeepNote）就照它改
struct KeepJob: Sendable {
    let plan: KeepPlan
    var picks: KeepPicks
    /// 要写的几件，照一屏上的先后，他另写的在最后
    private(set) var uses: [KeepPlan.Use]
    private(set) var idea = "", order = ""
    /// 为他另写的那件又列给 AI 看过的几条
    var seen: [String] = []
    /// 一屏上摆出来过收藏的是哪几件：勾没勾照他的；没摆出来的照助手弄好的
    private let shown: Set<String>

    init(plan: KeepPlan, picks: KeepPicks) {
        (self.plan, self.picks, uses) = (plan, picks, KeepForm.wanted(plan, picks))
        shown = Set(uses.map(\.id))
    }

    /// 他点过、写过的才算：一样没动的，没选的几件不算他不要
    var passed: [String] { picks.isHis ? plan.uses.filter { one in !uses.contains { $0.id == one.id } }.map(\.text) : [] }

    mutating func hear(_ note: KeepNote.Read, _ blocks: [AssistantFormAPI.Block]) {
        (idea, order) = (note.idea, note.order)
        for (block, ids) in [(KeepForm.why, note.reasons), (KeepForm.kind, note.shelves)] where !ids.isEmpty && picks.picks[block] != nil {
            picks.picks[block] = ids.map(String.init)
            picks.touched.append("\(block)/\(ids[0])")
        }
        if note.skips {
            picks.picks[KeepForm.use] = [KeepPlan.none]
        } else if !note.named.isEmpty || note.other != nil {
            let on = (picks.picks[KeepForm.use] ?? []).filter { $0 != KeepPlan.none } + note.named
            picks.picks[KeepForm.use] = on
            uses = plan.uses.filter { on.contains($0.id) }
            if let other = note.other {
                uses.append(other)
                picks.picks[KeepPlan.own] = [other.text]
            }
        }
        if note.skips { uses = [] }
        // 摆着的那几件不写了，它们底下勾着的几条也没用上
        let used = Set(uses.filter { shown.contains($0.id) }.flatMap(\.ties).map(\.key))
        picks.picks[KeepForm.with] = picks.picks[KeepForm.with]?.filter { plan.topic != nil || used.contains($0) }
        picks.chosen = KeepForm.chosen(blocks, picks)
    }

    /// 照哪几条写：开头那条，和勾着的。补进旧页的没有开头那条，只有勾着的
    func keys(of use: KeepPlan.Use) -> [String] {
        let on = Set(picks.picks[KeepForm.with] ?? []), ties = use.ties.filter { shown.contains(use.id) ? on.contains($0.key) : $0.isOn }.map(\.key)
        return plan.topic == nil ? plan.heads.prefix(1) + ties.filter { $0 != plan.heads.first } : ties
    }
}

/// 写完聊天里答的那一句
struct KeepSaid {
    struct Page {
        var name: String, draft: KeepDraft
        /// 补进已经有的一页；是哪一页，没有新东西的是 nil
        var isOld: Bool, topic: String?
    }

    var pages: [Page] = []
    var failed: [(name: String, why: String)] = []
    var dropped = 0
    var relabeled = false

    var text: String {
        guard !pages.isEmpty || !failed.isEmpty else { return relabeled ? "没有写进知识库，收藏原因和分类已改好。" : "没有写进知识库。" }
        let written = pages.filter { $0.topic != nil }, count = written.reduce(0) { $0 + $1.draft.count }
        let clashes = written.reduce(0) { $0 + $1.draft.clashes.count }
        var parts: [String] = []
        if !written.isEmpty {
            let what = [count > 0 ? "\(count) 件事" : nil, clashes > 0 ? "\(clashes) 处说法相反" : nil].compactMap(\.self).joined(separator: "，")
            parts.append((written.allSatisfy(\.isOld) ? "补好了" : "写好了") + (what.isEmpty ? "。" : "：\(what)。"))
        }
        if dropped > 0 { parts.append("有 \(dropped) 行和原文对不上，没有写进去。") }
        for one in pages where one.topic == nil { parts.append("「\(one.name)」上已经都有了，没有新的要写。") }
        for one in failed { parts.append("「\(one.name)」没有写成：\(one.why.last == "。" ? one.why : one.why + "。")") }
        return parts.joined() + written.compactMap(\.topic).map { AssistantCites.Cite(key: $0).mark }.joined()
    }
}
