import Foundation
import Shared

// 聊定了的一页怎么存盘、怎么整回撤掉（知识库第 42 张）：写的那一页、记下的他怎么选，要么都在，要么都没有。
extension Library {
    /// 写进知识树，记下这一回；page 是以后再说就改的那一页。一样都没动的回 nil
    func finishKeep(_ draft: KeepDraft, _ talk: KeepTalk, by line: Int64, _ said: [KeepRecords.Said], model: String, seen: [String]) throws -> KeepDone? {
        var talk = talk, done: KeepDone?
        do {
            try database.together {
                try sweepKeeps()
                guard let key = talk.items.first, let id = try extractItem(key), let title = try lookup([id]).first.map({ KnowledgeStore.title($0.lead) })
                else { throw KeepWords.gone }
                let item = try knowledge.enroll(id), sources = try keepSources(Set(draft.keys + draft.shots + talk.items))
                done = try knowledge.keep(draft, head: key, title: KeepWords.brief(title), from: sources, model: model, at: now()) { turn, made in
                    // 前面已经写过一页的，那以前说的记在那一回里
                    let since = said.lastIndex(where: \.hasWritten).map { Array(said[($0 + 1)...]) } ?? said
                    let heard = since.map(\.said).filter { !$0.isEmpty && !KeepWords.isClick($0) }
                    try database.keeps.add(.init(line: line, item: item, told: said.first?.answer ?? "", offered: said.flatMap(\.replies), said: heard,
                                                 model: model, turn: turn, topic: made.topic, seen: seen), at: now())
                    talk.topic = made.topic
                    try database.keeps.update(talk)
                }
            }
        } catch {
            knowledge.shape.reset()
            throw error
        }
        return done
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

    /// 撤掉这一句写的那一回；以前摆一屏的时候一起改的收藏原因、分类也退回。这一句没写过的回 false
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
