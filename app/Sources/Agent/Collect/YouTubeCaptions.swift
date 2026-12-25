import Foundation
import Shared

/// YouTube 的字幕（YouTube这条线第 03 张）变成视频文字的一段段（和转写出来的同一个样子，存进 .视频文字.json）。
/// 插件交来的是播放器自己要回来的 json3 原样：每个 event 是屏幕上的一行（tStartMs、dDurationMs 毫秒，segs 里一截截 utf8 拼起来）；
/// 自动字幕一行常常只有半句，还夹着只有换行的 event（aAppend）。这里先把每行读出来，再并成一句句（CaptionLines）。
enum YouTubeCaptions {
    typealias Segment = ItemDetail.TranscriptSegment

    static func segments(_ events: [JSONValue]) -> [Segment] {
        CaptionLines.merge(events.compactMap(line))
    }

    /// 一个 event 读成一行：没有字的（只有换行、只定位置的）不要
    private static func line(_ event: JSONValue) -> Segment? {
        guard let start = event["tStartMs"].number, let pieces = event["segs"].array else { return nil }
        let text = pieces.compactMap { $0["utf8"].string }.joined()
            .replacingOccurrences(of: "\n", with: " ")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !text.isEmpty else { return nil }
        let duration = max(event["dDurationMs"].number ?? 0, 0)
        return Segment(start: start / 1000, end: (start + duration) / 1000, text: text)
    }
}
