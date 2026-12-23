import Foundation
import Shared
import Testing
@testable import Agent

// 公众号详情问这一篇存下了什么（公众号这条线第 18 张，Shared 的 SavedArticle）。
// 防：原版没存下时详情一块空白；付费文章只存了一截，看的人当成全文；正文里的图只在备份里时原版里一块空白、没处恢复。
@Suite struct SavedArticleTests {
    typealias W = FakeWechat

    private func reply(_ agent: TestAgent, _ id: String) async throws -> (status: Int, body: JSONValue) {
        let got = try await agent.send("GET", SavedArticle.path + "?id=" + id, origin: nil)
        return (got.status, got.body)
    }

    @Test("原版在：说有原版，不带正文；没买的付费文章标出来")
    func withOriginal() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", W.collect())
        _ = try await agent.post("/v1/collect", W.collect(raw: W.article(title: "第三篇", mid: "2247480003", trial: true)))
        let whole = try await reply(agent, "1"), part = try await reply(agent, "2")
        #expect(whole.status == 200 && whole.body["original"] == .bool(true) && whole.body["trial"] == .bool(false))
        #expect(whole.body["text"].string == nil)
        #expect(part.body["original"] == .bool(true) && part.body["trial"] == .bool(true))
    }

    @Test("原版不在、读不出来：给 内容.md 的正文，不带开头那几行；内容.md 也没有时只说没有")
    func withoutOriginal() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", W.collect())
        let folder = agent.library.appending(path: WechatCollectTests.folder)
        try FileManager.default.removeItem(at: folder.appending(path: "原版.html"))
        let gone = try await reply(agent, "1")
        #expect(gone.status == 200 && gone.body["original"] == .bool(false))
        #expect(gone.body["text"].string == """
            # 虚构的公众号文章

            第一段讲**重点**。

            ![](https://mmbiz.qpic.cn/fake/body-1.jpg)

            ### 小标题

            第二段有[链接](https://example.com/more)。

            """)

        // 在、可是空的、写了一半、写坏了（找不到正文那一块）：打开是一块空白，和没有一样
        let file = folder.appending(path: "原版.html")
        for broken in [Data(), Data("<!DOCTYPE html><html><head><title>写了一".utf8), Data([0xFF, 0xFE, 0x00])] {
            try broken.write(to: file)
            let reply = try await reply(agent, "1").body
            #expect(reply["original"] == .bool(false) && reply["text"].string?.hasPrefix("# 虚构的公众号文章") == true)
        }

        // 在、可是读不出来（权限坏了）：和没有一样
        try Data("<html></html>".utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file.path)
        #expect(try await reply(agent, "1").body["original"] == .bool(false))

        // 内容.md 也没有：只说没有，不报错
        try FileManager.default.removeItem(at: folder.appending(path: "内容.md"))
        let empty = try await reply(agent, "1")
        #expect(empty.status == 200 && empty.body["original"] == .bool(false) && empty.body["text"].string == nil)
    }

    @Test("正文里下好的图写窗口能读的地址，没拿到的写原地址（防：正文里的图全是「未找到图片」）")
    func localImages() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let body = ["/photo/120x80.jpg", "/missing.jpg"].map { "<p><img src=\"\(images.url($0))\"/></p>" }.joined()
        let raw = W.article(page: W.page(body: body), cover: images.url("/photo/300x128.jpg"))
        _ = try await agent.post("/v1/collect", W.collect(raw: raw))
        #expect(try await agent.send("POST", MediaAPI.download, body: Data(#"{"ids": [1]}"#.utf8), origin: nil).status == 200)
        await agent.downloaded()
        let folder = agent.library.appending(path: WechatCollectTests.folder)
        try FileManager.default.removeItem(at: folder.appending(path: "原版.html"))
        let text = try #require(try await reply(agent, "1").body["text"].string)
        #expect(text.contains("](himind://files/item/1/2.webp?v=") && text.contains("](\(images.url("/missing.jpg")))") && !text.contains("](图片/"))
    }

    @Test("正文里下好的图删了、只在备份里：带着是哪几张、在哪个备份位置、原版里改回的原地址（防：原版里那几张打不开，没有「从备份恢复」；待定第 154 张）")
    func backup() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let body = ["/photo/120x80.jpg", "/photo/200x100.jpg"].map { "<p><img src=\"\(images.url($0))\"/></p>" }.joined()
        _ = try await agent.post("/v1/collect", W.collect(raw: W.article(page: W.page(body: body), cover: images.url("/photo/300x128.jpg"))))
        #expect(try await agent.send("POST", MediaAPI.download, body: Data(#"{"ids": [1]}"#.utf8), origin: nil).status == 200)
        await agent.downloaded()
        func saved() async throws -> SavedArticle.Reply {
            try WindowAPI.decoder.decode(SavedArticle.Reply.self, from: try await agent.get(SavedArticle.path + "?id=1").data)
        }
        let before = try await saved()
        #expect(before.backup == nil && before.links == nil, "都在本机")

        try agent.sql("""
            INSERT INTO backup_destinations (id, kind, name, location, added_at) VALUES ('t7', 'folder', 'T7', '/Volumes/没插上的T7', '2026-11-01T00:00:00Z')
            """)
        _ = try await agent.send("POST", MediaAPI.remove, body: Data(#"{"ids": [1]}"#.utf8), origin: nil)
        try agent.sql("INSERT INTO backup_places (difference, destination, time) SELECT id, 't7', '2026-12-01T00:00:00Z' FROM backup_differences")
        let pictures = try agent.rows("SELECT name FROM files WHERE item_id = 1 AND kind != 'video'").compactMap { $0[0].text }
        let reply = try await saved()
        let found = try #require(reply.backup)
        #expect(pictures.count >= 2 && Set(found.images) == Set(pictures) && found.places == ["t7"] && !found.restoring, "\(pictures) \(found)")
        #expect(found.folder == WechatCollectTests.folder && reply.original, "原版照旧在，那几张在原版里占位")
        // 删了已下载的，原版里那几张改回了原地址：带着每张的原地址，原版里照它认
        let links = try #require(reply.links)
        let originals = ["/photo/120x80.jpg", "/photo/200x100.jpg"].map { images.url($0) }
        #expect(Set(links.keys) == Set(pictures) && Set(links.values).isSuperset(of: originals), "\(links)")
    }

    @Test("没有这一条、编号写错、带着来源来问的都不给")
    func refuses() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        #expect(try await reply(agent, "7").status == 404)
        #expect(try await reply(agent, "0").status == 400)
        #expect(try await agent.send("GET", SavedArticle.path + "?id=1", origin: "https://mp.weixin.qq.com").status == 403)
    }
}
