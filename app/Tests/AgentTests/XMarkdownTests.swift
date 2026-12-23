import Foundation
import Testing
@testable import Agent

// 内容.md 怎么写（第 1 段第 03 张工单，规格「资料库」）：喂几种对话，核对写出来的整份 md。
// 顺序：开头（两条横线夹住）、全文、图片、引用、推文串，最后是评论，回复缩进在被回复的下面。
@Suite struct XMarkdownTests {
    typealias T = FakeTweets

    static let frontMatter = """
        ---
        来源: X
        链接: https://x.com/tester/status/100
        作者: "测试者（@tester）"
        发布: 2026-10-22 16:00
        保存: 2026-11-10 09:00
        ---
        """

    func render(_ tweets: [JSONValue], root: String = "100") throws -> Contents {
        let conversation = try #require(XThread(tweets: tweets.compactMap(XTweet.init), rootId: root))
        return XMarkdown.render(conversation, saved: TestAgent.now, timeZone: TimeZone(identifier: "Asia/Shanghai")!)
    }

    func root(_ text: String, media: T.Media = .none) -> JSONValue {
        T.tweet("100", name: "测试者", text: text, media: media)
    }

    @Test("开头、全文、图片：短链换回原链接，图片按出现顺序编号、写相对路径") func basics() throws {
        let tweet = root("第一段\n\n第二段 &amp; 更多 https://t.co/abc https://t.co/p100", media: .photos(2))
            .setting(["legacy", "entities", "urls"], .array([link("https://t.co/abc", "https://example.com/a")]))
        let output = try render([tweet])
        #expect(output.text == Self.frontMatter + """


            第一段

            第二段 & 更多 https://example.com/a

            ![](图片/1.webp)
            ![](图片/2.webp)

            """)
        // 防：md 里的编号和下载存的文件对不上，AI 看到的是别的图；第一条的图列表里显示，要缩略图；
        // 不下载时列表从 X 拿小一档的（媒体下载第 01 张）
        #expect(output.files == [
            Contents.File(name: "1.webp", url: "https://pbs.twimg.com/media/fake-100-1.jpg?name=orig", kind: .image, listed: true,
                          preview: "https://pbs.twimg.com/media/fake-100-1.jpg?name=small"),
            Contents.File(name: "2.webp", url: "https://pbs.twimg.com/media/fake-100-2.jpg?name=orig", kind: .image, listed: true,
                          preview: "https://pbs.twimg.com/media/fake-100-2.jpg?name=small"),
        ])
    }

    @Test("推文串按先后编号；评论在最后，回复缩进在被回复的下面") func threadAndComments() throws {
        let unloadedParent = T.tweet("106", handle: "carol", name: "丙", text: "回复一条没加载到的", conversation: "100", replyTo: "999")
        let tweets = [
            T.tweet("104", handle: "bob", name: "乙", text: "@alice @tester 回复乙", conversation: "100", replyTo: "102"),
            T.tweet("103", name: "测试者", text: "第三条", conversation: "100", replyTo: "101")
                .setting(["legacy", "created_at"], .string("Thu Oct 22 08:10:00 +0000 2026")),
            root("第一条"),
            T.tweet("105", name: "测试者", text: "@alice 作者在评论区回别人", conversation: "100", replyTo: "102"),
            T.tweet("102", handle: "alice", name: "甲", text: "@tester 评论甲", conversation: "100", replyTo: "100"),
            T.tweet("101", name: "测试者", text: "第二条", conversation: "100", replyTo: "100")
                .setting(["legacy", "created_at"], .string("Thu Oct 22 08:05:00 +0000 2026")),
            // 受限推文 X 包了一层，拆开照样算评论
            .object(["__typename": .string("TweetWithVisibilityResults"), "tweet": unloadedParent]),
            T.tweet("107", handle: "dave", name: "丁", text: "评论推文串第二条", conversation: "100", replyTo: "101"),
        ]
        #expect(try render(tweets).text == Self.frontMatter + """


            第一条

            ## 推文串（共 3 条，上面是第 1 条）

            **2/3** · 2026-10-22 16:05

            第二条

            **3/3** · 2026-10-22 16:10

            第三条

            ## 评论

            - **甲（@alice）** · 2026-10-22 16:00
              评论甲
              - **乙（@bob）** · 2026-10-22 16:00
                回复乙
              - **测试者（@tester）** · 2026-10-22 16:00
                作者在评论区回别人
            - **丙（@carol）** · 2026-10-22 16:00
              回复一条没加载到的
            - **丁（@dave）** · 2026-10-22 16:00
              评论推文串第二条

            """)
    }

    @Test("长文：标题、封面、分段、链接、列表、插图、分隔线、代码都在") func article() throws {
        let tweet = root("https://t.co/art").setting(["article"], try JSONValue.parse(Data(Self.articleJSON.utf8)))
        let output = try render([tweet])
        #expect(output.text == Self.frontMatter + """


            # 长文标题

            ![](图片/1.webp)

            开头一段，看[这里](https://example.com/link)。

            ### 小标题

            - 要点一
            - 要点二

            1. 第一步
            2. 第二步

            ![](图片/2.webp)

            > 引一句

            ---

            ```
            let a = 1
            let b = 2
            ```

            ```python
            print("贴进来的代码")
            ```

            [嵌入的推文](https://x.com/i/status/42)

            ![动图](图片/3.mp4)

            ![视频封面](图片/4.webp)
            [视频（在 X 上看）](https://x.com/tester/status/100)

            """)
        #expect(output.files == [
            Contents.File(name: "1.webp", url: "https://pbs.twimg.com/media/cover.jpg?name=orig", kind: .image, listed: true,
                          preview: "https://pbs.twimg.com/media/cover.jpg?name=small"),
            // 防：长文正文里的插图也做列表缩略图（列表里的长文只显示标题和封面）
            Contents.File(name: "2.webp", url: "https://pbs.twimg.com/media/m1.jpg?name=orig", kind: .image, listed: false,
                          preview: "https://pbs.twimg.com/media/m1.jpg?name=small"),
            Contents.File(name: "3.mp4", url: "https://video.twimg.com/tweet_video/g.mp4", kind: .clip, listed: false),
            // 视频的封面标成封面：画面搜索不单独算它（搜索第 07 张）
            Contents.File(name: "4.webp", url: "https://pbs.twimg.com/v1.jpg", kind: .image, listed: false, poster: true),
        ])
    }

    @Test("只抓到开头的长文：标题下面留着去原文的链接") func articlePreview() throws {
        let preview = try JSONValue.parse(Data(#"{"article_results": {"result": {"title": "长文标题"}}}"#.utf8))
        let tweet = root("https://t.co/art").setting(["article"], preview)
            .setting(["legacy", "entities", "urls"], .array([link("https://t.co/art", "https://x.com/i/article/9")]))
        #expect(try render([tweet]).text.hasSuffix("---\n\n# 长文标题\n\nhttps://x.com/i/article/9\n"))
    }

    @Test("引用：写在全文和图片后面，每行带 >，图片编号接着排") func quote() throws {
        let quoted = T.tweet("50", handle: "other", name: "别人", text: "被引用的\n\n第二段", media: .photos(1))
            .setting(["legacy", "created_at"], .string("Wed Oct 21 08:00:00 +0000 2026"))
        let tweet = root("看看这条 https://t.co/q https://t.co/p100", media: .photos(1))
            .setting(["legacy", "entities", "urls"], .array([link("https://t.co/q", "https://x.com/other/status/50")]))
            .setting(["legacy", "quoted_status_permalink"], .object(["url": .string("https://t.co/q")]))
            .setting(["quoted_status_result", "result"], quoted)
        let output = try render([tweet])
        #expect(output.text == Self.frontMatter + """


            看看这条

            ![](图片/1.webp)

            > 引用 别人（@other） · 2026-10-21 16:00
            >
            > 被引用的
            >
            > 第二段
            >
            > ![](图片/2.webp)

            """)
        #expect(output.files.map(\.name) == ["1.webp", "2.webp"])
        #expect(output.files.map(\.listed) == [true, true])  // 引用推文的图在列表里也显示

        // 引用的那条没加载到：正文里的链接留着，AI 还能顺着去看
        let unloaded = tweet.setting(["quoted_status_result"], nil)
        #expect(try render([unloaded]).text.contains("看看这条 https://x.com/other/status/50"))
    }

    @Test("评论里的图片、动图、视频和引用紧挨着写，动图存成 mp4，视频只留链接") func mediaInComments() throws {
        let gif: JSONValue = .object([
            "type": .string("animated_gif"),
            "url": .string("https://t.co/g"),
            "media_url_https": .string("https://pbs.twimg.com/tweet_video_thumb/g.jpg"),
            "video_info": .object(["variants": .array([
                .object(["content_type": .string("video/mp4"), "bitrate": .int(0), "url": .string("https://video.twimg.com/tweet_video/low.mp4")]),
                .object(["content_type": .string("video/mp4"), "bitrate": .int(832_000), "url": .string("https://video.twimg.com/tweet_video/high.mp4")]),
                .object(["content_type": .string("application/x-mpegURL"), "url": .string("https://video.twimg.com/tweet_video/g.m3u8")]),
            ])]),
        ])
        let quoted = T.tweet("50", handle: "other", name: "别人", text: "被引用的")
        let tweets = [
            root("第一条 https://t.co/p100", media: .photos(1)),
            T.tweet("102", handle: "alice", name: "甲", text: "@tester 动图评论 https://t.co/g", conversation: "100", replyTo: "100")
                .setting(["legacy", "extended_entities"], .object(["media": .array([gif])])),
            T.tweet("103", handle: "bob", name: "乙", text: "@tester 视频评论 https://t.co/v103", conversation: "100", replyTo: "100", media: .video),
            T.tweet("104", handle: "carol", name: "丙", text: "@tester 看这个", conversation: "100", replyTo: "100")
                .setting(["quoted_status_result", "result"], quoted),
            T.tweet("105", handle: "eve", name: "戊", text: "@tester 读不出时间的", conversation: "100", replyTo: "100")
                .setting(["legacy", "created_at"], nil),
            // 用户自己在开头写的 @某人：X 照样显示，md 里也留着
            T.tweet("106", handle: "fay", name: "己", text: "@someone 你看这个", conversation: "100", replyTo: "100")
                .setting(["legacy", "display_text_range"], .array([.int(0), .int(13)])),
        ]
        let output = try render(tweets)
        #expect(output.text == Self.frontMatter + """


            第一条

            ![](图片/1.webp)

            ## 评论

            - **甲（@alice）** · 2026-10-22 16:00
              动图评论
              ![动图](图片/2.mp4)
            - **乙（@bob）** · 2026-10-22 16:00
              视频评论
              ![视频封面](图片/3.webp)
              [视频（在 X 上看）](https://x.com/bob/status/103/video/1)
            - **丙（@carol）** · 2026-10-22 16:00
              看这个
              > 引用 别人（@other） · 2026-10-22 16:00
              >
              > 被引用的
            - **戊（@eve）**
              读不出时间的
            - **己（@fay）** · 2026-10-22 16:00
              @someone 你看这个

            """)
        // 防：动图存成封面那张静态图，或者挑了最糊的那个；评论里的图列表里不显示，不做缩略图；
        // 不下载时动图在列表里只能显示它的静态图（媒体下载第 01 张）；评论区里的标成评论、视频封面标成封面（画面搜索，搜索第 07 张）
        #expect(output.files == [
            Contents.File(name: "1.webp", url: "https://pbs.twimg.com/media/fake-100-1.jpg?name=orig", kind: .image, listed: true,
                          preview: "https://pbs.twimg.com/media/fake-100-1.jpg?name=small"),
            Contents.File(name: "2.mp4", url: "https://video.twimg.com/tweet_video/high.mp4", kind: .clip,
                          preview: "https://pbs.twimg.com/tweet_video_thumb/g.jpg", comment: true),
            Contents.File(name: "3.webp", url: "https://pbs.twimg.com/ext_tw_video_thumb/fake-103.jpg", kind: .image, comment: true, poster: true),
        ])
    }

    @Test("作者名里有引号、冒号、反斜杠，开头照样是合法的 YAML") func yamlQuoting() throws {
        let tweet = T.tweet("100", name: #"野"小浪": 测试\"#, text: "正文")
        let lines = try render([tweet]).text.components(separatedBy: "\n")
        #expect(lines.contains(#"作者: "野\"小浪\": 测试\\（@tester）""#))
    }

    func link(_ short: String, _ full: String) -> JSONValue {
        .object(["url": .string(short), "expanded_url": .string(full)])
    }

    /// 照 X 长文页的 GraphQL 结构编的（article.article_results.result），内容是虚构的。
    /// 贴进来的代码（MARKDOWN）、嵌入推文（TWEET）、长文里的动图和视频是照我们对 X 结构的了解编的，还没拿真长文核对过
    static let articleJSON = """
        {"article_results": {"result": {
          "title": "长文标题",
          "cover_media": {"media_info": {"original_img_url": "https://pbs.twimg.com/media/cover.jpg"}},
          "content_state": {
            "blocks": [
              {"type": "unstyled", "text": "开头一段，看这里。", "entityRanges": [{"offset": 6, "length": 2, "key": 0}]},
              {"type": "header-two", "text": "小标题", "entityRanges": []},
              {"type": "unordered-list-item", "text": "要点一", "entityRanges": []},
              {"type": "unordered-list-item", "text": "要点二", "entityRanges": []},
              {"type": "ordered-list-item", "text": "第一步", "entityRanges": []},
              {"type": "ordered-list-item", "text": "第二步", "entityRanges": []},
              {"type": "atomic", "text": " ", "entityRanges": [{"offset": 0, "length": 1, "key": 1}]},
              {"type": "blockquote", "text": "引一句", "entityRanges": []},
              {"type": "atomic", "text": " ", "entityRanges": [{"offset": 0, "length": 1, "key": 2}]},
              {"type": "code-block", "text": "let a = 1\\nlet b = 2", "entityRanges": []},
              {"type": "atomic", "text": " ", "entityRanges": [{"offset": 0, "length": 1, "key": 3}]},
              {"type": "atomic", "text": " ", "entityRanges": [{"offset": 0, "length": 1, "key": 4}]},
              {"type": "atomic", "text": " ", "entityRanges": [{"offset": 0, "length": 1, "key": 5}]},
              {"type": "atomic", "text": " ", "entityRanges": [{"offset": 0, "length": 1, "key": 6}]},
              {"type": "unstyled", "text": "", "entityRanges": []}
            ],
            "entityMap": [
              {"key": "0", "value": {"type": "LINK", "data": {"url": "https://example.com/link"}}},
              {"key": "1", "value": {"type": "MEDIA", "data": {"mediaItems": [{"mediaId": "m1"}]}}},
              {"key": "2", "value": {"type": "DIVIDER", "data": {}}},
              {"key": "3", "value": {"type": "MARKDOWN", "data": {"markdown": "```python\\nprint(\\"贴进来的代码\\")\\n```"}}},
              {"key": "4", "value": {"type": "TWEET", "data": {"tweetId": "42"}}},
              {"key": "5", "value": {"type": "MEDIA", "data": {"mediaItems": [{"mediaId": "g1"}]}}},
              {"key": "6", "value": {"type": "MEDIA", "data": {"mediaItems": [{"mediaId": "v1"}]}}}
            ]
          },
          "media_entities": [
            {"media_id": "m1", "media_info": {"__typename": "ApiImage", "original_img_url": "https://pbs.twimg.com/media/m1.jpg"}},
            {"media_id": "g1", "media_info": {"__typename": "ApiGif", "preview_image": {"original_img_url": "https://pbs.twimg.com/g1.jpg"},
              "variants": [{"content_type": "video/mp4", "bit_rate": 0, "url": "https://video.twimg.com/tweet_video/g.mp4"}]}},
            {"media_id": "v1", "media_info": {"__typename": "ApiVideo", "preview_image": {"original_img_url": "https://pbs.twimg.com/v1.jpg"},
              "variants": [{"content_type": "video/mp4", "bit_rate": 832000, "url": "https://video.twimg.com/v1.mp4"}]}}
          ]
        }}}
        """
}
