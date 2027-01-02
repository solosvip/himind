import Foundation
import Testing
@testable import Agent

// 给 AI 读进知识库的那一份：评论区里只有作者自己说的（2027-01-02 用户定）。各来源的评论各有各的样子，一家一条；内容全是编的。
// 防：别人的评论被当成原文拆进知识库；作者回在别人下面的补充跟着丢了；窗口、核对原话用的整份也少了评论。
@Suite struct AuthorOnlyTests {
    struct Case: Sendable, CustomTestStringConvertible {
        let name: String
        let body: JSONValue
        /// 作者自己在评论里说的、别人说的
        let mine: [String], others: [String]
        var testDescription: String { name }
    }

    static let cases: [Case] = [
        Case(name: "X", body: FakeTweets.collect(root: "100", [
            FakeTweets.tweet("100", text: "虚构的手冲记录"), FakeTweets.tweet("101", handle: "alice", text: "水温多少", replyTo: "100"),
            FakeTweets.tweet("102", text: "九十二度", replyTo: "101"), FakeTweets.tweet("103", handle: "bob", text: "好喝吗", replyTo: "100"),
        ]), mine: ["九十二度"], others: ["水温多少", "好喝吗"]),
        Case(name: "小红书", body: FakeXhs.collect(), mine: ["青岛的，傍晚去"], others: ["在哪个海边", "好看"]),
        Case(name: "抖音", body: FakeDouyin.collect(), mine: ["浙江安吉的"], others: ["在哪个营地", "猫好乖"]),
        Case(name: "Instagram", body: FakeIns.collect(raw: FakeIns.Taken().post([FakeIns.Taken().photo("7000000000000000001", "/photo/1080x1350.jpg")])),
             mine: ["虚构港，早上去"], others: ["在哪个港口", "好看"]),
        Case(name: "哔哩哔哩", body: BiliCommentsTests.request("parts", BiliCommentsTests.sample),
             mine: ["木料尺寸写在第 3 集里", "第一次做成这样很好了"], others: ["榫头紧了半毫米", "紧了好，松了才麻烦"]),
    ]

    @Test("别人的评论去掉，作者自己的留着；整份的照旧都在，指纹不变", arguments: cases) func studied(_ one: Case) async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        #expect(try await agent.post("/v1/collect", one.body).status == 200)
        let item = try #require(try agent.rows("SELECT id FROM items").first?[0].integer), library = agent.agent.library
        let source = try await library.extractSource(item), whole = try await library.knowledgeMaterial(item).text
        for said in one.mine { #expect(source.body.contains(said) && whole.body.contains(said), "\(said)") }
        for said in one.others {
            #expect(!source.body.contains(said), "\(said)")
            #expect(whole.body.contains(said), "检查自己的准备：\(said)")
        }
        #expect(source.version == whole.version)
        #expect(try await library.studySource(item).body.contains(one.mine[0]))
    }

    @Test("图的编号照整份的数：去掉了别人评论里的图，作者后面那张还是原来的号") func numbers() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        func picture(_ n: Int) -> JSONValue { ListFixtures.photo("https://images.example/\(n).jpg", width: 10, height: 10) }
        func reply(_ id: String, _ handle: String, _ n: Int) -> JSONValue {
            ListFixtures.tweet(id, handle: handle, media: [picture(n)]).setting(["legacy", "in_reply_to_status_id_str"], .string("100"))
        }
        let tweets = [ListFixtures.tweet("100", media: [picture(1)]), reply("101", "alice", 2), reply("102", "bob", 3)]
        let mine = ListFixtures.tweet("103", media: [picture(4)]).setting(["legacy", "in_reply_to_status_id_str"], .string("102"))
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", tweets + [mine]))
        let item = try #require(try agent.rows("SELECT id FROM items").first?[0].integer), library = agent.agent.library
        let body = try await library.extractSource(item).body
        #expect(body.contains("〔图 1〕") && body.contains("〔图 4〕") && !body.contains("〔图 2〕") && !body.contains("〔图 3〕"), "\(body)")
        #expect(try await library.knowledgeMaterial(item, studied: true).text.pictures.map(\.url)
                == ["https://images.example/1.jpg", "https://images.example/4.jpg"], "防：去认了别人评论里的图")
    }
}
