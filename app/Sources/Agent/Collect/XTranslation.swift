import Foundation
import Shared

// X 推文的翻译怎么分（第 1 段第 23 张工单，推特这条线第 09 张票定的做法）：
// - 哪些出「翻译」：照 X 原始数据里的语言标记（legacy.lang），外文、有字的才出。中文（zh、zh-cn、zh-tw……）、
//   没定下来的（und）、没有字或只有链接、表情、@、话题、股票代号、太短的（zxx、qme、qam、qht、qct、qst、art）不出。
//   挂着有正文的长文时不看推文的标记（X 给这种推文标 zxx，它本身只是长文的链接，待定第 24 张）：照长文的标题和正文看，
//   不是中文（ChineseText）就出。
// - 点一次翻哪些（tweets）：main 是第一条、推文串、它们引用的、作者本人的评论（作者补充，连同它引用的）；
//   别人的评论各自点，一次只翻那一条（连同它引用的）。
// - 一条推文拆成几段交给模型（pieces）：正文一段；长文是标题一段、每一段字一段（代码、贴进来的 Markdown、图、嵌入的推文、分隔线不翻）。
//   段的编号：推文编号、推文编号#title、推文编号#3（长文第 3 段，从 0 数）。收回来照编号拼回 ItemDetail.Translation（assemble）。
// - 内容.md 末尾「## 译文」一节（markdown）：按原文的顺序放翻过的，单独翻的评论也放进去。
enum XTranslation {
    /// X 标的这些不是一门语言（没有字、只有链接表情话题……），不出「翻译」
    private static let notLanguage: Set<String> = ["und", "zxx", "qme", "qam", "qht", "qct", "qst", "art"]

    static func translatable(_ tweet: XTweet) -> Bool {
        let pieces = pieces(of: tweet)
        if let article = tweet.article, !article.blocks.isEmpty {
            return !pieces.isEmpty && !ChineseText.isChinese(pieces.map(\.text).joined(separator: "\n"))
        }
        guard let lang = tweet.lang?.lowercased(), !lang.isEmpty, !notLanguage.contains(lang),
              lang != "zh", !lang.hasPrefix("zh-") else { return false }
        return !pieces.isEmpty
    }

    /// 这一回要翻的推文：按原文顺序，同一条不出两回；能不能翻都在里面（调用的人再挑）。part 是一条不在评论区里的评论时是 nil
    static func tweets(in conversation: XThread, part: String) -> [XTweet]? {
        var out: [XTweet] = []
        var seen: Set<String> = []
        func add(_ tweet: XTweet) {
            if seen.insert(tweet.id).inserted { out.append(tweet) }
            if let quote = tweet.quote, seen.insert(quote.id).inserted { out.append(quote) }
        }
        let comments = everyone(conversation.comments)
        if part == TranslateAPI.Request.main {
            let author = conversation.root.authorId
            add(conversation.root)
            conversation.thread.forEach(add)
            if !author.isEmpty { comments.filter { $0.authorId == author }.forEach(add) }
            return out
        }
        guard let comment = comments.first(where: { $0.id == part }) else { return nil }
        add(comment)
        return out
    }

    /// 评论区里的每一条（连回复），照评论区的顺序
    private static func everyone(_ comments: [XThread.Comment]) -> [XTweet] {
        comments.flatMap { [$0.tweet] + everyone($0.replies) }
    }

    /// 一条推文要交给模型的几段
    static func pieces(of tweet: XTweet) -> [Translator.Piece] {
        var out: [Translator.Piece] = []
        let article = tweet.article
        // 长文有正文时，推文自己那段字通常只是长文的链接，不显示也不翻（和详情、内容.md 一样）
        if !(article.map { !$0.blocks.isEmpty } ?? false), hasWords(tweet.text) { out.append(.init(id: tweet.id, text: tweet.text)) }
        if let article {
            if hasWords(article.title) { out.append(.init(id: tweet.id + "#title", text: article.title)) }
            for (index, block) in article.blocks.enumerated() {
                if let text = words(block), hasWords(text) { out.append(.init(id: "\(tweet.id)#\(index)", text: text)) }
            }
        }
        return out
    }

