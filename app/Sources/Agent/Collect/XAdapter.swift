import Foundation
import Shared

// X 的采集适配器（Source.x）：资料库经它碰 X 的原始数据。收件、内容.md、评论在 XConversation，
// 详情在 XDetail，一条推文的字段怎么读在 XTweet；这里只把它们接到 SourceAdapter 上。
struct XAdapter: SourceAdapter {
    func capture(_ request: CollectRequest) throws(Rejection) -> Capture {
        try XConversation.capture(request)
    }

    func contents(_ raw: JSONValue, saved: Date, timeZone: TimeZone, annotations: Annotations) throws -> Contents {
        try XConversation.contents(raw, saved: saved, timeZone: timeZone, annotations: annotations)
    }

    func comments(in raw: JSONValue) -> [Source.Comment]? {
        XConversation.comments(raw)
    }

    func removing(_ ids: Set<String>, from raw: JSONValue) -> JSONValue {
        ids.isEmpty ? raw : XConversation.removing(ids, from: raw)
    }

    /// 推文里带着发推时他的资料
    func bio(of author: String, in raw: JSONValue) -> String? {
        (raw["tweets"].array ?? []).compactMap(XTweet.init).first { $0.authorId == author }?.bio
    }

    func authorURL(id: String, handle: String) -> String { "https://x.com/\(handle)" }

    func saves(in raw: JSONValue) -> Int? { XThread(raw: raw)?.root.bookmarks.map(Int.init) }

    /// 翻译（第 1 段第 23 张工单）：哪些推文、怎么拆段、怎么拼回去都照 XTranslation
    func translationUnits(in raw: JSONValue, part: String) throws -> [TranslationUnit] {
        guard let conversation = XThread(raw: raw) else { throw Rejection(status: 409, message: "此收藏的原始数据读不懂，无法翻译") }
        guard let tweets = XTranslation.tweets(in: conversation, part: part) else { throw Rejection(status: 404, message: "此评论不存在，可能已被删除") }
        return tweets.filter(XTranslation.translatable).map { tweet in
            TranslationUnit(id: tweet.id, pieces: XTranslation.pieces(of: tweet), assemble: { XTranslation.assemble(tweet, from: $0) })
        }
    }

    func detail(_ raw: JSONValue, saved: Date, lookup: DetailLookup, avatars: ([String]) throws -> [String: String]) throws -> DetailParts? {
        guard let conversation = XThread(raw: raw) else { return nil }
        // 只要它编的图片号，时区不影响
        let files = XMarkdown.render(conversation, saved: saved, timeZone: .current).files
        func everyone(_ comments: [XThread.Comment]) -> [XTweet] { comments.flatMap { [$0.tweet] + everyone($0.replies) } }
        let tweets = [conversation.root] + conversation.thread + everyone(conversation.comments)
        let authors = Set(tweets.flatMap { [$0] + ($0.quote.map { [$0] } ?? []) }.map(\.authorId).filter { !$0.isEmpty })
        var lookup = lookup
        lookup.avatars = try avatars(authors.sorted())
        return XDetail.detail(conversation, files: files, lookup: lookup)
    }

    /// 对话里的视频（视频转文字第 07 张）：第一条、推文串、引用的、评论里的（同一个视频出现几回只算第一回）；评论里的下好了不自动转。
    /// 没下时临时拿最小的一档；交给整理的模型看视频在的那条推文（在引用的推文里就是被引用那条）
    func speechVideos(in raw: JSONValue) -> [SpeechVideo] {
        guard let conversation = XThread(raw: raw) else { return [] }
        let own = Set(XDetail.videos(in: conversation, includingComments: false).compactMap { $0.preferred?.url })
        var seen = Set<String>()
        return XDetail.posts(in: conversation).flatMap { tweet in
            XDetail.media(of: tweet).compactMap { media -> SpeechVideo? in
                guard media.kind == .video, let url = media.preferred?.url, seen.insert(url).inserted else { return nil }
                return SpeechVideo(url: url, own: own.contains(url), smallest: XDetail.qualities(media).first?.url, post: TranscriptTidier.Post(tweet))
            }
        }
    }
}

extension TranscriptTidier.Post {
    /// 整理视频文字时交给模型认人名的那条推文（第 06 张）：长文有正文时，推文自己那段字通常只是长文的链接，交长文的正文（和翻译一样）
    init(_ tweet: XTweet) {
        let body = tweet.article?.blocks.compactMap(XSearchText.text).joined(separator: "\n") ?? ""
        self.init(author: tweet.byline, text: body.isEmpty ? tweet.text : body, title: tweet.article?.title)
    }
}
