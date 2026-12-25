import Foundation
import Shared

/// 平台字幕的一行行并成一句句（YouTube这条线第 03 张，哔哩哔哩这条线第 08 张也用）：屏幕上一行常常只有半句，
/// 一段太碎，整理时模型看不出上下文，详情里一行一行跳也晃眼。照句末的标点、停顿、长度断开。
enum CaptionLines {
    typealias Segment = ItemDetail.TranscriptSegment

    /// 两行之间停了这么久（秒）就断开
    static let pause = 2.0

    /// 上一行以句末标点结尾、停顿太久、并得比 longest（字数，中文一个字算一个）还长就断开。
    /// 一句的结束时间不超过下一句的开始（自动字幕一行会一直挂到下下行出来）。
    /// spaced：中文的两行之间也空一格（哔哩哔哩的自动字幕一个标点都没有，直接连起来看不出哪是哪）
    static func merge(_ lines: [Segment], longest: Int = 80, spaced: Bool = false) -> [Segment] {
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
                    open.text = joined(open.text, line.text, spaced: spaced)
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

    /// 两截接起来：挨着的两边有一边是中日韩的字就不加空格（spaced 时照加，前一截已经有标点的不加），别的加一个空格
    private static func joined(_ left: String, _ right: String, spaced: Bool) -> String {
        guard let a = left.last, let b = right.first else { return left + right }
        guard cjk(a) || cjk(b) else { return left + " " + right }
        return spaced && !a.isPunctuation ? left + " " + right : left + right
    }

    private static func cjk(_ character: Character) -> Bool {
        character.unicodeScalars.contains { scalar in wide.contains { $0.contains(scalar.value) } }
    }

    /// 中日韩的字（汉字、假名、韩文）和全角标点
    private static let wide: [ClosedRange<UInt32>] = [0x3000...0x9FFF, 0xAC00...0xD7AF, 0xFF00...0xFFEF]
}
