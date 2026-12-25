import Foundation
import Shared

/// 哔哩哔哩一集的字幕（哔哩哔哩这条线第 08 张）：网页登录着才有，插件连同视频一起交，raw.captions 是 { page, state, uploader, lines }。
/// page 是第几集；state 说带没带到，三种没带到的分开记，详情里各说各的；lines 照哔哩哔哩的字幕文件是 [{ from, to, content }]（秒）。
/// 机器翻成别的语言的插件不交。字段 2026-12-24 在登录着的真页面上核对过；UP 主自己传的（uploader）没碰到过真的，样子是推测。
struct BiliCaptions: Sendable, Equatable {
    enum State: String, Sendable {
        /// 带来了
        case have
        /// 这一集真的没有
        case none
        /// 网页没登录，哔哩哔哩不给
        case login
        /// 网页没要过那份单子，或者字幕文件没要回来
        case unread
    }

    /// 并到多长就先断开：一句十个字上下，三四句一段
    static let longest = 48

    let page: Int
    let state: State
    let uploader: Bool
    let segments: [ItemDetail.TranscriptSegment]

    var model: String { uploader ? "哔哩哔哩 UP 主字幕" : "哔哩哔哩自动字幕" }

    /// 没有这一样（第 08 张以前存的、在封面上存的）是 nil；写的不认识当没读到
    init?(_ raw: JSONValue) {
        guard let page = BiliFields.count(raw["page"]), page > 0 else { return nil }
        self.page = page
        uploader = raw["uploader"] == .bool(true)
        let lines = (raw["lines"].array ?? []).compactMap(Self.line)
        segments = CaptionLines.merge(lines, longest: Self.longest, spaced: true)
        let said = raw["state"].string.flatMap(State.init(rawValue:)) ?? .unread
        state = said == .have && segments.isEmpty ? .none : said
    }

    private static func line(_ raw: JSONValue) -> ItemDetail.TranscriptSegment? {
        guard let start = raw["from"].number, start >= 0, let words = raw["content"].string else { return nil }
        let text = words.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !text.isEmpty else { return nil }
        return ItemDetail.TranscriptSegment(start: start, end: max(raw["to"].number ?? start, start), text: text)
    }
}
