import Foundation
import Shared
import Testing
@testable import Agent

// 删评论（第 1 段第 11 张工单，Shared 的 CommentAPI）：从本地接口喂收件请求，像外框那样来删，再看详情、内容.md、原始数据、核心库，
// 然后像插件那样重新抓取，看删掉的回不回来。
@Suite struct CommentRoutesTests {
    typealias T = FakeTweets

    /// 一个对话：alice 发的第一条和推文串，bob、carol 的评论，dave 回 carol，alice 在评论区回 bob
    private static let conversation = [
        T.tweet("100", handle: "alice", name: "Alice", text: "第一条"),
        T.tweet("101", handle: "alice", text: "@alice 推文串第二条", replyTo: "100"),
        T.tweet("102", handle: "bob", text: "@alice bob 的评论", replyTo: "100"),
        T.tweet("103", handle: "alice", text: "@bob 作者回 bob", replyTo: "102"),
        T.tweet("104", handle: "carol", text: "@alice carol 的评论", replyTo: "100"),
        T.tweet("105", handle: "dave", text: "@carol dave 回 carol", replyTo: "104"),
    ]

    private func delete(_ agent: TestAgent, _ body: String, origin: String? = nil) async throws -> TestAgent.Reply {
        try await agent.send("POST", CommentAPI.delete, body: Data(body.utf8), origin: origin)
    }

