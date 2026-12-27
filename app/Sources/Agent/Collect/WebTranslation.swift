import Foundation
import Shared

// 网页正文的翻译怎么分（网页这条线第 06 张）：
// - 哪些出「翻译」：整篇（标题和正文）不是中文才出；一段一段里有字、不是中文的才交给模型，``` 围着的代码块、只有图的段不翻。
// - 点一次翻完标题和正文。一段一个单元，编号照这一段的字算出来：重新抓取以后没变的段译文还对得上，改过的段当没翻过，
//   不会出现旧译文对着新原文。
// - 详情里要翻的段全翻过了才换上中文（少一段都回到「翻译」，再点只翻少的那几段）。
// - 内容.md 末尾「## 译文」一节：标题加粗，翻过的段按原文的先后。
// GitHub 项目也用它（GitHub这条线第 04 张）：标题是原简介，正文是说明书。
enum WebTranslation {
    /// 标题和正文按空行分好的段（Markdown，图写 图片/<n>.webp）
    struct Article {
        let title: String
        let blocks: [String]
    }

    static func units(_ article: Article, part: String) throws -> [TranslationUnit] {
        guard part == TranslateAPI.Request.main else { throw Rejection(status: 404, message: "此网页没有这一段") }
        return pieces(article).map { piece in
            TranslationUnit(id: piece.id, pieces: [piece], assemble: { texts in texts[piece.id].map { ItemDetail.Translation(text: $0) } },
                            fragment: true)
        }
    }

    /// 详情出不出「翻译」
    static func translatable(_ article: Article) -> Bool { !pieces(article).isEmpty }

    /// 要翻的段全翻过了的才有
    static func translation(_ article: Article, _ translations: Translations) -> ItemDetail.ArticleTranslation? {
        let need = pieces(article)
        guard !need.isEmpty, need.allSatisfy({ translations[$0.id] != nil }) else { return nil }
        return ItemDetail.ArticleTranslation(title: title(article, translations) ?? article.title, blocks: article.blocks.map { translations[key($0)]?.text })
    }

    /// 详情里画的原文：图换成窗口能读的地址（没下好的写原地址）
    static func shown(_ article: Article, _ lookup: DetailLookup) -> ItemDetail.Article {
        .init(title: article.title, cover: nil, blocks: article.blocks.map { .init(kind: .markdown, text: linked($0, lookup)) })
    }

    /// 详情里画的译文，图同样换好；没翻全是 nil，正在翻、翻到一半停下的照草稿写着 partial（没翻到的段是 nil）
    static func shownTranslation(_ article: Article, _ lookup: DetailLookup) -> ItemDetail.Translation? {
        var partial: Bool?
        var found = translation(article, lookup.translations)
        if found == nil, !lookup.drafts.texts.isEmpty {
            func said(_ text: String) -> String? { lookup.translations[key(text)]?.text ?? lookup.drafts[text] }
            let need = pieces(article)
            let known = need.filter { said($0.text) != nil }.count
            if known > 0 {
                found = .init(title: said(article.title) ?? article.title, blocks: article.blocks.map(said))
                partial = lookup.drafts.unfinished(known, of: need.count)
            }
        }
        return found.map { found in
            var shown = found
            shown.blocks = found.blocks.map { $0.map { linked($0, lookup) } }
            return ItemDetail.Translation(text: "", article: shown, partial: partial)
        }
    }

    private static func linked(_ text: String, _ lookup: DetailLookup) -> String {
        Library.linking(text, remote: lookup.files.compactMapValues { $0.src ?? $0.url })
    }

    /// 标题的译文；没翻过是 nil
    static func title(_ article: Article, _ translations: Translations) -> String? { translations[key(article.title)]?.text }

    /// 翻过的正文段（按原文的先后）
    static func blocks(_ article: Article, _ translations: Translations) -> [String] {
        article.blocks.compactMap { translations[key($0)]?.text }
    }

    /// 内容.md 末尾的「译文」一节；一段都没翻过是空的
    static func markdown(_ article: Article, _ translations: Translations) -> [String] {
        let title = title(article, translations), translated = blocks(article, translations)
        guard title != nil || !translated.isEmpty else { return [] }
        var lines = ["", "## 译文"]
        if let title { lines += ["", "**\(title)**"] }
        for block in translated { lines += [""] + block.components(separatedBy: "\n") }
        return lines
    }

    private static func pieces(_ article: Article) -> [Translator.Piece] {
        guard !ChineseText.isChinese(MarkdownPlain.text(([article.title] + article.blocks).joined(separator: "\n\n"))) else { return [] }
        var seen: Set<String> = []
        return ([article.title] + article.blocks.filter { !$0.hasPrefix("```") }).compactMap { text in
            let plain = MarkdownPlain.text(text)
            guard MarkdownBlocks.hasWords(plain), !ChineseText.isChinese(plain), seen.insert(key(text)).inserted else { return nil }
            return Translator.Piece(id: key(text), text: text)
        }
    }

    private static func key(_ text: String) -> String { "p:" + PagePack.hash(Data(text.utf8)) }
}
