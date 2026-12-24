import Foundation
import Shared
import Testing
@testable import Agent

// 插件存好正文以后接着交原版（网页这条线第 03 张）：收下、拆开、补下缺的，窗口来要就给；重新抓取换成新的；没存成的说为什么。
// 防：别的网页也能往资料库里塞东西；存成了另一条的；重抓一半断了、看到的是半新半旧；没存成的一声不吭；几十 MB 的包把别的接口的上限也放开了。
@Suite struct PagePackRoutesTests {
    typealias Part = FakeMHTML.Part
    static let folder = WebCollectTests.folder

    /// 收一篇网页，回它的编号
    private func collected(_ agent: TestAgent) async throws -> Int64 {
        _ = try await agent.post("/v1/collect", FakeWeb.collect())
        return try #require(try agent.rows("SELECT id FROM items").first?.first?.integer)
    }

    private func send(_ agent: TestAgent, _ item: Int64, _ pack: Data, origin: String? = TestAgent.pluginOrigin) async throws -> TestAgent.Reply {
        try await agent.send("POST", "/v1/page?item=\(item)&width=1440&height=900", body: pack, origin: origin)
    }

    private func html(_ body: String, css: String = "p{color:red}") -> Data {
        let head = "<head><link rel=\"stylesheet\" href=\"cid:css-1@mhtml.blink\"></head>"
        return FakeMHTML.pack([Part("text/html", FakeWeb.url, "<html>\(head)<body>\(body)</body></html>"),
                               Part("text/css", "", id: "css-1@mhtml.blink", css)])
    }

