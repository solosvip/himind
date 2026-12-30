import Foundation
import Shared

// 还没翻完的译文（翻译一段段显示）：存在收藏文件夹里隐藏的 .译文草稿.json，原文那一段的指纹 → 中文。
// 翻好一段记一段；整回翻完存进正式的（.译文.json、.视频文字译文.json）就从这里拿掉，没有了连文件一起删。
// 断在半路、himind 关掉了，再点只翻剩下的。照原文的指纹记，不照第几段：重新抓取以后没变的段还对得上，改过的当没翻过。
// 草稿只给详情看，不写进 内容.md、不进搜索。
struct TranslationDrafts: Sendable, Equatable {
    static let file = ".译文草稿.json"
    static let none = TranslationDrafts()

    /// 原文的指纹 → 中文
    var texts: [String: String] = [:]
    /// 这时候正在翻的（正文、哪条评论、哪个视频的地址）；没在翻是空的，不存
    var running: Set<String> = []

    var isEmpty: Bool { texts.isEmpty && running.isEmpty }
    /// 几条一起在翻的评论的编号；没有是 nil
    var runningComments: [String]? {
        let ids = running.compactMap(TranslateAPI.Request.commentIds).flatMap { $0 }
        return ids.isEmpty ? nil : ids.sorted()
    }

    subscript(original: String) -> String? { texts.isEmpty ? nil : texts[Self.key(original)] }

    static func key(_ original: String) -> String { PagePack.hash(Data(original.utf8)) }

    /// 没有这个文件、读不懂都当没有
    static func read(in folder: URL) -> TranslationDrafts {
        guard let data = try? Data(contentsOf: folder.appending(path: file)),
              let texts = try? JSONDecoder().decode([String: String].self, from: data) else { return .none }
        return TranslationDrafts(texts: texts)
    }

    /// 整份写回；空了不留文件
    func write(to folder: URL) throws {
        let at = folder.appending(path: Self.file)
        guard !texts.isEmpty else {
            if FileManager.default.fileExists(atPath: at.path) { try FileManager.default.removeItem(at: at) }
            return
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(texts).write(to: at, options: .atomic)
    }

    /// 几段里翻好的（编号 → 中文），known 是这一回模型刚回的
    func filling(_ pieces: [Translator.Piece], known: [String: String] = [:]) -> [String: String] {
        pieces.reduce(into: known) { texts, piece in
            if texts[piece.id] == nil { texts[piece.id] = self[piece.text] }
        }
    }

    /// 翻到一半的一条给详情看的样子：没翻到的段先放原文。一段都没翻的是 nil；没翻全、或者翻全了还没存进正式的写着 partial
    func shown(_ unit: TranslationUnit) -> ItemDetail.Translation? {
        guard !texts.isEmpty else { return nil }
        let known = filling(unit.pieces)
        guard !known.isEmpty else { return nil }
        let rest = Dictionary(unit.pieces.map { ($0.id, $0.text) }) { first, _ in first }
        var shown = unit.assemble(known.merging(rest) { mine, _ in mine })
        shown?.partial = unfinished(known.count, of: unit.pieces.count)
        return shown
    }

    /// 写在译文上的 partial：没翻全，或者翻全了却停在没存进正式的
    func unfinished(_ known: Int, of all: Int) -> Bool? { known < all || running.isEmpty ? true : nil }

    /// 翻到几成：照字数算，段有长有短。没在翻、也一段没翻的是 nil；没在翻又翻全了的也是 nil
    func progress(_ pieces: [Translator.Piece], running part: String, saved: (Translator.Piece) -> Bool = { _ in false }) -> ItemDetail.TranslationProgress? {
        let done = pieces.filter { saved($0) || self[$0.text] != nil }
        let going = running.contains(part)
        guard !pieces.isEmpty, going || !done.isEmpty else { return nil }
        func size(_ some: [Translator.Piece]) -> Int { some.reduce(0) { $0 + $1.text.count } }
        return .init(done: size(done), total: size(pieces), pieces: pieces.count, running: going)
    }
}
