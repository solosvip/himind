import Foundation
import Testing
@testable import Agent

// X 的采集适配器：从插件交来的原始 GraphQL Tweet 里读出资料库要的几样，读法和插件一样（浏览器插件/平台/推特/推文数据.js）。
@Suite struct XConversationTests {
    typealias T = FakeTweets
    func capture(_ tweets: [JSONValue], root: String = "100") throws -> Capture {
        try FakeTweets.capture(T.collect(root: root, tweets))
    }

    func with(_ tweet: JSONValue, _ key: String, _ value: JSONValue) -> JSONValue { tweet.setting([key], value) }

    @Test("作者、发布时间、链接、成员") func readsBasics() throws {
        let result = try capture([T.tweet("100", handle: "karpathy"), T.tweet("101", conversation: "100", replyTo: "100")])
        #expect(result.sourceId == "100")
        #expect(result.authorHandle == "karpathy")
        #expect(result.authorId == "u-karpathy")
        #expect(result.published == Date(timeIntervalSince1970: 1_792_656_000))  // 2026-10-22 08:00 UTC
        #expect(result.url == "https://x.com/karpathy/status/100")
        #expect(result.memberIds == ["100", "101"])
        #expect(result.source == .x)
    }

    @Test("旧的作者结构也认") func readsOldUserShape() throws {
        // 防：X 还有一部分响应把 screen_name 放在 legacy 里，作者文件夹变成「@未知作者」
        #expect(try capture([T.tweet("100", handle: "old", oldUserShape: true)]).authorHandle == "old")
    }

    @Test("起名用的正文：长文用标题，长推文用全文，&amp; 换回字符") func leadText() throws {
        #expect(try capture([T.tweet("100", text: "普通")]).lead == "普通")
        #expect(try capture([T.tweet("100", text: "Tom &amp; Jerry")]).lead == "Tom & Jerry")
        let note = with(T.tweet("100", text: "被截断的开头…"), "note_tweet",
                        .object(["note_tweet_results": .object(["result": .object(["text": .string("长推文的全文")])])]))
        #expect(try capture([note]).lead == "长推文的全文")
        let article = with(T.tweet("100", text: "https://t.co/x"), "article",
                           .object(["article_results": .object(["result": .object(["title": .string("长文标题")])])]))
        #expect(try capture([article]).lead == "长文标题")
    }

    @Test("没字时用什么替代") func leadFallback() throws {
        #expect(try capture([T.tweet("100", media: .photos(2))]).leadFallback == "图片")
        #expect(try capture([T.tweet("100", media: .video)]).leadFallback == "视频")
        #expect(try capture([T.tweet("100")]).leadFallback == "推文")
    }

    @Test("原始数据：按编号先后排，重新抓取不冲掉以前的全文") func rawDataMerges() throws {
        // 编号按数字比，不按字符串：99 在 100 前面
        let first = try capture([T.tweet("100"), T.tweet("99", conversation: "100")]).rawData([])
        #expect(first["tweets"].array?.compactMap { $0["rest_id"].string } == ["99", "100"])
        #expect(first["id"].string == "100")

        // 先在长文页存了全文；再从首页重新抓取，首页那份只有标题，没有全文
        let full = with(T.tweet("100"), "article", .object(["article_results": .object(["result": .object([
            "title": .string("标题"), "content_state": .object(["blocks": .array([.string("第一段")])]),
        ])])]))
        let preview = with(T.tweet("100", likes: 5), "article", .object(["article_results": .object(["result": .object([
            "title": .string("标题"),
        ])])]))
        let saved = try capture([full]).rawData([])
        let refreshed = try capture([preview]).rawData([saved])
        let tweet = try #require(refreshed["tweets"].array?.first)
        #expect(tweet["article"]["article_results"]["result"]["content_state"]["blocks"].array?.count == 1)
        #expect(tweet["legacy"]["favorite_count"].int == 5)
    }

    @Test("受限推文（X 包了一层）：认得出编号，原始数据照插件交来的样子存") func keepsWrappedTweets() throws {
        let wrapped: JSONValue = .object(["__typename": .string("TweetWithVisibilityResults"),
                                          "tweet": T.tweet("101", conversation: "100", replyTo: "100")])
        let result = try capture([T.tweet("100"), wrapped])
        #expect(result.memberIds == ["100", "101"])
        // 防：存的是拆开后的样子，原始数据和插件交来的对不上
        #expect(result.rawData([])["tweets"].array?.last == wrapped)
    }

    @Test("原始数据里没有第一条：内容.md 报错，不写一份空的") func contentsNeedsRoot() throws {
        let raw = try capture([T.tweet("100")]).rawData([]).setting(["tweets"], .array([T.tweet("101")]))
        #expect(throws: XConversation.MissingRoot.self) { try XConversation.contents(raw, saved: TestAgent.now, timeZone: .gmt) }
    }

    @Test("缺东西的请求拒收") func rejectsIncomplete() {
        #expect(throws: Rejection.self) { try capture([T.tweet("100")], root: "") }
        #expect(throws: Rejection.self) { try capture([T.tweet("100")], root: "10a") }
        #expect(throws: Rejection.self) { try capture([]) }
        #expect(throws: Rejection.self) { try capture([T.tweet("101")]) }  // 第一条不在里面
    }

    @Test("读不出发布时间的拒收，不拿保存时间顶上") func rejectsMissingPublishTime() {
        // 防：文件夹名的日期定了就不改，用错了日期以后改不回来
        #expect(throws: Rejection.self) { try capture([T.tweet("100").setting(["legacy", "created_at"], nil)]) }
        #expect(throws: Rejection.self) { try capture([T.tweet("100").setting(["legacy", "created_at"], .string("2026-10-22"))]) }
    }
}
