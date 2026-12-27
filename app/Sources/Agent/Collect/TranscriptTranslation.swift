import Foundation
import Shared

// 视频的文字稿怎么交给模型翻（待定第 29 张，详情里文字稿卡片右上角的「翻译」；用 Translator，和推文同一个「外文翻译」模型）：
// - 时间线每段一项，编号 s0、s1……（第几段，从 0 数）；没字的段不交，译文里空着。
// - 整理稿每段一项（照空行分段，和卡片里一样），编号 t0、t1……
// - 整理稿排在前面：卡片先给看的是它，一段段翻的时候当场看得到。
// - 翻过的不再交：时间线翻过就不交；整理稿翻过、或者没有整理稿就不交。重新整理以后整理稿的译文作废（Transcripts.settingTidied），
//   再点「翻译」只补翻整理稿。
// - 收回来照编号拼回 ItemDetail.Transcript.Translation（assemble）；该有的一段没有（中间重转、重新整理过，对不上了）算没翻成，不存半份。
enum TranscriptTranslation {
    static func pieces(_ segments: [ItemDetail.TranscriptSegment], tidied: String?, done: ItemDetail.Transcript.Translation?) -> [Translator.Piece] {
        var pieces: [Translator.Piece] = []
        if let tidied, done?.tidied == nil {
            for (index, paragraph) in paragraphs(tidied).enumerated() { pieces.append(.init(id: "t\(index)", text: paragraph)) }
        }
        if done == nil {
            for (index, segment) in segments.enumerated() where !blank(segment.text) { pieces.append(.init(id: "s\(index)", text: segment.text)) }
        }
        return pieces
    }

    static func assemble(_ segments: [ItemDetail.TranscriptSegment], tidied: String?, done: ItemDetail.Transcript.Translation?,
                         from texts: [String: String]) -> ItemDetail.Transcript.Translation? {
        var lines = done?.segments ?? []
        if done == nil {
            for (index, segment) in segments.enumerated() {
                if blank(segment.text) {
                    lines.append("")
                } else {
                    guard let text = texts["s\(index)"] else { return nil }
                    lines.append(text)
                }
            }
        }
        var translatedTidied = done?.tidied
        if let tidied, translatedTidied == nil {
            var parts: [String] = []
            for index in paragraphs(tidied).indices {
                guard let text = texts["t\(index)"] else { return nil }
                parts.append(text)
            }
            translatedTidied = parts.joined(separator: "\n\n")
        }
        return ItemDetail.Transcript.Translation(segments: lines, tidied: translatedTidied)
    }

    /// 是不是外文：有字、照第 24 张的规矩不算中文（汉字占多数、没有假名的算中文）。卡片里出不出「翻译」、开着「外文的转完翻成中文」时翻不翻都照它
    static func foreign(_ segments: [ItemDetail.TranscriptSegment]) -> Bool {
        hasSpeech(segments) && !ChineseText.isChinese(segments.map(\.text).joined(separator: "\n"))
    }

    /// 有没有能翻的字（全是没字的段就没有）
    static func hasSpeech(_ segments: [ItemDetail.TranscriptSegment]) -> Bool {
        segments.contains { !blank($0.text) }
    }

    /// 整理稿照空行分段（和详情卡片里一样）
    static func paragraphs(_ text: String) -> [String] {
        text.split(separator: /\n\s*\n/).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    private static func blank(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
