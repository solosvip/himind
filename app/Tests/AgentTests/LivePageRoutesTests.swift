import Foundation
import Shared
import Synchronization
import Testing
@testable import Agent

// 会动的网页的源代码收进来、试放、拿去放（网页这条线第 09 张）。试放换成假的，不开窗口。
// 防：放不好的也换上去，详情一片空白；别的网页往里塞东西、来读；重新保存以后放的还是老的；试到一半后台关了，那一份永远不试。
@Suite struct LivePageRoutesTests {
    static let home = "https://blog.example.com/posts/small-notes"
    static let good = LiveVerdict(words: 9, shown: 9, moved: 5, drawn: 20, canvas: 0)
    static let starved = LiveVerdict(words: 9, shown: 9, moved: 0, drawn: 20, canvas: 0, frames: 2)
    static let bad = LiveVerdict(words: 900, shown: 9, moved: 0, drawn: 0, canvas: 0)

    private func pack(_ html: String, script: Data = Data("go()".utf8)) throws -> Data {
        let files = [(Self.home, "text/html", Data(html.utf8)), ("https://cdn.example.com/a.js?v=2", "text/javascript", script)]
        let head = LivePack.Head(at: Self.home, words: 9, files: files.map { .init(url: $0.0, type: $0.1, size: $0.2.count) })
        let written = try JSONEncoder().encode(head)
        return files.reduce(Data([24, 16, 8, 0].map { UInt8(written.count >> $0 & 255) }) + written) { $0 + $1.2 }
    }

    private func collected(_ agent: TestAgent) async throws -> Int64 {
        _ = try await agent.post("/v1/collect", FakeWeb.collect())
        return try #require(try agent.rows("SELECT id FROM items").first?.first?.integer)
    }

    private func send(_ agent: TestAgent, _ item: Int64, _ pack: Data, origin: String? = TestAgent.pluginOrigin) async throws -> TestAgent.Reply {
        let reply = try await agent.send("POST", "/v1/live?item=\(item)", body: pack, origin: origin)
        await agent.agent.livePages.settled()
        return reply
    }

    private func live(_ agent: TestAgent, _ item: Int64) async throws -> String? {
        try WindowAPI.decoder.decode(SavedArticle.Reply.self, from: try await agent.get("\(SavedArticle.path)?id=\(item)").data).page?.live
    }

    private func get(_ agent: TestAgent, _ item: Int64, _ url: String, origin: String? = nil) async throws -> TestAgent.Reply {
        try await agent.get(LiveAddress(item: item, place: try #require(LiveAddress.place(of: url))).requestPath, origin: origin)
    }

    @Test("放得动的：详情给出从哪放，网页里的网址换成本地的，脚本要得到，存着的还是原样") func plays() async throws {
        let agent = try await TestAgent.start(liveTrial: { _, _ in Self.good })
        defer { agent.stop() }
        let item = try await collected(agent)
        #expect(try await live(agent, item) == nil)
        let html = #"<script src="https://cdn.example.com/a.js?v=2"></script>"#
        #expect(try await send(agent, item, pack(html)).status == 200)
        #expect(try await live(agent, item) == "himind-live://blog.example.com.i\(item)/posts/small-notes")

        let page = try await get(agent, item, Self.home)
        #expect(String(decoding: page.data, as: UTF8.self) == #"<script src="himind-live://cdn.example.com.i\#(item)/a.js?v=2"></script>"#)
        #expect(page.headers["content-type"] == "text/html; charset=utf-8")
        let script = try await get(agent, item, "https://cdn.example.com/a.js?v=3")
        #expect(script.status == 200 && String(decoding: script.data, as: UTF8.self) == "go()", "问号后面每回都换的也找得到")
        #expect(try await get(agent, item, "https://cdn.example.com/b.js").status == 404)
        let kept = agent.library.appending(path: WebCollectTests.folder).appending(path: "源代码/0")
        #expect(try String(contentsOf: kept, encoding: .utf8) == html)
    }

    @Test("放不好的：不换上去，不留在资料库里") func still() async throws {
        let agent = try await TestAgent.start(liveTrial: { _, _ in Self.bad })
        defer { agent.stop() }
        let item = try await collected(agent)
        #expect(try await send(agent, item, pack("<p>一</p>")).status == 200)
        #expect(try await live(agent, item) == nil)
        #expect(try await get(agent, item, Self.home).status == 404)
        #expect(try left(agent) == [])
    }

    private func left(_ agent: TestAgent) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: agent.library.appending(path: WebCollectTests.folder).path).filter { $0.contains("源代码") }
    }

