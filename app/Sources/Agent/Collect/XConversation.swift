import Foundation

// X 的收件和 内容.md（资料库经 XAdapter 找到这里）。X 的一条收藏是一整个对话：插件交来这个对话在页面上已加载的原始 GraphQL Tweet
// （第一条、作者接着发的推文串、评论），记在第一条推文（root）名下（规格「资料库」，浏览器插件/平台/推特/推文数据.js）。
// 一条推文的字段怎么读在 XTweet；对话怎么分、内容.md 怎么写在 XThread、XMarkdown。
enum XConversation {
    /// request.raw 是 { conversation_id, tweets }（浏览器插件/平台/推特/推文数据.js）
    static func capture(_ request: CollectRequest) throws(Rejection) -> Capture {
        guard request.kind == .tweet else { throw .badRequest("X 的收件请求只能是推文") }
        let rootId = request.rootId
        guard !rootId.isEmpty, rootId.allSatisfy(\.isASCIIDigit) else {
            throw .badRequest("收件请求里没有第一条推文的编号")
        }
        let tweets = (request.raw["tweets"].array ?? []).compactMap(XTweet.init)
        guard !tweets.isEmpty else { throw .badRequest("收件请求里没有推文的原始数据") }
        guard let root = tweets.first(where: { $0.id == rootId }) else {
            throw .badRequest("收件请求里缺第一条推文（\(rootId)）的原始数据")
        }
        // 文件夹名的日期用它，定了就不改；读不出来就拒收，不拿保存时间顶上
        guard let published = root.published else {
            throw .badRequest("无法识别第一条推文的发布时间，X 的数据格式可能已变更，请更新插件和 himind 后重试")
        }
        let file = RawFile(
            rootId: rootId,
            conversationId: request.raw["conversation_id"].string ?? rootId,
            pageUrl: request.pageURL,
            capturedAt: request.capturedAt
        )
        let raw = tweets.map(\.original)
        return Capture(
            source: .x,
            sourceId: rootId,
            action: request.action,
            url: root.url,
            authorId: root.authorId,
            authorHandle: root.handle,
            published: published,
            lead: root.article?.title ?? root.text,
            leadFallback: fallback(root),
            memberIds: tweets.compactMap(\.id),
            rawData: { existing in file.merged(existing: existing, incoming: raw) },
            contents: { rawData, saved, timeZone, annotations in try contents(rawData, saved: saved, timeZone: timeZone, annotations: annotations) }
        )
    }

    struct MissingRoot: Error, CustomStringConvertible {
        let description = "原始数据里没有第一条推文，内容.md 没法写"
    }

    /// 照 .原始数据.json 写 内容.md，列出要下载的图片和头像。第一条推文不在里面就报错，不写一份空的盖掉原来的
    /// （收件时查过，不该碰上）
    /// annotations：文件夹里另外记的译文（第 23 张工单）、视频文字（视频转文字第 01 张），写进 内容.md、要搜的字（译文还写进列表那一行）
    static func contents(_ rawData: JSONValue, saved: Date, timeZone: TimeZone, annotations: Annotations = .none) throws -> Contents {
        let tweets = (rawData["tweets"].array ?? []).compactMap(XTweet.init)
        guard let conversation = XThread(tweets: tweets, rootId: rawData["id"].string ?? "") else { throw MissingRoot() }
        var contents = XMarkdown.render(conversation, saved: saved, timeZone: timeZone, annotations: annotations)
        contents.avatars = avatars(of: tweets)
        let videos = contents.files.filter { $0.kind == .video }.map(\.url)
        contents.search = ([XSearchText.of(conversation, translations: annotations.translations)] + annotations.transcripts.searchText(videos: videos))
            .filter { !$0.isEmpty }.joined(separator: "\n")
        contents.translatedLead = XTranslation.lead(conversation, annotations.translations)
        contents.passages = XPassages.of(conversation, annotations: annotations, videos: videos) + Passages.media(contents.files)
        return contents
    }

