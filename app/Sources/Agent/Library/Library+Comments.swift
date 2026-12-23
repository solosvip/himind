import Foundation
import Shared

// 删评论（CommentAPI，第 1 段第 11 张工单）：立即彻底删，不能撤销。先照删好的原始数据把 内容.md 算出来，两份写好了再记核心库：
// 删除名单、这条收藏里不再算有它们、列表的样子和图片（删掉的评论的图片连文件一起不要，后面的图片编号跟着挪）。
// 插件重新抓取时名单里的跳过（Library.collect 的 skippingDeleted）。
extension Library {
    func deleteComments(_ request: CommentAPI.Delete) throws -> CommentAPI.Deleted {
        guard let item = try database.detailItem(request.id) else { throw Rejection(status: 404, message: "此收藏不存在，可能已被删除") }
        guard let source = self.source(item.source) else {
            throw Rejection(status: 400, message: "暂不支持此来源：\(item.source)")
        }
        let folder = root.appending(path: item.folder, directoryHint: .isDirectory)
        guard !item.needsCompletion, let raw = try existingRawData(in: folder), let comments = source.adapter.comments(in: raw) else {
            throw Rejection(status: 409, message: "此收藏没有评论，可能仅保存了链接，或原始数据已不在文件夹中")
        }
        let chosen: Set<String> = switch request.keep {
        case .author: Set(comments.filter { !$0.byAuthor }.map(\.id))
        case nil: Set(request.comments ?? []).intersection(comments.map(\.id))
        }
        // 按编号先后（照评论区的顺序）
        let deleted = comments.map(\.id).filter(chosen.contains)
        guard !deleted.isEmpty else { return CommentAPI.Deleted(deleted: []) }
        let rule = DownloadRecords.Rule(download: try downloadsMedia(source))
        let contents = try write(source, source.adapter.removing(chosen, from: raw), saved: item.savedAt, to: folder, item: request.id, rule: rule)
        let plan = try database.removeComments(item: request.id, source: source.id, ids: deleted, contents: contents, rule: rule, at: now())
        rename(plan, item: request.id, in: folder)
        changes.record([request.id])
        queueSemantic([request.id])
        return CommentAPI.Deleted(deleted: deleted)
    }
}