    private func detail(_ agent: TestAgent, _ id: Int64 = 1) async throws -> ItemDetail.Detail {
        try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await agent.get("/v1/items/detail?id=\(id)").data)
    }

    /// 评论区里每一条的正文，回复跟在被回复的后面
    private func texts(_ comments: [ItemDetail.Comment]) -> [String] {
        comments.flatMap { [$0.post.text] + texts($0.replies) }
    }

    private func raw(_ agent: TestAgent, _ id: Int64 = 1) throws -> String {
        let folder = try #require(try agent.rows("SELECT folder FROM items WHERE id = \(id)").first?.first?.text)
        return try String(contentsOf: agent.library.appending(path: folder).appending(path: Library.rawDataFile), encoding: .utf8)
    }

    /// 原始数据里还有哪几条推文
    private func rawIds(_ agent: TestAgent, _ id: Int64 = 1) throws -> [String] {
        (try JSONValue.parse(Data(try raw(agent, id).utf8))["tweets"].array ?? []).compactMap { XTweet($0)?.id }
    }

    private func contents(_ agent: TestAgent, _ id: Int64 = 1) throws -> String {
        try agent.contents(try #require(try agent.rows("SELECT folder FROM items WHERE id = \(id)").first?.first?.text))
    }

    private func members(_ agent: TestAgent) throws -> [String] {
        try agent.rows("SELECT member_id FROM item_members WHERE item_id = 1 ORDER BY member_id").compactMap { $0[0].text }
    }

    @Test("删几条评论：详情、内容.md、原始数据里都没了，回真删掉的那几条；推文串、第一条删不了；回它的那条留着，推给窗口")
    func deletes() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", T.collect(root: "100", Self.conversation))
        let first = try await agent.get("/v1/events").body
        let before = first["seq"].int ?? 0, instance = first["instance"].string ?? ""

        let reply = try await delete(agent, #"{"id": 1, "comments": ["104", "101", "100", "999"]}"#)
        #expect(reply.status == 200)
        // 防：推文串、第一条、没有的那条也算删掉了（推文串不在评论区里，删不了）
        #expect(reply.body["deleted"].array?.compactMap(\.string) == ["104"])
        let after = try await detail(agent)
        #expect(after.root.text == "第一条" && after.thread.map(\.text) == ["推文串第二条"])
        // dave 回的是删掉的那条：留着，挪到最外层
        #expect(texts(after.comments) == ["bob 的评论", "作者回 bob", "dave 回 carol"])
        let md = try contents(agent), json = try raw(agent)
        #expect(!md.contains("carol 的评论") && md.contains("dave 回 carol") && md.contains("bob 的评论"))
        #expect(!json.contains("carol 的评论") && json.contains("dave 回 carol"))
        #expect(try rawIds(agent) == ["100", "101", "102", "103", "105"])
        // 删除名单只记哪个平台的哪条编号，不留内容；这条收藏里不再算有它（插件的蓝勾跟着没了）
        #expect(try agent.rows("SELECT source, comment_id FROM deleted_comments") == [[.text("x"), .text("104")]])
        #expect(try members(agent) == ["100", "101", "102", "103", "105"])
        let collected = try await agent.post(PluginProtocol.Path.collected, T.query(["104", "105"]))
        #expect(collected.body["collected_ids"].array?.compactMap(\.string) == ["105"])
        let events = try await agent.get("/v1/events?after=\(before)&instance=\(instance)")
        #expect(events.body["changed"].array?.compactMap(\.int) == [1])

        // 再删一样的：没有能删的，什么都不动
        let again = try await delete(agent, #"{"id": 1, "comments": ["104"]}"#)
        #expect(again.status == 200 && again.body["deleted"].array == [])
    }

    @Test("插件重新抓取：删掉的评论不回来（关掉后台再开也一样），新评论照常补进；用户在 X 上点保存的那一条照常存")
    func refresh() async throws {
        let first = try await TestAgent.start()
        _ = try await first.post("/v1/collect", T.collect(root: "100", Self.conversation))
        _ = try await delete(first, #"{"id": 1, "comments": ["102", "104"]}"#)
        first.stop(keepLibrary: true)
        let agent = try await TestAgent.start(library: first.library)
        defer { agent.stop() }

        let newer = T.tweet("106", handle: "erin", text: "@alice erin 的新评论", replyTo: "100")
        let refreshed = try await agent.post("/v1/collect", T.collect("refresh", root: "100", Self.conversation + [newer]))
        #expect(refreshed.status == 200)
        #expect(texts(try await detail(agent).comments) == ["作者回 bob", "dave 回 carol", "erin 的新评论"])
        let md = try contents(agent)
        #expect(!md.contains("bob 的评论") && !md.contains("carol 的评论") && md.contains("erin 的新评论"))
        #expect(try rawIds(agent) == ["100", "101", "103", "105", "106"])
        #expect(try members(agent) == ["100", "101", "103", "105", "106"])

        // 用户自己在 X 上点了那条评论的保存：不拦，存成一条新的收藏
        let saved = try await agent.post("/v1/collect", T.collect(root: "104", [Self.conversation[4]]))
        #expect(saved.status == 200)
        #expect(try agent.rows("SELECT source_id FROM items ORDER BY id").compactMap { $0[0].text } == ["100", "104"])
        #expect(try raw(agent, 2).contains("carol 的评论"))
    }

    @Test("仅保留作者本人：别人的评论全删，作者在评论区回别人的留着；推文串不动")
    func keepAuthor() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", T.collect(root: "100", Self.conversation))
        let reply = try await delete(agent, #"{"id": 1, "keep": "author"}"#)
        #expect(reply.status == 200)
        #expect(reply.body["deleted"].array?.compactMap(\.string) == ["102", "104", "105"])
        let after = try await detail(agent)
        #expect(after.thread.map(\.text) == ["推文串第二条"])
        #expect(texts(after.comments) == ["作者回 bob"])
        #expect(after.comments.map(\.byAuthor) == [true])
        let md = try contents(agent)
        #expect(!md.contains("bob 的评论"))
        // 只剩作者的，再点一次什么都不动
        let again = try await delete(agent, #"{"id": 1, "keep": "author"}"#)
        #expect(again.body["deleted"].array == [])
    }

    @Test("删掉的评论的图片连文件一起不要；后面的图片编号跟着挪，存好的改名、不重新下载")
    func images() async throws {
        let server = try FakeImageServer.start()
        defer { server.stop() }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let photo = { (size: String) in ListFixtures.photo(server.url("/photo/\(size).jpg"), width: 10, height: 10) }
        let root = ListFixtures.tweet("100", handle: "alice", media: [photo("300x200")])
        let bob = ListFixtures.tweet("102", handle: "bob", media: [photo("200x200")])
            .setting(["legacy", "in_reply_to_status_id_str"], .string("100")).setting(["legacy", "conversation_id_str"], .string("100"))
        let carol = ListFixtures.tweet("104", handle: "carol", media: [photo("640x360")])
            .setting(["legacy", "in_reply_to_status_id_str"], .string("100")).setting(["legacy", "conversation_id_str"], .string("100"))
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [root, bob, carol]))
        await agent.downloaded()
        let folder = try #require(try agent.rows("SELECT folder FROM items WHERE id = 1").first?.first?.text)
        let images = agent.library.appending(path: folder).appending(path: "图片")
        let carolImage = try Data(contentsOf: images.appending(path: "3.webp"))
        let requests = server.requests("/photo/640x360.jpg")

        _ = try await delete(agent, #"{"id": 1, "comments": ["102"]}"#)
        await agent.downloaded()
        let md = try contents(agent)
        #expect(md.contains("![](图片/2.webp)") && !md.contains("图片/3.webp"))
        #expect(try agent.rows("SELECT name, state FROM files WHERE item_id = 1 ORDER BY name") == [
            [.text("1.webp"), .text("done")], [.text("2.webp"), .text("done")],
        ])
        // carol 的图改名成 2.webp，bob 的那张连文件一起没了
        #expect(try Data(contentsOf: images.appending(path: "2.webp")) == carolImage)
        #expect(!FileManager.default.fileExists(atPath: images.appending(path: "3.webp").path))
        #expect(server.requests("/photo/640x360.jpg") == requests)
    }

    @Test("写错了说清哪里不对；插件和网页脚本用不了（带 Origin 的不收）；只收 POST") func rejects() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", T.collect(root: "100", Self.conversation))
        let plugin = try await delete(agent, #"{"id": 1, "keep": "author"}"#, origin: TestAgent.pluginOrigin)
        #expect(plugin.status == 403)
        #expect(try agent.rows("SELECT COUNT(*) FROM deleted_comments") == [[.integer(0)]])
        let cases: [(String, String)] = [
            ("不是 JSON", "要删的不是合法的 JSON"),
            (#"{"id": 1}"#, "comments、keep 要写一样"),
            (#"{"id": 1, "comments": ["102"], "keep": "author"}"#, "comments、keep 只能写一样"),
            (#"{"id": 1, "comments": []}"#, "comments 要 1～\(CommentAPI.maxComments) 条评论的编号"),
            (#"{"id": 1, "comments": [102]}"#, "comments 要 1～\(CommentAPI.maxComments) 条评论的编号"),
            (#"{"id": 1, "keep": "all"}"#, "keep 只能写 author（仅保留作者本人的）"),
            (#"{"id": "1", "keep": "author"}"#, "id 要写收藏的编号"),
            (#"{"id": 1, "keep": "author", "force": true}"#, "不认识的字段：force"),
        ]
        for (body, message) in cases {
            let reply = try await delete(agent, body)
            #expect(reply.status == 400, "\(body)")
            #expect(reply.body["error"].string == message, "\(body)")
        }
        #expect(try await delete(agent, #"{"id": 9, "keep": "author"}"#).status == 404)
        #expect(try await agent.send("GET", CommentAPI.delete, origin: nil).status == 405)
    }
}
