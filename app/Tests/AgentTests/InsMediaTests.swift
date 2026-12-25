import Foundation
import Shared
import Testing
@testable import Agent

// Instagram 的图和视频下到资料库（Instagram这条线第 02 张）：库里记的是不会变的编号，下的时候才换成带签名的地址。图从检查自己的假图片服务取。
// 防：拿帖子的网址当图去下、重新抓取以后地址全变了就整条重下一遍、过期的地址还去要、过期了不说怎么补、头像每存一条就重下。
// 默认就下、不看总开关（第 04 张）。防：总开关关着，存下的帖子几天后全是空的；自己去掉的勾，一更新又勾上了。
@Suite struct InsMediaTests {
    typealias F = FakeIns
    static let photos = ["/photo/1080x1350.jpg", "/photo/720x1280.jpg", "/photo/1080x1080.jpg"]
    static let clip = "/vid/720x1280/a.mp4"
    static let avatar = "/photo/150x150.jpg"

    /// 新的资料库总开关是关着的，Instagram 一样照下；off 是自己把两格的勾都去掉了
    private func start(_ clock: TestClock = TestClock(), off: Bool = false) async throws -> TestAgent {
        let agent = try await TestAgent.start(clock: clock, downloadMedia: false, sources: F.sources)
        if off { try await agent.agent.library.setMediaDownload(.init(enabled: false, sources: [])) }
        return agent
    }

    private func save(_ agent: TestAgent, _ raw: JSONValue, action: String = "save", as code: String = F.code) async throws -> Int64 {
        let reply = try await agent.post("/v1/collect", F.collect(action, rootId: code, raw: raw))
        #expect(reply.status == 200, "\(reply.body)")
        await agent.downloaded()
        return try #require(try agent.rows("SELECT id FROM items WHERE source_id = '\(code)'").first?.first?.integer)
    }

    private func files(_ agent: TestAgent) throws -> [String] {
        try agent.rows("SELECT name || ' ' || state FROM files ORDER BY CAST(name AS INTEGER)").compactMap { $0[0].text }
    }

    private func note(_ agent: TestAgent, _ id: Int64) async throws -> NoteAPI.Reply {
        try NoteAPI.Reply.decoded(try await agent.get("\(NoteAPI.path)?id=\(id)").data)
    }

    @Test("什么都没设就下（总开关关着）：图、视频和它的封面、头像都到本机，内容.md 和详情指本机那一份；地址全变了的重新抓取一张都不重下，文件名不变")
    func downloads() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await start()
        defer { agent.stop() }
        let taken = F.Taken(host: images.url(""))
        let id = try await save(agent, taken.mixed())
        #expect(try files(agent) == ["1.webp done", "2.webp done", "3.webp done", "4.mp4 done"])
        let folder = try #require(try agent.items().first?["folder"]?.text)
        let text = try agent.contents(folder)
        #expect(text.contains("![](图片/1.webp)\n![视频封面](图片/2.webp)\n![视频](视频/4.mp4)\n![](图片/3.webp)"), "\(text)")
        for path in ["图片/1.webp", "图片/2.webp", "图片/3.webp", "视频/4.mp4"] {
            #expect(FileManager.default.fileExists(atPath: agent.library.appending(path: folder).appending(path: path).path), "\(path)")
        }
        let shown = try await note(agent, id)
        #expect(shown.images.allSatisfy { $0.state == .done && $0.src.hasPrefix("himind://files/item/\(id)/") }, "\(shown.images)")
        #expect(shown.images[1].video?.src.hasPrefix("himind://files/item/\(id)/4.mp4") == true && shown.images[1].video?.state == .done, "夹着的视频放本机那份")
        #expect(shown.comments.first?.avatar?.hasPrefix("himind://files/avatar/ins/") == true, "留言的人的头像也用本机那份（网上的几天就失效）：\(shown.comments)")

