import Foundation
import Shared

// 收藏文件夹里另外记的、重写 内容.md 时要一起写进去的东西（都是隐藏文件）：翻过的译文（第 1 段第 23 张，.译文.json）、
// 转好的视频文字（视频转文字第 01 张，.视频文字.json）、图里认出来的字（图片文字第 01 张，.图里的字.json）、网页自己给的封面取不到了（网页这条线第 10 张，.封面取不到，里面是那个地址）、
// GitHub 项目的中文介绍（GitHub这条线第 06 张，.介绍.json）、另外换上的封面（同一张，.封面/，ProjectCover）。
// 重新抓取、删评论、翻译、转文字、认图重写 内容.md 时都照它，后加的东西不丢。
struct Annotations: Sendable, Equatable {
    static let none = Annotations()

    var translations: Translations = .none
    var transcripts: Transcripts = .none
    /// 图里认出来的字（图片文字第 01 张，.图里的字.json）：图的下载地址 → 字
    var pictures: [String: String] = [:]
    /// 网页自己给的、后台取不到的封面地址（WebContents 当它没给封面，列表那一张改用原版的截图）
    var lostCover: String?
    /// GitHub 项目的中文介绍；没写过是 nil
    var intro: ProjectIntro?
    /// GitHub 项目另外换上的封面，写成地址（ProjectCover）；没换过是 nil
    var cover: String?
    /// GitHub 项目自己没有封面时，在仓库里找来的那张的网址（ProjectCover.Look）；没有是 nil
    var shot: String?

    static let lostCoverFile = ".封面取不到"

    static func read(in folder: URL) -> Annotations {
        Annotations(translations: .read(in: folder), transcripts: .read(in: folder), pictures: KnowledgeText.seen(in: folder),
                    lostCover: try? String(contentsOf: folder.appending(path: lostCoverFile), encoding: .utf8),
                    intro: GitHubIntro.read(in: folder), cover: ProjectCover.address(in: folder),
                    shot: ProjectCover.look(in: folder)?.found)
    }
}
