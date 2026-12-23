import Foundation

// 收藏文件夹里另外记的、重写 内容.md 时要一起写进去的东西（都是隐藏文件）：翻过的译文（第 1 段第 23 张，.译文.json）、
// 转好的视频文字（视频转文字第 01 张，.视频文字.json）。重新抓取、删评论、翻译、转文字重写 内容.md 时都照它，后加的东西不丢。
struct Annotations: Sendable, Equatable {
    static let none = Annotations()

    var translations: Translations = .none
    var transcripts: Transcripts = .none

    static func read(in folder: URL) -> Annotations {
        Annotations(translations: .read(in: folder), transcripts: .read(in: folder))
    }
}
