import Foundation
import Shared
import Testing
@testable import Agent

// 内容.md 里没下的小红书图写转好 JPG 的地址（小红书这条线第 03 张，2026-12-17 用户在问答台选的，XhsImageLink）。
// 防：PNG 的原图地址写进 内容.md，在 Chrome 里一点就下载成文件、看不到；视频、头像、别的网站的地址也被加上一段；
// 以前存的一直是老写法；每回开后台都把小红书的 内容.md 全重写一遍。
@Suite struct XhsImageLinkTests {
    typealias F = FakeXhs

    @Test("只给 https 的 sns-img 小红书图加转 JPG 的一段：视频、头像、已经带了参数的、长得像的别的网站照旧")
    func readable() {
        let image = F.original(F.fileIds[0])
        #expect(XhsImageLink.readable(image) == image + "?imageView2/2/w/1920/format/jpg")
        for same in ["https://sns-bak-v1.xhscdn.com/stream/fake/hevc-720.mp4", "https://sns-video-bd.xhscdn.com/stream/fake.mp4",
                     "https://sns-avatar-qc.xhscdn.com/avatar/me", image + "?imageView2/2/w/1080", "http://127.0.0.1:8080/photo/1080x1440",
                     "https://sns-img-qc.xhscdn.com.example.com/photo", "http://sns-img-qc.xhscdn.com/photo"] {
            #expect(XhsImageLink.readable(same) == same, "\(same)")
        }
    }

    @Test("以前存的：开后台时没下的图改写成转好 JPG 的地址；过完记一笔，以后不再过")
    func oldNotes() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect())
        let library = agent.agent.library, folder = XhsCollectTests.folder
        // 开后台那一回可能还没轮到：先过一回，记下那一笔
        await library.relinkXhsContentsOnce()
        let new = try agent.contents(folder)
        let old = new.replacingOccurrences(of: XhsImageLink.jpeg, with: "")
        #expect(new.contains("![](\(F.original(F.fileIds[0]))\(XhsImageLink.jpeg))") && old != new, "\(new)")
        try Data(old.utf8).write(to: agent.library.appending(path: folder).appending(path: "内容.md"))

        await library.relinkXhsContentsOnce()
        #expect(try agent.contents(folder) == old, "记了那一笔，不再过")

        let key = Library.xhsContentsLinksKey
        try SQLite(path: agent.library.appending(path: "数据库/核心库.sqlite").path).execute("DELETE FROM settings WHERE key = ?", [.text(key)])
        await library.relinkXhsContentsOnce()
        #expect(try agent.contents(folder) == new, "以前存的改成新写法")
        #expect(try agent.rows("SELECT value FROM settings WHERE key = '\(key)'") == [[.text("1")]])
    }
}