    private func parts(_ agent: TestAgent) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: agent.library.appending(path: Self.folder).appending(path: "原版").path).sorted()
    }

    private func saved(_ agent: TestAgent, _ item: Int64) async throws -> SavedArticle.Reply {
        try WindowAPI.decoder.decode(SavedArticle.Reply.self, from: try await agent.get("\(SavedArticle.path)?id=\(item)").data)
    }

    @Test("收下就拆开放进这一条的文件夹；窗口来要网页和它的样式都给，类型说对；详情说有原版，正文照样带着")
    func stores() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let item = try await collected(agent)
        #expect(try await saved(agent, item).original == false)
        let reply = try await send(agent, item, html("<p>原版的字</p>"))
        #expect(reply.status == 200 && reply.body["status"].string == "ok", "\(reply)")

        let page = try await agent.get("/v1/pages/\(item)")
        #expect(page.headers["content-type"] == "text/html; charset=utf-8" && String(decoding: page.data, as: UTF8.self).contains("原版的字"))
        let name = try #require(try parts(agent).first)
        let css = try await agent.get("/v1/pages/\(item)/\(name)")
        #expect(css.status == 200 && css.headers["content-type"]?.hasPrefix("text/css") == true && String(decoding: css.data, as: UTF8.self) == "p{color:red}")
        #expect(try await agent.get("/v1/pages/\(item)/0123456789abcdef.css").status == 404)
        #expect(try await agent.get("/v1/pages/\(item)/\(name)", origin: "https://evil.example.com").status == 403)
        let shown = try await saved(agent, item)
        #expect(shown.original && shown.text?.contains("记笔记要") == true && shown.page?.problem == nil)
    }

    @Test("重新抓取换成新的：用不着的样式清掉，没变的不重写")
    func again() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let item = try await collected(agent)
        _ = try await send(agent, item, html("<p>头一回</p>"))
        let before = try parts(agent)
        _ = try await send(agent, item, html("<p>第二回</p>", css: "p{color:blue}"))
        let after = try parts(agent)
        #expect(before.count == 1 && after.count == 1 && before != after)
        #expect(String(decoding: try await agent.get("/v1/pages/\(item)").data, as: UTF8.self).contains("第二回"))
    }

    @Test("包里没有的字体、图照原地址补下，带上来路；下不下来的不再要；补着的时候来看的等它，不用重开")
    func fillsIn() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let item = try await collected(agent)
        let late = "/photo/640x360.jpg"
        images.hold(late)
        #expect(try await send(agent, item, html("<img src=\"\(images.url(late))\"><img src=\"\(images.url("/gone.png"))\">")).status == 200)
        let list = try await agent.agent.library.pendingParts(item: item)
        let name = try #require(list.first { $0.url.hasSuffix(late) }?.name)
        async let asked = agent.get("/v1/pages/\(item)/\(name)")
        try await Task.sleep(for: .milliseconds(100))
        images.release(late)
        let picture = try await asked
        #expect(picture.status == 200 && picture.headers["content-type"] == "image/jpeg" && !picture.data.isEmpty)
        await agent.agent.pageParts.finish(item)
        #expect(try parts(agent).filter { !$0.hasSuffix(".css") } == [name], "下不下来的不留空文件，名单也清了")
        #expect(images.referers().contains("https://blog.example.com/"))
        #expect(images.requests("/gone.png") == 1)
    }

    @Test("补到一半后台关了：名单留着，下次开起来接着补")
    func resumes() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let first = try await TestAgent.start()
        let item = try await collected(first)
        let late = "/photo/640x360.jpg"
        images.hold(late)
        _ = try await send(first, item, html("<img src=\"\(images.url(late))\">"))
        first.stop(keepLibrary: true)
        await first.agent.pageParts.stop()
        await first.agent.pageParts.finish(item)
        #expect(try parts(first).contains(Library.pendingFile), "防：关的时候把没下完的当成下不下来的，再也不补")
        images.release(late)
        let second = try await TestAgent.start(library: first.library)
        defer { second.stop() }
        await second.agent.pageParts.resume()
        await second.agent.pageParts.finish(item)
        #expect(try parts(second).contains { $0.hasSuffix(".jpg") } && !parts(second).contains(Library.pendingFile))
    }

    @Test("没存成的记下为什么，详情里照它说；以后存成了就不说了；以前存成过的，这回没成不盖掉")
    func problems() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let item = try await collected(agent)
        let tooBig = "/v1/page?item=\(item)&problem=too_big"
        #expect(try await agent.send("POST", tooBig).status == 200)
        #expect(try await saved(agent, item).page?.problem == "too_big")
        #expect(try await send(agent, item, Data("不是打包".utf8)).status == 400)
        #expect(try await saved(agent, item).page?.problem == "unreadable")
        _ = try await send(agent, item, html("<p>成了</p>"))
        #expect(try await saved(agent, item).page?.problem == nil)
        #expect(try await agent.send("POST", tooBig).status == 200)
        let shown = try await saved(agent, item)
        #expect(shown.original && shown.page?.problem == nil)
        #expect(try await agent.send("POST", "/v1/page?item=\(item)&problem=别的").status == 400)
    }

    @Test("刚开始补就关后台：当场停下，不等那张图超时（防：关一回后台多等二十秒，那一份检查跟着慢）")
    func stopsRightAway() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let item = try await collected(agent), late = "/photo/640x360.jpg"
        images.hold(late)
        defer { images.release(late) }
        _ = try await send(agent, item, html("<img src=\"\(images.url(late))\">"))
        let parts = PageParts(library: agent.agent.library, network: .ephemeral)
        await parts.fill(item)
        await parts.stop()
        let begun = ContinuousClock.now
        await parts.finish(item)
        #expect(begun.duration(to: .now) < .seconds(10))
        #expect(try self.parts(agent).contains(Library.pendingFile), "没补完的名单留着")
    }

    @Test("只收插件发来的；没有的条目、不是网页的、存的时候已经换了一页的不收；没说多宽多高的不收")
    func rejects() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let item = try await collected(agent), pack = html("<p>字</p>")
        #expect(try await send(agent, item, pack, origin: nil).status == 403)
        #expect(try await send(agent, item, pack, origin: "https://blog.example.com").status == 403)
        #expect(try await send(agent, 999, pack).status == 404)
        #expect(try await agent.send("POST", "/v1/page?item=\(item)", body: pack).status == 400)
        let other = FakeMHTML.pack(at: "https://blog.example.com/other", [Part("text/html", "https://blog.example.com/other", "<html><body>别的</body></html>")])
        let reply = try await send(agent, item, other)
        #expect(reply.status == 409 && reply.body["error"].string == "页面已切换")
        #expect(try await saved(agent, item).original == false)
        // 推文没有原版这一说
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [ListFixtures.tweet("100", media: [])]))
        let tweet = try #require(try agent.rows("SELECT id FROM items WHERE source = 'x'").first?.first?.integer)
        #expect(try await send(agent, tweet, pack).status == 404)
    }

    @Test("原版的包收到 60 MB；别的接口照旧 16 MB")
    func limits() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let over = PluginProtocol.maxPageBytes + 1
        let big = try await agent.send("POST", "/v1/page?item=1&width=1&height=1", contentLength: over)
        #expect(big.status == 413 && big.body["error"].string == "此网页过大（超过 60 MB）")
        #expect(try await agent.send("POST", "/v1/collect", contentLength: PluginProtocol.maxBodyBytes + 1).status == 413)
    }
}
