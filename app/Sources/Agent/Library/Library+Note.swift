import Foundation
import Shared

// 打开一条图文时的详情（NoteAPI，公众号这条线第 08 张）：照文件夹里的 .原始数据.json 现算（各来源的适配器画），图片下好没有查核心库，
// 视频笔记转文字转到哪了查收藏文件夹的 .视频文字.json 和转文字队伍（小红书这条线第 08 张）。只读不写。
extension Library {
    /// 没有这一条、只存了链接还没内容、原始数据读不懂、这一条不是图文，都是 nil
    func note(_ id: Int64) throws -> NoteAPI.Reply? {
        guard let item = try database.detailItem(id), !item.needsCompletion, let source = self.source(item.source) else { return nil }
        let folder = root.appending(path: item.folder, directoryHint: .isDirectory)
        guard let raw = try existingRawData(in: folder) else { return nil }
        var lookup = try detailLookup(item: id, folder: folder)
        lookup.avatars = try avatars(source: item.source, authors: source.adapter.people(in: raw))
        guard var reply = source.adapter.note(raw, id: id, lookup: lookup) else { return nil }
        // 只在备份里的图、视频（待定第 163 张）：和推文详情、公众号原版同一份
        reply.backup = try database.tidy.detail(folder: item.folder, item: id)
        return reply
    }
}
