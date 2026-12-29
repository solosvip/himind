import Foundation
import Shared

// 用户在「提示词」那一页改的（提示词第 06 张）：题目、分类、标星、废纸篓、分类表。换图在 Library+PromptChoices。库里怎么改在 PromptChanges；这里记一步撤销、
// 把它的 提示词.md 照新的重写、告诉开着的窗口。文件夹的名字不跟着改：交给过 AI 的路径照样有效。
extension Library {
    func editPrompt(_ ask: PromptAPI.Edit) throws -> Undoable<MarkAPI.Marked> {
        let step = try database.together {
            if let category = ask.category { return try database.prompts.move(ask.id, to: category) }
            return try database.prompts.retitle(ask.id, Self.promptTitle(ask.title ?? ""))
        }
        guard let step else { return .init(.init(changed: []), undo: nil) }
        return .init(.init(changed: [ask.id]), undo: promptsChanged([ask.id], rewrite: true, step))
    }

    /// 题目只占一行，头尾的空白去掉
    private static func promptTitle(_ text: String) throws(Rejection) -> String {
        let title = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !title.isEmpty else { throw .badRequest("题目不能为空") }
        guard title.count <= PromptAPI.maxTitle else { throw .badRequest("题目最多 \(PromptAPI.maxTitle) 个字") }
        return title
    }

    func starPrompt(_ ask: PromptAPI.Starring) throws -> Undoable<MarkAPI.Marked> {
        guard try database.prompts.row(ask.id) != nil else { throw Rejection(status: 404, message: "找不到这条提示词，可能已被删除") }
        let was = try database.together { try database.prompts.mark([ask.id], .starred, ask.starred, at: now()) }
        return marked(was, .starred(was))
    }

    func trashPrompts(_ ask: TrashAPI.Trash) throws -> Undoable<MarkAPI.Marked> {
        let was = try database.together { try database.prompts.mark(ask.ids, .trashed, ask.trashed, at: now()) }
        return marked(was, .trashed(was))
    }

    private func marked(_ was: [Int64: String?], _ step: PromptRecords.Step) -> Undoable<MarkAPI.Marked> {
        guard !was.isEmpty else { return .init(.init(changed: []), undo: nil) }
        let ids = was.keys.sorted()
        return .init(.init(changed: ids), undo: promptsChanged(ids, step))
    }

    /// 彻底删除废纸篓里的几条，不写是全部；文件夹、缓存里的小图一起删
    func purgePrompts(_ ids: [Int64]?) throws -> TrashAPI.Purged {
        let doomed = try database.prompts.trashed(only: ids)
        guard !doomed.isEmpty else { return .init(purged: []) }
        try database.together { for one in doomed { try database.prompts.remove(one.id) } }
        doomed.forEach(removePromptFiles)
        changes.recordPrompts(doomed.map(\.id))
        return .init(purged: doomed.map(\.id))
    }

    // MARK: - 分类

    func addPromptCategory(_ ask: PromptAPI.NewCategory) throws -> Undoable<PromptAPI.Category> {
        let made = try database.together { try database.prompts.addCategory(ask.kind, ask.name) }
        return .init(made, undo: promptsChanged([], .added(made.id)))
    }

    func renamePromptCategory(_ ask: PromptAPI.CategoryName) throws -> PromptAPI.Category {
        let inside = try database.together { try database.prompts.renameCategory(ask.id, ask.name) }
        promptsChanged([], rewriting: inside)
        guard let now = try database.prompts.categories().first(where: { $0.id == ask.id }) else { throw ItemCategories.Problem.missing }
        return now
    }

    func removePromptCategory(_ id: Int64) throws -> Undoable<MarkAPI.Marked> {
        let step = try database.together { try database.prompts.removeCategory(id) }
        guard case .removed(_, let prompts) = step else { return .init(.init(changed: []), undo: nil) }
        return .init(.init(changed: prompts), undo: promptsChanged(prompts, rewrite: true, step))
    }

    // MARK: - 撤销，和改完要跟着做的

    /// 撤一步。换回了原来的图的回是哪几条：文件还要再拷一份，拷好了才跟窗口说（showPictures）
    func undoPrompts(_ step: PromptRecords.Step) throws -> [Int64] {
        guard case .pictured(let id, _, _) = step else {
            let ids = try database.together { try database.prompts.undo(step) }
            promptsChanged(ids, rewriting: ids)
            return []
        }
        let had = try database.prompts.media(of: id), ids = try database.together { try database.prompts.undo(step) }
        dropPromptFiles(had, of: id)
        return ids
    }

    /// 记一步撤销，回它的编号
    private func promptsChanged(_ ids: [Int64], rewrite: Bool = false, _ step: PromptRecords.Step) -> Int64 {
        promptsChanged(ids, rewriting: rewrite ? ids : [])
        return undoLog.record(.prompt(step))
    }

    /// 告诉窗口哪几条变了（分类每回都跟着给）；写着题目、分类的 提示词.md 照新的重写，没写成的不挡着
    private func promptsChanged(_ ids: [Int64], rewriting: [Int64]) {
        for id in rewriting {
            do { try writePromptFile(id) } catch { AgentLog.write("提示词：第 \(id) 条的 \(Self.promptFile) 没重写成：\(error)") }
        }
        changes.recordPrompts(ids)
    }

    /// 这条的 提示词.md 在哪；让人手动删掉、挪走了的重写一份
    func promptPlace(_ id: Int64) throws -> PromptAPI.Place {
        guard let row = try database.prompts.row(id) else { throw Rejection(status: 404, message: "找不到这条提示词，可能已被删除") }
        let folder = promptFolder(row.folder), file = folder.appending(path: Self.promptFile)
        if !FileManager.default.fileExists(atPath: file.path) {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try writePromptFile(id)
        }
        return .init(path: file.path)
    }
}
