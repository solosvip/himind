// 一条 X 收藏里要能搜到的字（关键词搜索，第 1 段第 18 张工单，ItemSearch）：作者名字、@账号，第一条和推文串的正文，
// 长文的标题和正文，引用的推文（连同它的作者）。评论是别人写的、条数多，不算（要不要算记在清单 25「要你定的」）；
// 图片路径、链接卡片这些 内容.md 里给 AI 看的不算。翻过的（第 23 张工单）第一条、推文串、引用的译文也算，原文、译文都搜得到。
enum XSearchText {
    static func of(_ conversation: XThread, translations: Translations = .none) -> String {
        var parts: [String] = []
        add(conversation.root, to: &parts, withAuthor: true)
        // 推文串是作者本人接着发的：名字、账号上面已经有了
        for tweet in conversation.thread { add(tweet, to: &parts, withAuthor: false) }
        parts += XTranslation.searchText(conversation, translations)
        return parts.filter { !$0.isEmpty }.joined(separator: "\n")
    }

    private static func add(_ tweet: XTweet, to parts: inout [String], withAuthor: Bool) {
        if withAuthor {
            parts.append(tweet.name)
            if !tweet.handle.isEmpty { parts.append("@" + tweet.handle) }
        }
        if let article = tweet.article {
            parts.append(article.title)
            parts += article.blocks.compactMap(text)
        }
        parts.append(tweet.text)
        if let quote = tweet.quote { add(quote, to: &parts, withAuthor: true) }
    }

    /// 长文的一块里给人读的字（图、嵌入的推文、分隔线没有）；语义搜索切段也用（XPassages）
    static func text(_ block: XArticle.Block) -> String? {
        switch block {
        case .paragraph(let text), .heading(_, let text), .bullet(let text), .numbered(let text), .quote(let text), .code(let text), .markdown(let text): text
        case .media, .tweet, .divider: nil
        }
    }
}