        let again = try await save(agent, F.Taken(host: images.url(""), round: 2).mixed(), action: "refresh")
        #expect(again == id)
        #expect(try files(agent) == ["1.webp done", "2.webp done", "3.webp done", "4.mp4 done"])
        #expect((Self.photos + [Self.clip, Self.avatar]).map { images.requests($0) } == [1, 1, 1, 1, 1], "防：签名变了就当成新图整条重下")
    }

    @Test("去掉了勾：只下第一张图（列表那张卡片还有封面），别的不去下；详情从网上看，单独下一段、存原图、导出都换成带签名的地址去要")
    func onDemand() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await start(off: true)
        defer { agent.stop() }
        let taken = F.Taken(host: images.url(""))
        let id = try await save(agent, taken.mixed())
        #expect(try files(agent) == ["1.webp done", "2.webp remote", "3.webp remote", "4.mp4 remote"])
        #expect((Self.photos + [Self.clip]).map { images.requests($0) } == [1, 0, 0, 0])
        let card = try #require(try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?source=ins&limit=10").data).items.first)
        #expect(card.media.first?.thumb?.hasPrefix("himind://files/thumb/\(id)/1.webp") == true, "防：几天后卡片墙上一片灰")

        #expect(try await agent.send("POST", MediaAPI.download, body: Data("{\"ids\": [\(id)], \"file\": \"4.mp4\"}".utf8), origin: nil).status == 200)
        await agent.downloaded()
        #expect(try files(agent) == ["1.webp done", "2.webp remote", "3.webp remote", "4.mp4 done"])

        let src = try #require(try await note(agent, id).images.last?.src)
        let original = try await agent.send("POST", OriginalAPI.path, body: try JSONEncoder().encode(OriginalAPI.Request(src: src)), origin: nil)
        #expect(original.status == 200 && original.data.prefix(4) == Data("RIFF".utf8), "看大图里存没下的那张：\(original.status)")

        let out = TestTemp.root.appending(path: "himind-ins-export-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: out) }
        _ = try await agent.agent.exporter.start(ExportAPI.Request(ids: [id], format: .markdown, folder: out.path))
        await agent.agent.exporter.idle()
        let state = await agent.agent.exporter.state()
        #expect(state.phase == .done && state.missing == 0 && state.failures.isEmpty, "\(state)")
        #expect(try files(agent) == ["1.webp done", "2.webp remote", "3.webp remote", "4.mp4 done"], "导出不写资料库")
    }

    @Test("地址过期了：不去要，写明重新抓取就能补上；重新抓取拿到新地址，自己接着下好")
    func expired() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await start()
        defer { agent.stop() }
        _ = try await save(agent, F.Taken(host: images.url(""), days: -1).mixed())
        #expect(try files(agent) == ["1.webp failed", "2.webp failed", "3.webp failed", "4.mp4 failed"])
        #expect(try agent.rows("SELECT DISTINCT error FROM files") == [[.text(InsMedia.expired)]])
        #expect((Self.photos + [Self.clip]).map { images.requests($0) } == [0, 0, 0, 0])
        let id = try await save(agent, F.Taken(host: images.url(""), round: 2).mixed(), action: "refresh")
        #expect(try await note(agent, id).images.allSatisfy { $0.state == .done })
        #expect(try files(agent) == ["1.webp done", "2.webp done", "3.webp done", "4.mp4 done"])
    }

    @Test("没下的过几天：详情说原网站拿不到了，不再给窗口去要；第一张图还在；重新抓取拿到新地址又能从网上看")
    func lapses() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let clock = TestClock()
        let agent = try await start(clock, off: true)
        defer { agent.stop() }
        let id = try await save(agent, F.Taken(host: images.url("")).mixed())
        #expect(try await note(agent, id).images.map(\.state) == [.done, .remote, .remote])
        clock.advance(days: 5)
        let later = try await note(agent, id)
        #expect(later.images.map(\.state) == [.done, .gone, .gone] && later.images[1].video?.state == .gone, "\(later.images)")
        _ = try await save(agent, F.Taken(host: images.url(""), round: 2, days: 9).mixed(), action: "refresh")
        #expect(try await note(agent, id).images.map(\.state) == [.done, .remote, .remote])
    }

    @Test("以前存过下载设置的：更新以后 Instagram 两格勾着，总开关照旧关着也下；自己去掉勾、重开都不会又勾上")
    func tickedAfterUpdate() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let old = try await start()
        try old.sql(#"UPDATE settings SET value = '{"enabled":false,"sources":["x"],"images":["x"],"videos":[]}' WHERE key = 'media_download'"#)
        try old.sql(#"INSERT OR IGNORE INTO settings (key, value) VALUES ('media_download', '{"enabled":false,"sources":["x"],"images":["x"],"videos":[]}')"#)
        old.stop(keepLibrary: true)
        func shown(_ agent: TestAgent) async throws -> JSONValue { try await agent.get(SettingsAPI.settings).body["media_download"] }
        func saved(_ images: [String], _ videos: [String]) -> JSONValue {
            .object(["enabled": .bool(false), "images": .array(images.map(JSONValue.string)), "videos": .array(videos.map(JSONValue.string))])
        }
        let updated = try await TestAgent.start(library: old.library, sources: F.sources)
        #expect(try await shown(updated) == saved(["x", "ins", "github"], ["ins"]))
        _ = try await save(updated, F.Taken(host: images.url("")).mixed())
        #expect(try files(updated) == ["1.webp done", "2.webp done", "3.webp done", "4.mp4 done"])

        let change = JSONValue.object(["media_download": saved(["x", "ins"], [])])
        #expect(try await updated.send("PUT", SettingsAPI.settings, body: try change.encoded(), origin: nil).status == 200)
        updated.stop(keepLibrary: true)
        let again = try await TestAgent.start(library: old.library, sources: F.sources)
        defer { again.stop() }
        #expect(try await shown(again) == saved(["x", "ins"], []), "防：去掉过的勾，一更新又回来了")
    }

    @Test("又勾上时问补不补：过期了的不算进去，补的时候也不去要；删掉已下载的，回话带着「几天就失效」的记号")
    func backfillAndRemove() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await start(off: true)
        defer { agent.stop() }
        let old = F.Taken(host: images.url(""), days: -1)
        var expired = try old.mixed()
        expired = expired.merged(with: .object(["media": expired["media"].merged(with: .object(["code": .string("Dmadeup0002")]))]))
        _ = try await save(agent, expired, as: "Dmadeup0002")
        let id = try await save(agent, F.Taken(host: images.url("")).mixed())
        let library = agent.agent.library
        let choice = SettingsAPI.MediaChoice(images: ["ins"], videos: ["ins"])
        let removed = try await library.removeMedia(.init(ids: [id])).value
        #expect(removed.files == 1 && removed.expires == true, "\(removed)")
        let plan = try await library.backfillPlan(choice)
        #expect(plan.images == 3 && plan.videos == 1, "两条都有图和视频没下，过期的那条不算：\(plan)")
        try await library.startBackfill(choice)
        #expect(try agent.rows("SELECT DISTINCT item_id FROM files WHERE state IN ('slow', 'done')") == [[.integer(id)]])
    }

    @Test("库里照字比的过期和一个个读的一样：早一秒、正好、晚一秒；没写过期时间的、别的来源的不算过期")
    func lapsedInDatabase() throws {
        let database = try SQLite(path: ":memory:")
        try database.execute("CREATE TABLE files (url TEXT, preview TEXT)")
        let address = InsMedia(code: F.code, key: "1").address
        let edge = TestAgent.now
        let signed = [-1.0, 0, 1].map { F.signed("/a.jpg", days: $0 / 86_400) }
        for preview in signed + ["https://scontent.example.com/a.jpg"] {
            try database.execute("INSERT INTO files VALUES (?, ?)", [.text(address), .text(preview)])
        }
        try database.execute("INSERT INTO files VALUES (?, NULL)", [.text(address)])
        try database.execute("INSERT INTO files VALUES ('https://example.com/a.jpg', ?)", [.text(signed[0])])
        let lapsed = InsMedia.lapsed(at: edge)
        let rows = try database.rows("SELECT \(lapsed.sql) FROM files ORDER BY rowid", lapsed.values).map { $0[0].integer == 1 }
        #expect(rows == [true, true, false, false, false, false])
        #expect(signed.map { InsMedia.isExpired($0, at: edge) } == Array(rows.prefix(3)))
    }

    @Test("作者真换了头像才重下")
    func newAvatar() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await start()
        defer { agent.stop() }
        let taken = F.Taken(host: images.url(""), round: 2)
        _ = try await save(agent, F.Taken(host: images.url("")).mixed())
        let user = JSONValue.object(["pk": .string(F.userId), "username": .string(F.handle), "profile_pic_url": .string(taken.url("/photo/152x152.jpg"))])
        _ = try await save(agent, taken.post([taken.photo("7000000000000000011", Self.photos[0])], extra: ["user": user]), action: "refresh")
        #expect(images.requests(Self.avatar) == 1 && images.requests("/photo/152x152.jpg") == 1)
        #expect(try agent.rows("SELECT state FROM avatars WHERE author_id = '\(F.userId)'") == [[.text("done")]])
    }
}
