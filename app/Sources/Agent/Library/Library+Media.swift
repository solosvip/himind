import Foundation
import Shared

// 打开一条平台视频时的详情（MediaDetail，抖音这条线第 02 张）：照文件夹里的 .原始数据.json 现算（各来源的适配器给），视频下好没有查核心库，
// 转文字转到哪了查收藏文件夹的 .视频文字.json 和核心库的转文字队伍（第 07 张，和推文详情一样）。只读不写。
extension Library {
    /// 没有这一条、只存了链接还没内容、原始数据读不懂、这一条不是视频，都是 nil。part 是多集的哔哩哔哩视频要看第几集，不写是存的时候在看的
    func media(_ id: Int64, part: Int? = nil) throws -> MediaDetail.Video? {
        guard let item = try database.detailItem(id), !item.needsCompletion, let source = self.source(item.source) else { return nil }
        let folder = root.appending(path: item.folder, directoryHint: .isDirectory)
        guard let raw = try existingRawData(in: folder) else { return nil }
        var lookup = try detailLookup(item: id, folder: folder)
        lookup.part = part
        lookup.downloading = { [biliProgress] in biliProgress[$0] }
        guard var reply = source.adapter.media(raw, id: id, lookup: lookup) else { return nil }
        // 只在备份里的视频、封面（待定第 163 张）：和推文详情、图文详情同一份
        reply.backup = try database.tidy.detail(folder: item.folder, item: id)
        return reply
    }

    /// 电脑上的「文件」的详情（第 03 张）：没有这一条、不是文件、原始数据读不懂是 nil
    func document(_ id: Int64) throws -> MediaDetail.Document? {
        guard let item = try database.detailItem(id), item.source == Source.file.id else { return nil }
        let folder = root.appending(path: item.folder, directoryHint: .isDirectory)
        guard var reply = try existingRawData(in: folder).flatMap({ LocalFileAdapter().document($0, id: id) }) else { return nil }
        reply.backup = try database.tidy.detail(folder: item.folder, item: id)
        return reply
    }
}
