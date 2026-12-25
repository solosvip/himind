import Foundation

extension Library {
    /// 导出一条抖音（抖音这条线第 03 张）、哔哩哔哩（哔哩哔哩这条线第 06 张）的视频：别的来源回 nil（照推文的认）。只记一档，不看几 p；
    /// 存好的拷本机那份，没存的照记着的地址由下载工人现取；这一条里没有这个视频 404
    func recordedVideoExport(item: Int64, file name: String) throws -> VideoExport? {
        guard let found = try database.detailItem(item), [Source.douyin.id, Source.bili.id].contains(found.source) else { return nil }
        // 选集里还没下过的一集：不登记，照地址现下一份
        if let part = try unfiledBiliPart(item: item, file: name) { return VideoExport(local: nil, remote: part.address, item: item) }
        guard let record = try database.downloads.files(of: item).first(where: { $0.kind == .video && $0.name == name })
        else { throw Rejection(status: 404, message: "此收藏中没有此视频：\(name)") }
        return try recordedVideoExport(item: item, folder: found.folder, record: record)
    }
}
