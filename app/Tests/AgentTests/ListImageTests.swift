import Foundation
import Testing
@testable import Agent

@Suite struct ListImageTests {
    @Test("真实下载完成后列表有头像和图地址，动图给 WebP 封面；地址可缓存")
    func downloadedURLs() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let tweet = ListFixtures.tweet("100", avatar: images.url("/photo/200x200.jpg"), media: [
            ListFixtures.photo(images.url("/photo/1200x800.jpg"), width: 1200, height: 800),
            ListFixtures.gif(images.url("/clip.mp4"), width: 64, height: 48),
        ])
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [tweet]))
        await agent.downloaded()
        let item = try #require(try await agent.get("/v1/items").body["items"].array?.first)
        let avatar = try #require(item["avatar"].string)
        let media = try #require(item["media"].array)
        #expect(avatar.hasPrefix("himind://files/avatar/x/u-tester?v="))
        #expect(media.count == 2 && media[1]["kind"].string == "clip" && media[1]["width"].int == 64)
        for (index, entry) in media.enumerated() {
            let thumb = try #require(entry["thumb"].string)
            #expect(thumb.hasPrefix("himind://files/thumb/1/\(index + 1).webp?v="))
            let (bytes, response) = try await TestHTTP.session.data(from: imageURL(thumb, port: agent.agent.port))
            let http = try #require(response as? HTTPURLResponse)
            #expect(http.statusCode == 200 && http.mimeType == "image/webp")
            #expect(http.value(forHTTPHeaderField: "Cache-Control")?.contains("immutable") == true)
            let file = await agent.agent.library.thumbnailURL(item: 1, name: "\(index + 1).webp")
            #expect(bytes == (try Data(contentsOf: file)))
        }
        #expect(try await TestHTTP.session.data(from: imageURL(avatar, port: agent.agent.port)).0 == Data(contentsOf: agent.library.appending(path: "收藏/X/.头像/u-tester.webp")))
    }

    @Test("缩略图、头像完成和重做都推送对应收藏，版本改变且旧地址不冒充新图")
    func completionEventsAndVersions() async throws {
        let root = TestTemp.root.appending(path: "himind-list-image-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let library = try Library(root: root)
        try await library.setMediaDownload(.init(enabled: true, sources: ["x"]))  // 新资料库默认不下（媒体下载第 01 张），这里看下好以后
        let tweet = ListFixtures.tweet("100", avatar: "https://images.example/avatar.jpg", media: [ListFixtures.photo("https://images.example/one.jpg", width: 1200, height: 800)])
        let capture = try FakeTweets.capture(FakeTweets.collect(root: "100", [tweet]))
        _ = try await library.collect(capture)
        let feed = library.changes
        let before = await feed.next(after: 0, instance: nil, hold: .zero)
        let jobs = try await library.pendingDownloads(limit: 4, skipping: [])
        for job in jobs { try await library.store(job, file: Data([1, 2]), thumbnail: job.listed ? Data([3, 4]) : nil, quality: 80) }
        let events = await feed.next(after: before.seq, instance: before.instance, hold: .zero)
        #expect(events.changed == [1])
        let first = try #require(try await library.lookup([1]).first)
        #expect(first.avatar != nil)
        let old = try #require(first.media.first?.thumb)
        let beforeRebuild = events.seq
        let opened = try #require(try await library.openListImage(.init(url: URL(string: old)!)!))
        defer { try? opened.close() }
        try await library.storeThumbnail(Data([5, 6]), for: .init(item: 1, name: "1.webp", url: "https://images.example/one.jpg", kind: .image))
        let rebuilt = try #require(try await library.lookup([1]).first?.media.first?.thumb)
        #expect(rebuilt != old)
        #expect(try opened.readToEnd() == Data([3, 4]), "已打开的旧图在换图后仍是旧字节，不会把新图装进旧地址")
        #expect(try await library.openListImage(.init(url: URL(string: old)!)!) == nil)
        #expect(await feed.next(after: beforeRebuild, instance: before.instance, hold: .zero).changed == [1])

        let database = try SQLite(path: root.appending(path: "数据库/核心库.sqlite").path)
        try database.script("""
            CREATE TRIGGER interrupt_version BEFORE UPDATE ON files WHEN NEW.thumbnail_version IS NOT NULL
            BEGIN SELECT RAISE(ABORT, '模拟换图后记新版本失败'); END;
            """)
        do {
            try await library.storeThumbnail(Data([7, 8]), for: .init(item: 1, name: "1.webp", url: "https://images.example/one.jpg", kind: .image))
            Issue.record("模拟的版本记账失败应当抛错")
        } catch {}
        #expect(try await library.openListImage(.init(url: URL(string: rebuilt)!)!) == nil, "写了新图却没记成新版本时，旧地址也不能读到新字节")
        #expect(try await library.lookup([1]).first?.media.first?.thumb == nil)
        try database.script("DROP TRIGGER interrupt_version")
        try await library.storeThumbnail(Data([7, 8]), for: .init(item: 1, name: "1.webp", url: "https://images.example/one.jpg", kind: .image))
        #expect(try await library.lookup([1]).first?.media.first?.thumb != rebuilt)
    }

    @Test("取图只认缩略图和头像，不读原图、绝对路径、上级目录或带 Origin 的请求")
    func boundaries() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        for path in ["/v1/files/thumb/1/../secret", "/v1/files/thumb/1/%2e%2e%2fsecret", "/v1/files/thumb/1/%2fetc%2fpasswd",
                     "/v1/files/thumb/1/1.mp4", "/v1/files/avatar/x/..", "/v1/files/avatar/unknown/1", "/v1/files/original/1/1.webp"] {
            #expect(try await agent.get(path).status == 404, "\(path)")
        }
        #expect(try await agent.get("/v1/files/thumb/1/1.webp", origin: "https://evil.example").status == 403)
    }

    @Test("缩略图里的符号链接跳到原始文件也不给读") func symlinks() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let tweet = ListFixtures.tweet("100", media: [ListFixtures.photo(images.url("/photo/100x100.jpg"), width: 100, height: 100)])
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [tweet]))
        await agent.downloaded()
        let item = try #require(try await agent.get("/v1/items").body["items"].array?.first)
        let value = try #require(item["media"].array?.first?["thumb"].string)
        let parts = try #require(URLComponents(string: value))
        let path = "/v1/files" + parts.path + "?" + (parts.percentEncodedQuery ?? "")
        let thumbnail = await agent.agent.library.thumbnailURL(item: 1, name: "1.webp")
        let secret = agent.library.appending(path: "不该被网页读取.txt")
        try Data("私密字节".utf8).write(to: secret)
        try FileManager.default.removeItem(at: thumbnail)
        try FileManager.default.createSymbolicLink(at: thumbnail, withDestinationURL: secret)
        #expect(try await agent.get(path).status == 404)
        #expect(try await agent.get(path + "&unexpected=1").status == 404)
    }

    private func imageURL(_ value: String, port: UInt16) throws -> URL {
        var parts = try #require(URLComponents(string: value))
        parts.scheme = "http"
        parts.host = "127.0.0.1"
        parts.port = Int(port)
        parts.path = "/v1/files" + parts.path
        return try #require(parts.url)
    }
}
