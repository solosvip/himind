import Foundation
import Synchronization

// 太长的一段切成几截去翻（待定第 277 张）：X 上一整条就是一段，能有一万多个字母，一口气交过去，模型想着想着就等满了没回话。
// 切在空行；没有空行的切在换行、句子结尾、空格，都没有才硬切。中间隔着的空行、空格记下，几截的中文照原样接回去。
// 翻的时候各截当成各自一段；几截都翻好了，才算这一段翻好（tell）。
struct LongPieces: Sendable {
    /// 交去翻的：长的换成几截，别的照旧
    let pieces: [Translator.Piece]

    private struct Cut: Sendable {
        let whole: Translator.Piece
        /// 每一截的编号，和它后面隔着的空白
        var parts: [(id: String, after: String)] = []

        func joined(_ texts: [String: String]) -> String? {
            var out = ""
            for part in parts {
                guard let text = texts[part.id] else { return nil }
                out += text + part.after
            }
            return out
        }
    }

    private let cuts: [Cut]

    init(_ whole: [Translator.Piece], most: Int = Translator.batchChars) {
        var pieces: [Translator.Piece] = [], cuts: [Cut] = []
        for piece in whole {
            guard piece.text.count > most else {
                pieces.append(piece)
                continue
            }
            var cut = Cut(whole: piece)
            for part in Self.split(piece.text, most: most) {
                let id = "\(piece.id)/\(cut.parts.count + 1)"
                cut.parts.append((id, part.after))
                pieces.append(.init(id: id, text: part.text, note: piece.note))
            }
            cuts.append(cut)
        }
        (self.pieces, self.cuts) = (pieces, cuts)
    }

    /// 收回来的：几截接回一段，编号换回原来的
    func joined(_ texts: [String: String]) -> [String: String] {
        var out = texts
        for cut in cuts {
            for part in cut.parts { out[part.id] = nil }
            out[cut.whole.id] = cut.joined(texts)
        }
        return out
    }

    /// 翻好一截听着，一段的几截齐了才说这一段翻好了；没切的当场说
    func telling(_ done: @escaping Translator.Done) -> Translator.Done {
        guard !cuts.isEmpty else { return done }
        let owners = Dictionary(uniqueKeysWithValues: cuts.flatMap { cut in cut.parts.map { ($0.id, cut) } })
        let heard = Heard()
        return { piece, text in
            guard let cut = owners[piece.id] else { return done(piece, text) }
            let all = heard.texts.withLock { texts in
                texts[piece.id] = text
                return texts
            }
            if let text = cut.joined(all) { done(cut.whole, text) }
        }
    }

    private final class Heard: Sendable {
        let texts = Mutex<[String: String]>([:])
    }

    // MARK: - 切

    /// 切成几截，长短差不多，都不超过 most 个字
    static func split(_ text: String, most: Int) -> [(text: String, after: String)] {
        var out: [(text: String, after: String)] = []
        var rest = text[...]
        while !rest.isEmpty {
            let left = rest.count, parts = (left + most - 1) / most
            // 比平分多一成：切点只会往前找，不多留一点，最后总剩一小截
            let cut = parts == 1 ? rest.endIndex : breakpoint(in: rest.prefix(min(most, left * 11 / (parts * 10))))
            let blank = rest[..<cut].lastIndex { !$0.isWhitespace }.map { rest.index(after: $0) } ?? cut
            let next = rest[cut...].firstIndex { !$0.isWhitespace } ?? rest.endIndex
            out.append((String(rest[..<blank]), String(rest[blank..<next])))
            rest = rest[next...]
        }
        return out
    }

    /// 从后往前找一处能断开的，最多退到一半
    private static func breakpoint(in window: Substring) -> Substring.Index {
        let later = window[window.index(window.startIndex, offsetBy: window.count / 2)...]
        let lines = later.indices.filter { later[$0].isNewline }
        // 换行后面还没有字就又换行的，是空行
        let blank = lines.last { later[later.index(after: $0)...].prefix(while: \.isWhitespace).contains(where: \.isNewline) }
        if let line = blank ?? lines.last { return window.index(after: line) }
        if let stop = later.indices.last(where: { ends(later, at: $0) }) { return window.index(after: stop) }
        if let space = later.lastIndex(where: \.isWhitespace) { return window.index(after: space) }
        return window.endIndex
    }

    /// 一句的结尾：全角的标点，或者后面空着的半角标点（「3.5」「v2.1」不算）
    private static func ends(_ text: Substring, at index: Substring.Index) -> Bool {
        if "。！？；".contains(text[index]) { return true }
        let next = text.index(after: index)
        return ".!?;".contains(text[index]) && next < text.endIndex && text[next].isWhitespace
    }
}
