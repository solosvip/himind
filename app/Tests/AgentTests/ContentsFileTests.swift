import Foundation
import Testing
@testable import Agent

// 每条收藏文件夹里的 内容.md（第 1 段第 03 张工单）：后台收下、重新抓取时照原始数据重写。
// md 本身怎么写在 XMarkdownTests；这里从本地接口喂请求，看资料库里的那份。
@Suite struct ContentsFileTests {
    typealias T = FakeTweets
    static let folder = "收藏/X/@tester/2026-10-22 虚构推文 100"

    @Test("收下时写 内容.md，和原始数据在同一个文件夹") func writtenOnSave() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let tweets = [T.tweet("100", media: .photos(1)), T.tweet("101", handle: "alice", text: "@tester 第一条评论", conversation: "100", replyTo: "100")]
        _ = try await agent.post("/v1/collect", T.collect(root: "100", tweets))

        let md = try agent.contents(Self.folder)
        #expect(md.hasPrefix("---\n来源: X\n链接: https://x.com/tester/status/100\n"))
        #expect(md.contains("\n保存: 2026-11-10 09:00\n"))
        #expect(md.contains("\n虚构推文 100\n\n![](图片/1.webp)\n"))
        #expect(md.contains("\n## 评论\n\n- **alice（@alice）** · 2026-10-22 16:00\n  第一条评论\n"))
    }

    @Test("重新抓取后 内容.md 跟着更新：新评论在里面，手改的被覆盖，保存时间还是第一次的") func rewrittenOnRefresh() async throws {
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100"), T.tweet("101", handle: "alice", conversation: "100", replyTo: "100")]))
        let file = agent.library.appending(path: Self.folder).appending(path: "内容.md")
        try Data("用户手改的".utf8).write(to: file)

        clock.advance(days: 1)
        let refresh = T.collect("refresh", root: "100", [T.tweet("100"), T.tweet("102", handle: "bob", text: "新评论", conversation: "100", replyTo: "100")])
        #expect(try await agent.post("/v1/collect", refresh).body["status"].string == "updated")

        let md = try agent.contents(Self.folder)
        #expect(md.contains("新评论"))
        #expect(md.contains("虚构推文 101"))  // 防：这次页面上没加载到的旧评论从 md 里消失
        #expect(!md.contains("用户手改的"))
        // 防：保存时间被改成重新抓取的时间，按保存时间排的列表跟着乱
        #expect(md.contains("\n保存: 2026-11-10 09:00\n"))
    }

    @Test("资料库整个挪走：内容.md 里的图片链接照样指得对") func survivesMovingLibrary() async throws {
        let first = try await TestAgent.start()
        let tweets = [T.tweet("100", media: .photos(2)), T.tweet("101", handle: "alice", conversation: "100", replyTo: "100", media: .photos(1))]
        _ = try await first.post("/v1/collect", T.collect(root: "100", tweets))
        let before = try first.contents(Self.folder)
        first.stop(keepLibrary: true)

        let moved = TestTemp.root.appending(path: "himind-agent-test-moved-\(UUID().uuidString)")
        try FileManager.default.moveItem(at: first.library, to: moved)
        let second = try await TestAgent.start(library: moved)
        defer { second.stop() }
        #expect(try await second.post("/v1/collect", T.collect("refresh", root: "100", tweets)).body["status"].string == "updated")

        let after = try second.contents(Self.folder)
        #expect(after == before)
        // 图片链接都是相对 内容.md 的：图片/1.webp 这样，不带资料库在哪
        let links = after.matches(of: /!\[[^\]]*\]\(([^)]*)\)/).map { String($0.output.1) }
        #expect(links == ["图片/1.webp", "图片/2.webp", "图片/3.webp"])
        #expect(!after.contains(first.library.path) && !after.contains(moved.path))
    }
}
