import Foundation
import Shared
import Testing
@testable import Agent

// Reddit 帖子从插件交给后台（Reddit这条线第 02 张）：收成一条、按帖子编号认同一条、内容.md、列表那一行（摘要、版块）、详情（原帖按段、评论一层层）、作者主页、删评论。
// 防：存不进、存成两份、原帖的 Markdown 记号乱了（代码块里的空行、像标题的字）、评论挂错层、楼主回的没标出来、
// 页面上没展开的回复不提、读不懂的字和对不上的编号也收。
@Suite struct RedditCollectTests {
    typealias F = FakeReddit
    /// 文件夹名照规矩只取标题开头 20 个字
    static let folder = "收藏/Reddit/@made_up_maker/2026-12-15 A made-up post about…"

    @Test("收成一条：来源 Reddit，作者编号就是用户名；原文链接是帖子页；头像记下要下（作者和评论里的人各一份）；原始数据原样留着")
    func collects() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let reply = try await agent.post("/v1/collect", F.collect())
        #expect(reply.status == 200 && reply.body["status"].string == "accepted", "\(reply.body)")
        let item = try #require(try agent.items().first)
        #expect(item["source"] == .text("reddit") && item["source_id"] == .text(F.postId))
        #expect(item["author_id"] == .text(F.author) && item["author_handle"] == .text(F.author))
        #expect(item["url"] == .text(F.url) && item["folder"] == .text(Self.folder), "\(item)")
        let avatars = try agent.rows("SELECT author_id FROM avatars WHERE source = 'reddit' ORDER BY author_id").compactMap { $0.first?.text }
        #expect(avatars == ["another_reader", "curious_reader", F.author, "third_voice"])
        let raw = try agent.rawData(Self.folder)
        #expect(raw["source"] == .string("reddit") && raw["id"] == .string(F.postId) && raw["raw"] == F.raw())
    }

    @Test("内容.md：开头作者、版块、发布、链接、标签；标题、原帖照 Markdown（代码块里的空行留着、像标题的字转义）；评论一层层缩，楼主标出来，没展开的写几条")
    func contents() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect())
        #expect(try agent.contents(Self.folder) == """
            ---
            来源: Reddit
            作者: "made_up_maker"
            版块: "r/MadeUpModels"
            发布: 2026-12-15 20:00
            保存: 2026-11-10 09:00
            链接: \(F.url)
            标签: "Discussion"
            ---

            # A made-up post about small models

            Small models are **fine** for notes, see [my notes](https://example.com/notes).

            - fast
            - cheap

            ```
            run --small

            done
            ```

            \\# not a heading

            ## 评论

            - **curious_reader** · 2026-12-15 · 1000 赞
              Which one do you use?
              - **made_up_maker（楼主）** · 2026-12-15 · 152 赞
                The *tiny* one.
                - **third_voice** · 2026-12-15 · -3 赞
                  Same here
                  - （还有 2 条回复，存的时候页面上没展开）
            - **another_reader** · 2026-12-15 · 12 赞
              Nice write-up

            """)
    }

    @Test("链接帖：原帖下面写它指向的网址；同一篇再存是存过了，重新抓取照这次的换掉")
    func linkAndRefresh() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect(raw: F.raw(post: F.post(body: "", link: "https://www.example.com/story"))))
        #expect(try agent.contents(Self.folder).contains("# A made-up post about small models\n\n[example.com](https://www.example.com/story)\n"))
        #expect(try await agent.post("/v1/collect", F.collect()).body["status"].string == "already_collected")
        let refreshed = try await agent.post("/v1/collect", F.collect("refresh", raw: F.raw(comments: [])))
        #expect(refreshed.body["status"].string == "updated")
        #expect(try agent.items().count == 1)
        let text = try agent.contents(Self.folder)
        #expect(!text.contains("## 评论") && !text.contains("example.com/story") && text.contains("**fine**"))
    }

    @Test("转帖（第 07 张）：存成指向原帖的链接帖，内容.md、详情写「转自 r/版块」；版块写得不对的不认、照普通链接帖写网站")
    func crosspost() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let original = "https://www.reddit.com/r/OtherBoard/comments/1orig01/the_original/"
        _ = try await agent.post("/v1/collect", F.collect(raw: F.raw(post: F.post(body: "", link: original, extra: [
            "type": .string("crosspost"), "crosspost": .string("r/OtherBoard"),
        ]))))
        #expect(try agent.contents(Self.folder).contains("# A made-up post about small models\n\n[转自 r/OtherBoard](\(original))\n"))
        let detail = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await agent.get("\(ItemDetail.path)?id=1").data)
        #expect(detail.root.reddit?.crosspost == "r/OtherBoard" && detail.root.reddit?.link == original)
        _ = try await agent.post("/v1/collect", F.collect("refresh", raw: F.raw(post: F.post(body: "", link: original, extra: [
            "type": .string("crosspost"), "crosspost": .string("r/Other Board<b>"),
        ]))))
        let again = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await agent.get("\(ItemDetail.path)?id=1").data)
        let text = try agent.contents(Self.folder)
        #expect(again.root.reddit?.crosspost == nil && text.contains("[reddit.com](\(original))"))
    }

    @Test("列表那一行：标题、原帖开头一段当摘要、版块、赞数和评论数；没有字的帖子摘要是空的")
    func listRow() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect())
        _ = try await agent.post("/v1/collect", F.collect(rootId: "1fake02", raw: F.raw(post: F.post(id: "1fake02", body: "", extra: [
            "permalink": .string("/r/MadeUpModels/comments/1fake02/x/"),
        ]))))
        let page = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?source=reddit&limit=10").data)
        let item = try #require(page.items.first { $0.url == F.url })
        #expect(item.lead == "A made-up post about small models" && item.authorName == F.author && item.place == F.board)
        #expect(item.summary == "Small models are fine for notes, see my notes. fast cheap run --small done # not a heading")
        #expect(item.stats?.likes == 1_700 && item.stats?.replies == 610 && item.duration == nil && item.noteCount == nil)
        #expect(page.items.first { $0.url != F.url }?.summary == "")
    }

    @Test("详情：帖子照长文给（标题、原帖按段，代码块不拆开），版块、标签、赞同比例在 reddit 里；评论一层层，楼主标出来，没展开的写几条")
    func detail() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect())
        let detail = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await agent.get("\(ItemDetail.path)?id=1").data)
        #expect(detail.source == "reddit" && detail.url == F.url)
        let root = detail.root
        #expect(root.id == F.postId && root.authorHandle == F.author && root.text.isEmpty && root.stats?.likes == 1_700 && root.stats?.replies == 610)
        #expect(root.reddit == ItemDetail.Reddit(board: F.board, flair: "Discussion", upvoteRatio: 0.95))
        #expect(root.article?.title == "A made-up post about small models")
        #expect(root.article?.blocks.map(\.kind) == [.markdown, .markdown, .markdown, .markdown])
        #expect(root.article?.blocks.map { $0.text ?? "" } == [
            "Small models are **fine** for notes, see [my notes](https://example.com/notes).", "- fast\n- cheap", "```\nrun --small\n\ndone\n```",
            "\\# not a heading",
        ])
        #expect(detail.comments.map(\.post.authorHandle) == ["curious_reader", "another_reader"])
        let first = try #require(detail.comments.first)
        #expect(first.post.text == "Which one do you use?" && first.post.stats?.likes == 1_000 && !first.byAuthor && first.more == nil)
        let op = try #require(first.replies.first)
        #expect(op.byAuthor && op.post.text == "The *tiny* one." && op.replies.first?.more == 2 && op.replies.first?.post.stats?.likes == -3)
        #expect(op.post.url == F.url + "c2/")
    }

    @Test("作者资料卡的主页是 Reddit 的用户页")
    func authorPage() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect())
        let profile = try await agent.get("\(AuthorAPI.profile)?source=reddit&id=\(F.author)")
        #expect(profile.body["url"].string == "https://www.reddit.com/user/\(F.author)/")
    }

    @Test("删评论只拿掉它自己：回它的挂不回去，当最外层留着")
    func removeComment() throws {
        let adapter = RedditAdapter()
        let file: JSONValue = .object(["raw": F.raw()])
        #expect(adapter.comments(in: file)?.map(\.id) == ["c1", "c2", "c3", "c4"])
        #expect(adapter.comments(in: file)?.filter(\.byAuthor).map(\.id) == ["c2"])
        let left = try RedditPost(adapter.removing(["c2"], from: file)["raw"])
        #expect(left.comments.map(\.id) == ["c1", "c3", "c4"] && left.comments[0].replies.isEmpty)
    }

    @Test("拒收：种类不是帖子、编号对不上、没有标题、没有作者、地址不是帖子页、原帖读不懂；什么都不存")
    func refuses() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let bad: [(JSONValue, String)] = [
            (F.collect(kind: "article"), "只能是帖子"),
            (F.collect(rootId: "1fake09"), "对不上"),
            (F.collect(raw: F.raw(post: F.post(title: " "))), "标题"),
            (F.collect(raw: F.raw(post: F.post(extra: ["author": .string("")]))), "作者"),
            (F.collect(raw: F.raw(post: F.post(extra: ["permalink": .string("/r/MadeUpModels/comments/other/x/")]))), "地址"),
            (F.collect(raw: F.raw(post: F.post(body: "<div><p>not closed</div>"))), "读不懂"),
        ]
        for (body, reason) in bad {
            let reply = try await agent.post("/v1/collect", body)
            #expect(reply.body["status"].string == "rejected" && (reply.body["error"].string ?? "").contains(reason), "\(reply.body)")
        }
        #expect(try agent.items().isEmpty)
    }
}

// 平铺的评论怎么挂回去
@Suite struct RedditPostTests {
    typealias F = FakeReddit

    @Test("回的那条在前面的挂到它下面；回的那条不在（页面上没展开）的当最外层；同一条出现两回只留第一回")
    func tree() throws {
        let post = try RedditPost(F.raw(comments: [
            F.comment("a", author: "x", text: "1"), F.comment("b", parent: "missing", author: "y", text: "2"),
            F.comment("c", parent: "a", author: "z", text: "3"), F.comment("a", author: "x", text: "again"),
        ]))
        #expect(post.comments.map(\.id) == ["a", "b"] && post.comments[0].replies.map(\.id) == ["c"])
    }

    @Test("原帖按空行分段，``` 围着的代码块里的空行不分")
    func blocks() {
        #expect(MarkdownBlocks.split(["one", "", "```", "a", "", "b", "```", "", "", "two"]) == ["one", "```\na\n\nb\n```", "two"])
    }
}
