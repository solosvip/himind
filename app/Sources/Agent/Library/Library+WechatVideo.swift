import Foundation
import Shared

extension Library {
    /// 公众号文章的原文链接（原版里的视频点了去这里现取，WechatVideos）；不是公众号文章、没有这一条是 nil
    func wechatArticleLink(item: Int64) throws -> URL? {
        guard let found = try database.detailItem(item), found.source == Source.wechat.id else { return nil }
        return URL(string: found.url)
    }

    /// 原版里这段视频存好在资料库里的那份（公众号这条线第 23 张）：放的时候直接放它，不去微信；没存好、文件不在了是 nil
    func storedWechatVideo(item: Int64, video: String) throws -> URL? {
        guard let (folder, file) = try wechatVideoRecord(item: item, video: video), file.state == .done else { return nil }
        let path = root.appending(path: folder, directoryHint: .isDirectory)
            .appending(path: Contents.File.Kind.video.folder, directoryHint: .isDirectory).appending(path: file.name)
        return FileManager.default.fileExists(atPath: path.path) ? path : nil
    }

    /// 原版里这段视频在资料库里叫什么、下没下（播放器上的下载、删除照它，第 23 张）；核心库里还没记这段是 nil
    func wechatVideoFile(item: Int64, video: String) throws -> (name: String, state: ItemDetail.Medium.State)? {
        try wechatVideoRecord(item: item, video: video).map { ($0.file.name, Self.shown($0.file.state)) }
    }

    /// 导出原版里的一个视频（第 23 张第三步）：不是公众号文章回 nil（照推文的认）。存好的拷本机那份，没存的照记着的地址由下载工人现取；
    /// 这一篇里没有这个视频 404，原网站已经没有了的 410。公众号的视频只有一档，不看几 p
    func wechatVideoExport(item: Int64, file name: String) throws -> VideoExport? {
        guard let found = try database.detailItem(item), found.source == Source.wechat.id else { return nil }
        guard let record = try database.downloads.files(of: item).first(where: { $0.kind == .video && $0.name == name }),
              WechatVideoFile.video(in: record.download) != nil
        else { throw Rejection(status: 404, message: "此收藏中没有此视频：\(name)") }
        return try recordedVideoExport(item: item, folder: found.folder, record: record)
    }

    /// 这一条的文件夹、这段视频那一行；不是公众号文章、没记这段是 nil
    private func wechatVideoRecord(item: Int64, video: String) throws -> (folder: String, file: DownloadRecords.ItemFile)? {
        guard let found = try database.detailItem(item), found.source == Source.wechat.id else { return nil }
        let address = WechatVideoFile.address(video)
        return try database.downloads.files(of: item).first { $0.kind == .video && $0.download == address }.map { (found.folder, $0) }
    }
}
