import Foundation

// 一条 X 收藏里拿去算语义向量的几块（搜索第 05 张；怎么切成段在 Passages）：
// 正文：第一条和作者接着发的推文串连成一块（作者一口气说的一件事）；长文的标题和正文一块；引用的推文一块；
//   翻过的（第一条、推文串、引用）每条译文一块（长文的译文连标题一块）；每个视频的文字一块（整理过的用整理稿，没整理的用带时间戳的原文连起来）。
// 评论：评论区里每一条（连回复，作者本人在评论区回的也算）的正文，按编号先后。
// 名字、@账号不放进来：那是一字不差才算数的，关键词搜索管（结果合在一起排时一字不差的人名、@账号排前面，SemanticSearch）。
enum XPassages {
    static func of(_ conversation: XThread, annotations: Annotations, videos: [String]) -> [Contents.Passage] {
        let chain = [conversation.root] + conversation.thread
        var body = [chain.map(\.text).joined(separator: "\n")]
        for tweet in chain {
            if let article = tweet.article { body.append(articleText(article)) }
            if let quote = tweet.quote { body.append(quote.article.map(articleText) ?? quote.text) }
        }
        for tweet in chain.flatMap({ [$0] + ($0.quote.map { [$0] } ?? []) }) {
            guard let translation = annotations.translations[tweet.id] else { continue }
            body.append(translation.text)
            if let article = translation.article { body.append(([article.title] + article.blocks.compactMap { $0 }).joined(separator: "\n")) }
        }
        body += annotations.transcripts.passages(videos: videos)
        func everyone(_ comments: [XThread.Comment]) -> [XTweet] { comments.flatMap { [$0.tweet] + everyone($0.replies) } }
        let comments = everyone(conversation.comments).sorted { XTweet.precedes($0.id, $1.id) }.map(\.text)
        return Passages.make(body: body, comments: comments)
    }

    private static func articleText(_ article: XArticle) -> String {
        ([article.title] + article.blocks.compactMap(XSearchText.text)).joined(separator: "\n")
    }
}
