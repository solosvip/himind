import Foundation

extension Library {
    /// 导出一条抖音视频（抖音这条线第 03 张）：不是抖音的回 nil（照推文的认）。只记一档（只带视频编号的地址），不看几 p；
    /// 存好的拷本机那份，没存的照记着的地址由下载工人现取；这一条里没有这个视频 404
    func douyinVideoExport(item: Int64, file name: String) throws -> VideoExport? {
        guard let found = try database.detailItem(item), found.source == Source.douyin.id else { return nil }
        guard let record = try database.downloads.files(of: item).first(where: { $0.kind == .video && $0.name == name })
        else { throw Rejection(status: 404, message: "此收藏中没有此视频：\(name)") }
        return try recordedVideoExport(item: item, folder: found.folder, record: record)
    }
}
