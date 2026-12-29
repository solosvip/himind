import Foundation
import Shared

/// 作者自己写了中文的，不另翻：在他那份字里认出原文那几处可替换的、那几段时间（提示词第 08 张）。对不上的不标，字照用。
/// 重新整理时字没变、标的地方变了的，存着的那份中文也这样重新对一遍。
extension PromptAPI.Chinese {
    /// 可替换处照括号的先后对，两边括号一样多才算；时间段照字里写的认，段数一样才算
    init(written text: String, slots: [PromptAPI.Span], segments: [PromptAPI.Segment]) {
        self.init(text: text)
        let places = Self.brackets(in: text)
        if places.count == slots.count { self.slots = places.enumerated().map { .init(at: $1.location, length: $1.length, of: $0) } }
        let beats = PromptBeats.read(text), scalars = Array(text.unicodeScalars)
        guard !segments.isEmpty, beats.count == segments.count else { return }
        // 字里的第几个字 → UTF-16 里的第几个
        let at = scalars.reduce(into: [0]) { $0.append($0[$0.count - 1] + UTF16.width($1)) }
        self.segments = zip(segments, zip(beats, PromptBeats.ends(beats.map(\.at), in: scalars))).map { one, found in
            .init(start: one.start, end: one.end, at: at[found.0.at], length: at[found.1] - at[found.0.at])
        }
    }

    private static func brackets(in text: String) -> [NSRange] {
        guard let expression = try? NSRegularExpression(pattern: "\\[[^\\[\\]]+\\]|\\{\\{?[^{}]+\\}\\}?|<+[^<>]+>+|【[^【】]+】") else { return [] }
        return expression.matches(in: text, range: NSRange(text.startIndex..., in: text)).map(\.range)
    }
}

extension PromptFinding {
    /// 作者自己给的中文；原文就是中文的、他给的是别的外文的没有
    var chinese: PromptAPI.Chinese? {
        guard let translation, ChineseText.isChinese(translation), !ChineseText.isChinese(text) else { return nil }
        return .init(written: translation, slots: slots, segments: segments)
    }
}
