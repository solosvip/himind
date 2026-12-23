import Foundation
import Shared

extension Library {
    /// 公众号原版里能转文字的视频（公众号这条线第 25 张，详情信息表「视频文字」那一行）：照 内容.md 的先后，带视频编号、文件名、第几个、转到哪了。
    /// 照核心库里记着的文件列，存的时候就是从 内容.md 那份名单写进去的，点「转写」交的文件名一定认得。
    /// 不照原始数据现算：现算要把整篇从头生成两遍，真文章两三秒，这期间后台别的请求都在等。
    /// 没有视频的、原始数据不在了（转不了）的是 nil
    func articleVideos(item: Int64, folder: String) throws -> [SavedArticle.Video]? {
        let files = try database.downloads.articleVideos(item: item)
        let folder = root.appending(path: folder, directoryHint: .isDirectory)
        guard !files.isEmpty, FileManager.default.fileExists(atPath: folder.appending(path: Self.rawDataFile).path) else { return nil }
        let lookup = try detailLookup(item: item, folder: folder)
        let numbers = Transcripts.numbers(files.map(\.url))
        return files.map { file in
            SavedArticle.Video(video: file.video, file: file.name, number: numbers[file.url], transcript: lookup.transcript(of: file.url))
        }
    }
}

extension DownloadRecords {
    /// 公众号文章里的一段视频：文件名、记的地址、微信的视频编号
    struct ArticleVideo {
        let name: String
        let url: String
        let video: String
    }

    /// 一篇公众号文章里的视频，照文件名里的编号从小到大（编号就是 内容.md 里的先后）；别的来源的视频不是这样记地址的（WechatVideoFile），不算
    func articleVideos(item: Int64) throws -> [ArticleVideo] {
        try database.rows("SELECT name, url FROM files WHERE item_id = ? AND kind = ? ORDER BY CAST(name AS INTEGER)",
                          [.integer(item), .text(Contents.File.Kind.video.rawValue)])
            .compactMap { row in
                guard let name = row[0].text, let url = row[1].text, let video = WechatVideoFile.video(in: url) else { return nil }
                return ArticleVideo(name: name, url: url, video: video)
            }
    }
}
