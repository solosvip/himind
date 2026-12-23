import Foundation
import Shared

/// YouTube 的字幕（YouTube这条线第 03 张）变成视频文字的一段段（和转写出来的同一个样子，存进 .视频文字.json）。
/// 插件交来的是播放器自己要回来的 json3 原样：每个 event 是屏幕上的一行（tStartMs、dDurationMs 毫秒，segs 里一截截 utf8 拼起来）；
/// 自动字幕一行常常只有半句，还夹着只有换行的 event（aAppend）。这里先把每行读出来，再按句末的标点、停顿、长度并成一句句：
/// 一段太碎，整理时模型看不出上下文，详情里一行一行跳也晃眼。
enum YouTubeCaptions {
    typealias Segment = ItemDetail.TranscriptSegment

    /// 并到多长就先断开（字数，中文一个字算一个）
    static let longest = 80
    /// 两行之间停了这么久（秒）就断开
    static let pause = 2.0

    static func segments(_ events: [JSONValue]) -> [Segment] {
        merge(events.compactMap(line))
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

    /// 几行并成一句：上一行以句末标点结尾、停顿太久、并得太长就断开。一句的结束时间不超过下一句的开始（自动字幕一行会一直挂到下下行出来）
    static func merge(_ lines: [Segment]) -> [Segment] {
        var result: [Segment] = []
        var current: Segment?
        for line in lines.sorted(by: { $0.start < $1.start }) {
            if var open = current {
                let gap = line.start - min(open.end, line.start)
                if ends(open.text) || gap > pause || open.text.count + line.text.count > longest {
                    open.end = min(open.end, line.start)
                    result.append(open)
                    current = line
                } else {
                    open.text = joined(open.text, line.text)
                    open.end = max(open.end, line.end)
                    current = open
                }
            } else {
                current = line
            }
        }
        if let current { result.append(current) }
        return result
    }

    /// 句末：。！？.!?… 结尾（后面跟着引号、括号也算）
    private static func ends(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: CharacterSet(charactersIn: "\"'”’）)」』 "))
        guard let last = trimmed.last else { return false }
        return "。！？.!?…".contains(last)
    }

    /// 两截接起来：挨着的两边有一边是中日韩的字就不加空格，别的加一个空格
    private static func joined(_ left: String, _ right: String) -> String {
        guard let a = left.last, let b = right.first else { return left + right }
        return cjk(a) || cjk(b) ? left + right : left + " " + right
    }

    private static func cjk(_ character: Character) -> Bool {
        character.unicodeScalars.contains { scalar in wide.contains { $0.contains(scalar.value) } }
    }

    /// 中日韩的字（汉字、假名、韩文）和全角标点
    private static let wide: [ClosedRange<UInt32>] = [0x3000...0x9FFF, 0xAC00...0xD7AF, 0xFF00...0xFFEF]
}
