import Foundation

extension Library {
    /// 导出小红书视频笔记的视频（小红书这条线第 06 张）：不是小红书的回 nil（照推文的认）。一篇一个视频、只记一档（XhsVideo 挑的那档），
    /// 不看几 p；这一篇里没有这个视频 404
    func xhsVideoExport(item: Int64, file name: String) throws -> VideoExport? {
        guard let found = try database.detailItem(item), found.source == Source.xhs.id else { return nil }
        guard let record = try database.downloads.files(of: item).first(where: { $0.kind == .video && $0.name == name })
        else { throw Rejection(status: 404, message: "此收藏中没有此视频：\(name)") }
        return try recordedVideoExport(item: item, folder: found.folder, record: record)
    }
}
