import Foundation
import Shared

// 一起整理好的一回怎么存盘、怎么整回撤掉（知识库第 42 张）：写的几页、改的收藏原因和分类、记下的选择，要么都在，要么都没有。
extension Library {
    /// 写好的一页，和它用了哪几条、没写进来哪几条
    struct KeepMade: Sendable {
        var use: KeepPlan.Use
        var draft: KeepDraft
        var keys: [String]
        var left: [KeepTurn.Page.Left]
    }

    /// 回写成的几页的编号（照给的先后，没有新东西、没写成的是 nil）和改没改原因、分类。idea 是他自己写的，放在头一页
    func finishKeep(_ sheet: KeepSheet, _ made: [KeepMade], idea: String, _ turn: KeepTurn) throws -> (pages: [String?], relabeled: Bool) {
        var touched = Touched(), turn = turn, written: [String?] = []
        do {
            try database.together {
                try sweepKeeps()
                guard let item = try sheet.plan.heads.first.flatMap(extractItem) else { throw KeepWords.gone }
                turn.item = try knowledge.enroll(item)
                if sheet.plan.topic == nil, sheet.plan.heads.count == 1 { turn.edits = try relabel(item, turn.picks, &touched) }
                guard !made.isEmpty else { return try database.keeps.add(turn, at: now()) }
                let pages = made.enumerated().map { index, one in
                    KnowledgeStore.Keeping(use: one.use, draft: one.draft, idea: index == 0 ? idea : "", gaps: one.use.gaps, items: one.keys.count)
                }
                _ = try knowledge.keep(pages, from: try keepSources(Set(made.flatMap(\.keys))), model: turn.model, at: now()) { id, topics in
                    written = topics
                    turn.turn = topics.contains { $0 != nil } ? id : nil
                    turn.pages = zip(made, topics).compactMap { one, topic in topic.map { .init(topic: $0, makes: one.use.makes, left: one.left) } }
                    try database.keeps.add(turn, at: now())
                }
            }
        } catch {
            knowledge.shape.reset()
            throw error
        }
        tell(touched)
        return (written, !turn.edits.isEmpty)
    }

    /// 删掉的「整理时的选择」，满三十天的真的删：开机时、写的时候各看一回
    func sweepKeeps() throws { try database.keeps.sweep(before: now().addingTimeInterval(-30 * 86_400)) }

    private func keepSources(_ keys: Set<String>) throws -> [String: KnowledgeStore.Kept] {
        var sources: [String: KnowledgeStore.Kept] = [:]
        for key in keys {
            guard let id = try extractItem(key), let item = try knowledge.items([knowledge.enroll(id)]).values.first else { continue }
            sources[key] = .init(item: id, author: item.author ?? "", day: item.publishedAt.map { LocalTime.day($0, timeZone) })
        }
        return sources
    }

    // MARK: - 收藏原因、分类

    /// 改成他交出来的样子：他看过了，就算他定的。那一块没摆出来的不动
    private func relabel(_ item: Int64, _ picks: KeepPicks, _ touched: inout Touched) throws -> [KeepTurn.Relabel] {
        var edits: [Edit] = []
        if let wanted = picks.picks[KeepForm.why]?.compactMap({ Int64($0) }) {
            let names = Dictionary(uniqueKeysWithValues: try database.reasons.all().map { ($0.id, $0.name) })
            let had = try database.reasons.of([item])[item] ?? []
            let out = had.filter { !wanted.contains($0) }, into = wanted.filter { !had.contains($0) && names[$0] != nil }
            for (reason, add) in out.map({ ($0, false) }) + into.map({ ($0, true) }) {
                guard let step = try database.reasons.mark(.init(id: item, reason: reason, add: add), at: now()),
                      let edit = Edit.reason(step, names[reason] ?? "") else { continue }
                edits.append(edit)
            }
        }
        if let wanted = picks.picks[KeepForm.kind]?.compactMap({ Int64($0) }) {
            let known = Set(try database.categories.all().map(\.id)), had = try database.categories.of([item])[item] ?? []
            let out = had.filter { !wanted.contains($0) }, into = wanted.filter { !had.contains($0) && known.contains($0) }
            let done = try database.categories.refile(item, out: out, into: into, by: nil, at: now())
            if !done.out.isEmpty || !done.into.isEmpty { edits.append(.filed(done)) }
        }
        if !edits.isEmpty { touched.items.insert(item) }
        return edits.map { .init(item: item, edit: $0) }
    }

    // MARK: - 撤

    /// 撤掉这一句写的那一回：那几页、收藏原因和分类一起退回。这一句没写过的回 false
    func undoKeep(by line: Int64) throws -> Bool {
        guard let one = try database.keeps.turn(by: line) else { return false }
        guard !one.isUndone else { return true }
        var touched = Touched()
        do {
            try database.together {
                if let turn = one.turn, try knowledge.isStanding(turn) { _ = try knowledge.change(.init(op: .undo, turn: turn), at: now()) }
                // 他后来自己又动过的那一样不退
                for edit in one.edits.reversed() { _ = try undoing(edit.edit, edit.item, &touched) }
                try database.keeps.undo(one.id, at: now())
            }
        } catch {
            knowledge.shape.reset()
            throw error
        }
        tell(touched)
        return true
    }
}

extension KnowledgeStore {
    /// 这一回还算数：没撤过
    func isStanding(_ turn: String) throws -> Bool {
        try !database.rows("SELECT 1 FROM kb_turns WHERE id = ? AND undone_at IS NULL", [.text(turn)]).isEmpty
    }
}
