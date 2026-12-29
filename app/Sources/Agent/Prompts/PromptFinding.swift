import Foundation
import Shared

/// 圈出来的一条，还没存（提示词第 01 张）。字已经照原文抄好；图和视频还是〔图 1〕的号，存的时候再去找文件
struct PromptFinding: Codable, Sendable, Equatable {
    /// 圈的一截
    struct Part: Codable, Sendable, Equatable {
        let start: PromptText.Spot
        let end: PromptText.Spot

        func overlaps(_ other: Part) -> Bool { start.before(other.end) && other.start.before(end) }
    }

    var kind: PromptAPI.Kind
    var category: String
    var title: String
    var line: String?
    var parts: [Part]
    var text: String
    var translation: String?
    var model: String?
    /// 要自己配几张参考图；-1 要、没说几张
    var references = 0
    var slots: [PromptAPI.Span] = []
    var segments: [PromptAPI.Segment] = []
    /// 照它做出来的图、视频，和喂给 AI 的参考图：都是号
    var images: [Int] = [], videos: [Int] = [], inputs: [Int] = []
    /// 喂给它的参考图是前面哪几条做出来的：记那几条的第一个字在哪，几回问的合起来也认得
    var uses: [PromptText.Spot]?
    var origin = PromptText.Origin.written
    /// 圈在引用、转发的那条里的：那条是谁写的
    var quoted: String?

    func overlaps(_ other: PromptFinding) -> Bool { parts.contains { part in other.parts.contains(where: part.overlaps) } }

    /// 同一段字：空白、标点的全角半角不算差别，差一个字就是两条
    func same(as other: PromptFinding) -> Bool { Self.key(text) == Self.key(other.text) }

    /// 多圈、少圈了几个字的同一段：短的整个在长的里头，占到六成以上
    static func near(_ text: String, _ other: String) -> Bool {
        let (short, long) = text.count < other.count ? (key(text), key(other)) : (key(other), key(text))
        return short.count * 10 >= long.count * 6 && long.contains(short)
    }

    static func key(_ text: String) -> [UInt32] { QuoteFinder.Squeezed(Array(text.unicodeScalars)).letters }
}

extension PromptText.Spot {
    func before(_ other: PromptText.Spot) -> Bool { (row, at) < (other.row, other.at) }
}