    /// 长文里要翻的那段字；代码、贴进来的 Markdown（多半是代码）、图、嵌入、分隔线不翻
    private static func words(_ block: XArticle.Block) -> String? {
        switch block {
        case .paragraph(let text), .heading(_, let text), .bullet(let text), .numbered(let text), .quote(let text): text
        case .code, .markdown, .media, .tweet, .divider: nil
        }
    }

    /// 去掉链接、空白以后还有字
    private static func hasWords(_ text: String) -> Bool {
        text.split(whereSeparator: \.isWhitespace).contains { !$0.hasPrefix("http://") && !$0.hasPrefix("https://") }
    }

    static func unit(_ tweet: XTweet) -> TranslationUnit {
        TranslationUnit(id: tweet.id, pieces: pieces(of: tweet), assemble: { assemble(tweet, from: $0) })
    }

    /// 收回来的几段拼成一条推文的译文；这条要的段有一段没收回来就是 nil（不存半条）
    static func assemble(_ tweet: XTweet, from texts: [String: String]) -> ItemDetail.Translation? {
        let wanted = pieces(of: tweet)
        guard !wanted.isEmpty, wanted.allSatisfy({ texts[$0.id] != nil }) else { return nil }
        let text = texts[tweet.id] ?? tweet.text
        guard let article = tweet.article else { return ItemDetail.Translation(text: text) }
        let blocks = article.blocks.indices.map { texts["\(tweet.id)#\($0)"] }
        return ItemDetail.Translation(text: text, article: .init(title: texts[tweet.id + "#title"] ?? article.title, blocks: blocks))
    }

    /// 内容.md 末尾的「译文」一节：按原文顺序（第一条、它引用的、推文串、评论），只放翻过的；一条都没翻过是空的
    static func markdown(_ conversation: XThread, _ translations: Translations, timeZone: TimeZone) -> [String] {
        guard !translations.isEmpty else { return [] }
        let count = conversation.thread.count + 1
        var heads: [(XTweet, String)] = [(conversation.root, "第 1 条")]
        for (index, tweet) in conversation.thread.enumerated() { heads.append((tweet, "推文串 \(index + 2)/\(count)")) }
        var ordered: [(XTweet, String)] = []
        for (tweet, head) in heads {
            ordered.append((tweet, head))
            if let quote = tweet.quote { ordered.append((quote, "\(head)引用的")) }
        }
        for tweet in everyone(conversation.comments) {
            ordered.append((tweet, "评论"))
            if let quote = tweet.quote { ordered.append((quote, "评论引用的")) }
        }
        var lines = ["", "## 译文"]
        var seen: Set<String> = []
        for (tweet, head) in ordered {
            guard seen.insert(tweet.id).inserted, let translation = translations[tweet.id] else { continue }
            let who = tweet.byline
            let time = tweet.published.map { " · " + LocalTime.minute($0, timeZone) } ?? ""
            lines += ["", "### \(head)：\(who)\(time)", ""]
            lines += text(of: translation, tweet: tweet)
        }
        return lines
    }

    /// 一条译文写成几行：正文；长文是标题和翻过的段（没翻的段，比如代码，略过）
    private static func text(of translation: ItemDetail.Translation, tweet: XTweet) -> [String] {
        var parts: [String] = []
        if let article = translation.article {
            parts.append("**\(article.title)**")
            parts += article.blocks.compactMap { $0 }
        } else {
            parts.append(translation.text)
        }
        return parts.flatMap { [$0, ""] }.dropLast().flatMap { $0.components(separatedBy: "\n") }
    }

    /// 要搜的字里加的：第一条、推文串和它们引用的译文（评论本来就不进搜索，它的译文也不进）
    static func searchText(_ conversation: XThread, _ translations: Translations) -> [String] {
        let tweets = ([conversation.root] + conversation.thread).flatMap { [$0] + ($0.quote.map { [$0] } ?? []) }
        return tweets.compactMap { translations[$0.id] }.flatMap { translation in
            [translation.text] + (translation.article.map { [$0.title] + $0.blocks.compactMap { $0 } } ?? [])
        }
    }

    /// 列表那一行的字换成第一条的译文（长文是标题的译文）；第一条没翻过是 nil
    static func lead(_ conversation: XThread, _ translations: Translations) -> String? {
        guard let translation = translations[conversation.root.id] else { return nil }
        return translation.article?.title ?? translation.text
    }
}
