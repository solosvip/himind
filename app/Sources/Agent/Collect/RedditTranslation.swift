import Foundation
import Shared

// Reddit 帖子的翻译怎么分（Reddit这条线第 02 张，照推特这条线第 09 张那一套）：
// - 哪些出「翻译」：标题、原帖、评论的字不是中文（ChineseText，有字、汉字不占多数）就出。不看页面写的语言标记（post-language）：
//   帖子标的是版块定的语言，评论没有自己的标记，照字看最准。
// - 点一次翻哪些：正文那一回（main）是帖子的标题和原帖；评论各自点，一次只翻那一条。
// - 帖子拆成几段交给模型：标题一段（编号 帖子编号#title），原帖每一段一段（帖子编号#3，从 0 数，和详情里 article.blocks 一样分）；
//   ``` 围着的代码块不翻。评论整条一段（编号就是评论编号）。段里是 Markdown，记号照原样留着（翻译的提示词里说了）。
// - 内容.md 末尾「## 译文」一节：帖子在前，翻过的评论照评论区的顺序跟在后面。
enum RedditTranslation {
    static func units(_ post: RedditPost, part: String) throws -> [TranslationUnit] {
        if part == TranslateAPI.Request.main {
            let pieces = try pieces(of: post)
            guard translatable(pieces.map(\.text)) else { return [] }
            return [TranslationUnit(id: post.id, pieces: pieces, assemble: { texts in
                guard pieces.allSatisfy({ texts[$0.id] != nil }), let blocks = try? blocks(of: post) else { return nil }
                return ItemDetail.Translation(text: "", article: .init(title: texts[post.id + "#title"] ?? post.title,
                                                                        blocks: blocks.indices.map { texts["\(post.id)#\($0)"] }))
            })]
        }
        guard let comment = everyone(post.comments).first(where: { $0.id == part }) else {
            throw Rejection(status: 404, message: "此评论不存在，可能已被删除")
        }
        let text = try RedditContents.markdown(comment.body).lines.joined(separator: "\n")
        guard translatable([text]) else { return [] }
        return [TranslationUnit(id: comment.id, pieces: [.init(id: comment.id, text: text)], assemble: { texts in
            texts[comment.id].map { ItemDetail.Translation(text: $0) }
        })]
    }

    /// 帖子出不出「翻译」（详情里照它画那一行）
    static func translatable(_ post: RedditPost) -> Bool {
        (try? pieces(of: post)).map { translatable($0.map(\.text)) } ?? false
    }

    /// 评论出不出「翻译」
    static func translatable(_ comment: RedditPost.Comment) -> Bool {
        (try? RedditContents.markdown(comment.body)).map { translatable([$0.plain]) } ?? false
    }

    /// 内容.md 末尾的「译文」一节：帖子（标题加粗、翻过的段）、翻过的评论；一条都没翻过是空的
    static func markdown(_ post: RedditPost, _ translations: Translations, timeZone: TimeZone) -> [String] {
        guard !translations.isEmpty else { return [] }
        var lines: [String] = []
        if let translation = translations[post.id], let article = translation.article {
            lines += ["", "### 帖子", "", "**\(article.title)**"]
            for block in article.blocks.compactMap({ $0 }) { lines += [""] + block.components(separatedBy: "\n") }
        }
        for comment in everyone(post.comments) {
            guard let translation = translations[comment.id] else { continue }
            let time = RedditContents.when(comment, timeZone: timeZone)
            lines += ["", "### 评论：\(RedditContents.name(comment.author))" + (time.isEmpty ? "" : " · " + time), ""]
            lines += translation.text.components(separatedBy: "\n")
        }
        return lines.isEmpty ? [] : ["", "## 译文"] + lines
    }

    /// 要搜的字里加的：帖子的译文（评论本来就不进关键词搜索，它的译文也不进）
    static func searchText(_ post: RedditPost, _ translations: Translations) -> [String] {
        guard let article = translations[post.id]?.article else { return [] }
        return [article.title] + article.blocks.compactMap { $0 }
    }

    /// 列表那一行的字换成标题的译文；没翻过是 nil
    static func lead(_ post: RedditPost, _ translations: Translations) -> String? {
        translations[post.id]?.article?.title
    }

    /// 列表那一行的简介换成原帖的译文（待定第 184 张）：翻过的几段去掉 Markdown 记号连起来，没翻的（代码块、没字的）不要；没翻过是 nil
    static func summary(_ post: RedditPost, _ translations: Translations) -> String? {
        guard let blocks = translations[post.id]?.article?.blocks else { return nil }
        return blocks.compactMap { $0.map(MarkdownPlain.text) }.filter { !$0.isEmpty }.joined(separator: "\n")
    }

    /// 帖子要交给模型的几段：标题、原帖里除了代码块的每一段
    private static func pieces(of post: RedditPost) throws -> [Translator.Piece] {
        var out: [Translator.Piece] = [.init(id: post.id + "#title", text: post.title)]
        for (index, block) in try blocks(of: post).enumerated() where !block.hasPrefix("```") && MarkdownBlocks.hasWords(block) {
            out.append(.init(id: "\(post.id)#\(index)", text: block))
        }
        return out
    }

    private static func blocks(of post: RedditPost) throws -> [String] {
        MarkdownBlocks.split(try RedditContents.markdown(post.body).lines)
    }

    /// 有字、不是中文
    private static func translatable(_ texts: [String]) -> Bool {
        let text = texts.joined(separator: "\n")
        return MarkdownBlocks.hasWords(text) && !ChineseText.isChinese(text)
    }

    /// 评论区里的每一条（连回复），照评论区的顺序
    private static func everyone(_ comments: [RedditPost.Comment]) -> [RedditPost.Comment] {
        comments.flatMap { [$0] + everyone($0.replies) }
    }
}
