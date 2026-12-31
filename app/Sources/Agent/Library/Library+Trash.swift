import Foundation
import Shared

// 废纸篓和撤销（TrashAPI，第 1 段第 15 张工单）：放进废纸篓、放回能撤；彻底删除删了就找不回来（只能靠备份），不能撤。
// 撤的时候照撤销记录（UndoLog）改回去，变了的几条推给窗口；已经彻底删掉的跳过。
extension Library {
    func trash(_ request: TrashAPI.Trash) throws -> Undoable<MarkAPI.Marked> {
        try move(request.ids, to: request.trashed ? .trash : .here)
    }

    /// 归档、恢复：只有 GitHub 的项目能归档，别的来源的跳过
    func archive(_ request: TrashAPI.Archive) throws -> Undoable<MarkAPI.Marked> {
        try move(database.trash.projects(request.ids), to: request.archived ? .archive(.user) : .here)
    }

    private func move(_ ids: [Int64], to place: ItemTrash.Place) throws -> Undoable<MarkAPI.Marked> {
        let changed = try database.trash.move(ids, to: place, at: now())
        let ids = changed.map(\.id)
        changes.record(ids, content: false)
        // 放回来的有等着写介绍、整理提示词的，接着做；在来的那几条里也要有它
        if place == .here { [introBell, promptBell].forEach { $0.ring() } }
        changes.recordPrompts([])
        let undo = ids.isEmpty ? nil : undoLog.record(.trash(Dictionary(uniqueKeysWithValues: changed.map { ($0.id, $0.before) })))
        return Undoable(MarkAPI.Marked(changed: ids), undo: undo)
    }

    /// 彻底删除废纸篓里的几条（或者一个来源的整个废纸篓）：核心库的记录、这条的文件夹、缓存里的缩略图、语义索引里它的几段都删掉。
    /// 文件夹删不掉的（被别的程序占着）记进日志，核心库照样删：列表里不再有它，用户在访达里还能自己删
    func purge(_ request: TrashAPI.Purge) throws -> TrashAPI.Purged {
        let doomed = try database.trash.purgeable(ids: request.ids, source: request.source)
        let ids = doomed.map(\.id)
        guard !ids.isEmpty else { return TrashAPI.Purged(purged: []) }
        let originals = try originalsToHash(ids), prompts = try database.prompts.ids(of: ids)
        try database.trash.delete(ids) { try database.purged.note(ids, at: now()) }
        for (id, folder) in doomed {
            // 拖进来的整个挪走、在后台收拾，下面就找不到它的文件夹了；挪不动的照旧当场删
            if let name = originals[id] { _ = discardLater(folder, original: name) }
            for place in [root.appending(path: folder, directoryHint: .isDirectory), thumbnailFolder(item: id)] {
                guard FileManager.default.fileExists(atPath: place.path) else { continue }
                do { try FileManager.default.removeItem(at: place) } catch { AgentLog.write("彻底删除第 \(id) 条时 \(place.path) 没删掉：\(error)") }
            }
        }
        // 核心库的编号可能被新存的那条再用上：撤销记录、语义索引里不再有它们
        undoLog.forget(items: Set(ids))
        removeSemantic(ids)
        changes.record(ids, content: false)
        // 圈出来的提示词留着，只是没有收藏可以打开了
        if !prompts.isEmpty { changes.recordPrompts(prompts) }
        return TrashAPI.Purged(purged: ids)
    }

    /// 撤一步；撤过了、太早记不住了回 410。撤不成（比如删掉的分类的名字已经被别的分类用了）的那一步留着，用户改好了还能再撤
    func undo(_ request: TrashAPI.Undo) async throws -> TrashAPI.Undone {
        guard let step = undoLog.step(request.undo) else { throw Rejection(status: 410, message: "此操作已撤销，或时间过久无法撤销") }
        let undone: TrashAPI.Undone
        var pictured: [Int64] = []
        switch step {
        case .marks(let states, let read, let starred, let withheld):
            undone = TrashAPI.Undone(changed: try database.marks.restore(states, read: read, starred: starred, withheld: withheld))
            if withheld { vectorsAllowed(undone.changed) }
        case .trash(let before):
            undone = TrashAPI.Undone(changed: try database.trash.restore(before))
            [introBell, promptBell].forEach { $0.ring() }
            changes.recordPrompts([])
        case .filed(let category, let items):
            undone = TrashAPI.Undone(changed: try database.categories.take(items, from: category))
        case .unfiled(let category, let members):
            undone = TrashAPI.Undone(changed: try database.categories.put(members, into: category))
        case .denied(let category, let item):
            try database.categories.filing.forgive(item, in: category)
            undone = TrashAPI.Undone(changed: [item])
        case .reason(let step):
            undone = TrashAPI.Undone(changed: try database.reasons.undo(step))
        case .tags(let step):
            undone = try undoTags(step)
        case .created(let category):
            // 撤新建：删掉它（已经被删掉了就算撤好了）
            let had = (try? database.categories.remove(category)) ?? []
            undone = TrashAPI.Undone(changed: had, categories: true)
        case .removed(let snapshot):
            undone = TrashAPI.Undone(changed: try database.categories.restore(snapshot), categories: true)
        case .shelved(let step):
            undone = TrashAPI.Undone(changed: try database.categories.undo(step), categories: true)
        case .media(let removal):
            undone = TrashAPI.Undone(changed: try restoreMedia(removal))
        case .prompt(let step):
            pictured = try undoPrompts(step)
            undone = TrashAPI.Undone(changed: [])
        }
        // 等拷图以前先记上撤过了：这会儿又按一下 ⌘Z，不会撤两回
        undoLog.drop(request.undo)
        changes.record(undone.changed, content: false)
        if undone.categories { categoriesChanged() }
        if !pictured.isEmpty { await showPictures(pictured) }
        return undone
    }
}