    @Test("没放起来的过会儿再试：第三回成了照样留下；三回都不成才不留（防：保存那会儿电脑太忙，好好的网页就再也不会动）",
          arguments: [(2, nil, ["源代码"]), (3, nil, []), (2, starved, ["源代码"])] as [(Int, LiveVerdict?, [String])])
    func missed(times: Int, verdict: LiveVerdict?, kept: [String]) async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let item = try await collected(agent), tries = Mutex(0)
        let pages = LivePages(library: agent.agent.library, pauses: [.milliseconds(5), .milliseconds(10)]) { _, _ in
            tries.withLock { $0 += 1; return $0 > times ? Self.good : verdict }
        }
        try await agent.agent.library.keepLive(LivePack(try pack("<p>一</p>")), item: item)
        await pages.add(item)
        await pages.settled()
        #expect(tries.withLock { $0 } == 3)
        #expect(try left(agent) == kept)
    }

    @Test("重新保存：放得好的换成新的；新的放不好，老的也不留（字已经换成新的了）") func again() async throws {
        let plays = Mutex(true)
        let agent = try await TestAgent.start(liveTrial: { _, _ in plays.withLock { $0 } ? Self.good : Self.bad })
        defer { agent.stop() }
        let item = try await collected(agent)
        _ = try await send(agent, item, pack("<p>头一回</p>"))
        _ = try await send(agent, item, pack("<p>第二回</p>"))
        #expect(String(decoding: try await get(agent, item, Self.home).data, as: UTF8.self) == "<p>第二回</p>")
        plays.withLock { $0 = false }
        _ = try await send(agent, item, pack("<p>第三回</p>"))
        #expect(try await live(agent, item) == nil)
    }

    @Test("只收插件交来的、只给 himind 窗口；不是网页的、没有这一条的、拆不开的都不收") func guarded() async throws {
        let agent = try await TestAgent.start(liveTrial: { _, _ in Self.good })
        defer { agent.stop() }
        let item = try await collected(agent), whole = try pack("<p>一</p>")
        #expect(try await send(agent, item, whole, origin: nil).status == 403)
        #expect(try await send(agent, item, whole, origin: "https://evil.example.com").status == 403)
        #expect(try await send(agent, item + 1, whole).status == 404)
        #expect(try await send(agent, item, whole.dropLast()).status == 400)
        #expect(try await agent.send("POST", "/v1/live", body: whole).status == 400)
        #expect(try await live(agent, item) == nil)
        _ = try await send(agent, item, whole)
        #expect(try await get(agent, item, Self.home, origin: TestAgent.pluginOrigin).status == 403)
        // 推文没有源代码这一说
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [FakeTweets.tweet("100")]))
        let tweet = try #require(try agent.rows("SELECT id FROM items WHERE source = 'x'").first?.first?.integer)
        #expect(try await send(agent, tweet, whole).status == 404)
    }

    @Test("源代码的包和原版一样收到 60 MB（防：照别的接口只收 16 MB，图多一点的网页永远不会动）") func limits() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let over = try await agent.send("POST", "/v1/live?item=1", contentLength: PluginProtocol.maxPageBytes + 1)
        #expect(over.status == 413 && over.body["error"].string == "此网页过大（超过 60 MB）")
        // 17 MB：别的接口在头一到就拒，这里收得下（没有这一条收藏，往下走才说没有）
        let wide = try pack("<p>一</p>", script: Data(repeating: 97, count: 17 * 1024 * 1024))
        #expect(try await send(agent, 1, wide).status == 404)
    }

    @Test("试到一半后台关了：下次开起来接着试") func resumes() async throws {
        let first = try await TestAgent.start(liveTrial: { _, _ in Self.good })
        let item = try await collected(first)
        try await first.agent.library.keepLive(LivePack(try pack("<p>一</p>")), item: item)
        #expect(try await live(first, item) == nil)
        first.stop(keepLibrary: true)
        let second = try await TestAgent.start(library: first.library, liveTrial: { _, _ in Self.good })
        defer { second.stop() }
        await second.agent.livePages.settled()
        #expect(try await live(second, item) != nil)
    }
}
