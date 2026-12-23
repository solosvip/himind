import Foundation
import Shared
import Testing
@testable import Agent

// YouTube 视频的翻译（YouTube这条线第 03 张，照 Reddit 那一套）：像插件那样存一个英文视频，像设置页那样给外文翻译分一个假模型，
// 再像窗口那样点「翻译」：标题和简介一回（只有网址的段不翻），评论各自一回；看详情、内容.md、列表那一行、关键词搜索。
// 防：YouTube 点了说「暂不支持」、评论跟着视频一起翻、中文的也出「翻译」、译文没进 内容.md 和搜索。
@Suite struct YouTubeTranslateTests {
    typealias F = FakeYouTube

    private static let echo: @Sendable (String) -> String = { asked in
        let items = (try? JSONValue.parse(Data(asked.utf8)))?.array ?? []
        let out = JSONValue.array(items.map { .object(["id": $0["id"], "text": .string("译：" + ($0["text"].string ?? ""))]) })
        return String(data: (try? out.encoded()) ?? Data(), encoding: .utf8) ?? ""
    }

    private func start(_ ai: FakeAIServer, video: JSONValue = F.video()) async throws -> TestAgent {
        let agent = try await TestAgent.start(downloadMedia: false)
        let comments = F.comments + [F.comment("Ugc3", author: "@local_viewer", text: "这个模型我也在用，很省电。")]
        _ = try await agent.post("/v1/collect", F.collect(raw: F.raw(video: video, comments: comments)))
        let added = try await window(agent, AIModelAPI.models, ["name": .string("假模型"), "url": .string(ai.base), "model": .string(FakeAIServer.model),
                                                               "key": .string(FakeAIServer.key)])
        let id = try #require(added.body["models"].array?.first?["id"].string)
        _ = try await window(agent, AIModelAPI.use, ["feature": .string("translate"), "model": .string(id)])
        return agent
    }

    private func window(_ agent: TestAgent, _ path: String, _ body: [String: JSONValue]) async throws -> TestAgent.Reply {
        try await agent.send("POST", path, body: try JSONValue.object(body).encoded(), origin: nil)
    }

    private func translate(_ agent: TestAgent, _ part: String = "main") async throws -> TestAgent.Reply {
        try await agent.send("POST", TranslateAPI.path, body: Data(#"{"id": 1, "part": "\#(part)"}"#.utf8), origin: nil)
    }

    private func everyone(_ comments: [ItemDetail.Comment]) -> [ItemDetail.Post] {
        comments.flatMap { [$0.post] + everyone($0.replies) }
    }

    @Test("英文的视频、评论出「翻译」，中文的评论不出；中文标题和简介的视频不出，点了也不问模型")
    func flags() async throws {
        let ai = try FakeAIServer.start()
        defer { ai.stop() }
        let agent = try await start(ai)
        defer { agent.stop() }
        let detail = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await agent.get("\(ItemDetail.path)?id=1").data)
        #expect(detail.root.translatable == true && detail.root.translation == nil)
        let byId = Dictionary(uniqueKeysWithValues: everyone(detail.comments).map { ($0.id, $0) })
        #expect(byId["Ugc1"]?.translatable == true && byId["Ugc3"]?.translatable == nil)

        let chinese = try await start(ai, video: F.video(title: "用小模型记笔记", description: "我平时怎么用小模型记笔记。\n\nhttps://example.com/notes"))
        defer { chinese.stop() }
        let shown = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await chinese.get("\(ItemDetail.path)?id=1").data)
        #expect(shown.root.translatable == nil)
        #expect(try await translate(chinese).status == 200 && ai.asked.isEmpty)
    }

    @Test("点视频的「翻译」：标题和简介一回问完（只有网址的段不交），评论不动；进内容.md、列表那一行换成译文、搜得到；再点不再问")
    func translatesVideo() async throws {
        let ai = try FakeAIServer.start()
        defer { ai.stop() }
        ai.reply = Self.echo
        let agent = try await start(ai, video: F.video(description: "How I take notes.\n\nhttps://example.com/only\n\nSee you next time."))
        defer { agent.stop() }
        let reply = try await translate(agent)
        #expect(reply.status == 200, "\(reply.body)")
        let shown = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: reply.data)
        let article = try #require(shown.root.translation?.article)
        #expect(article.title == "译：Small models for notes" && article.blocks == ["译：How I take notes.", nil, "译：See you next time."])
        #expect(everyone(shown.comments).allSatisfy { $0.translation == nil })
        let asked = try JSONValue.parse(Data((ai.asked.first?.says.last ?? "").utf8)).array?.compactMap { $0["id"].string }
        #expect(ai.asked.count == 1 && asked == ["\(F.videoId)#title", "\(F.videoId)#0", "\(F.videoId)#2"])

        let md = try agent.contents(YouTubeCollectTests.folder)
        #expect(md.hasSuffix("\n## 译文\n\n### 视频\n\n**译：Small models for notes**\n\n译：How I take notes.\n\n译：See you next time.\n"))
        let row = try #require(try await agent.get("/v1/items?source=youtube&limit=10").body["items"].array?.first)
        #expect(row["lead"].string == "译：Small models for notes" && row["translated"] == .bool(true))
        #expect(row["summary"].string == "译：How I take notes. https://example.com/only 译：See you next time.", "防：简介还是原文；只有网址的段丢了（待定第 184 张）")
        #expect(try await agent.get("/v1/items?q=\(SearchRoutesTests.encoded("译：See"))").body["items"].array?.count == 1)
        #expect(try await translate(agent).status == 200 && ai.asked.count == 1)
    }

    @Test("评论各自点：只翻那一条，内容.md「译文」一节写是谁的评论；中文的评论点了不问模型；没有这条评论回 404")
    func translatesComment() async throws {
        let ai = try FakeAIServer.start()
        defer { ai.stop() }
        ai.reply = Self.echo
        let agent = try await start(ai)
        defer { agent.stop() }
        let reply = try await translate(agent, "Ugc1.r1")
        #expect(reply.status == 200, "\(reply.body)")
        let shown = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: reply.data)
        let byId = Dictionary(uniqueKeysWithValues: everyone(shown.comments).map { ($0.id, $0) })
        #expect(byId["Ugc1.r1"]?.translation?.text == "译：The *tiny* one." && byId["Ugc1"]?.translation == nil && shown.root.translation == nil)
        #expect(try agent.contents(YouTubeCollectTests.folder).hasSuffix("## 译文\n\n### 评论：@made_up_channel · 1个月前 · 152 赞\n\n译：The *tiny* one.\n"))
        #expect(try await translate(agent, "Ugc3").status == 200 && ai.asked.count == 1)
        #expect(try await translate(agent, "nope").status == 404)
    }
}