    /// 评论区里的每一条（连回复），按编号先后；作者在评论区回别人的也算评论，标成作者本人写的
    static func comments(_ rawData: JSONValue) -> [Source.Comment]? {
        let tweets = (rawData["tweets"].array ?? []).compactMap(XTweet.init)
        guard let conversation = XThread(tweets: tweets, rootId: rawData["id"].string ?? "") else { return nil }
        func everyone(_ comments: [XThread.Comment]) -> [XTweet] { comments.flatMap { [$0.tweet] + everyone($0.replies) } }
        let author = conversation.root.authorId
        return everyone(conversation.comments).sorted { XTweet.precedes($0.id, $1.id) }
            .map { Source.Comment(id: $0.id, byAuthor: !author.isEmpty && $0.authorId == author) }
    }

    /// 原始数据里拿掉这几条推文；读不出编号的原样留着
    static func removing(_ ids: Set<String>, from rawData: JSONValue) -> JSONValue {
        guard case .object(var fields) = rawData, case .array(let tweets)? = fields["tweets"] else { return rawData }
        fields["tweets"] = .array(tweets.filter { tweet in XTweet(tweet).map { !ids.contains($0.id) } ?? true })
        return .object(fields)
    }

    /// 对话里每个人（引用推文的作者也算）的头像，每人一个，按编号先后第一次出现的顺序
    private static func avatars(of tweets: [XTweet]) -> [Contents.Avatar] {
        var seen: Set<String> = []
        var avatars: [Contents.Avatar] = []
        for tweet in tweets.sorted(by: { XTweet.precedes($0.id, $1.id) }).flatMap({ [$0] + ($0.quote.map { [$0] } ?? []) }) {
            guard !tweet.authorId.isEmpty, let url = tweet.avatarURL, seen.insert(tweet.authorId).inserted else { continue }
            avatars.append(Contents.Avatar(authorId: tweet.authorId, url: url))
        }
        return avatars
    }

    /// 正文去掉链接后没字时，文件夹名写什么：第一个媒体是视频写「视频」，有图（动图也算图）写「图片」
    private static func fallback(_ tweet: XTweet) -> String {
        guard let first = tweet.media.first else { return "推文" }
        return first.kind == .video ? "视频" : "图片"
    }

    /// .原始数据.json 的样子：哪条收藏（找不到文件夹时靠它找回来）、最近一次在哪个页面什么时候抓的，加上对话里的全部推文。
    private struct RawFile: Sendable {
        let rootId: String
        let conversationId: String
        let pageUrl: String
        let capturedAt: String

        /// 重新抓取只补新的、更新旧的（互动数等）：同一条推文新旧两份合在一起，这次没加载到的评论留着。按发布先后（编号）排。
        func merged(existing: [JSONValue], incoming: [JSONValue]) -> JSONValue {
            var byId: [String: JSONValue] = [:]
            for tweet in existing.flatMap({ $0["tweets"].array ?? [] }) + incoming {
                guard let id = XTweet(tweet)?.id else { continue }  // 包着一层的也认得出编号
                byId[id] = byId[id].map { $0.merged(with: tweet) } ?? tweet
            }
            let ordered = byId.sorted { XTweet.precedes($0.key, $1.key) }.map(\.value)
            var result: JSONValue = .object([
                "version": .int(1),
                "source": .string(Source.x.id),
                "id": .string(rootId),
                "conversation_id": .string(conversationId),
                "page_url": .string(pageUrl),
                "captured_at": .string(capturedAt),
                "tweets": .array(ordered),
            ])
            // 插件刷新只知道这次页面加载了哪些评论，不能宣告免费接口失败的页已补齐。
            // FxTwitter 真正请求成功后，由 XLinkClient 明确替换这份记录（空数组表示补齐）。
            if existing.contains(where: { $0["completion_errors"].array != nil }) {
                result = result.merged(with: .object(["completion_errors": .array(existing.flatMap { $0["completion_errors"].array ?? [] })]))
            }
            return result
        }
    }
}

private extension Character {
    var isASCIIDigit: Bool { isASCII && isNumber }
}
