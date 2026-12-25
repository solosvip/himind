import Foundation
import Shared
import Testing
@testable import Agent

// Instagram 的图和视频下到资料库（Instagram这条线第 02 张）：库里记的是不会变的编号，下的时候才换成带签名的地址。图从检查自己的假图片服务取。
// 防：拿帖子的网址当图去下、重新抓取以后地址全变了就整条重下一遍、过期的地址还去要、过期了不说怎么补、头像每存一条就重下。
@Suite struct InsMediaTests {
    typealias F = FakeIns
    static let photos = ["/photo/1080x1350.jpg", "/photo/720x1280.jpg", "/photo/1080x1080.jpg"]
    static let clip = "/vid/720x1280/a.mp4"
    static let avatar = "/photo/150x150.jpg"

    private func start(_ clock: TestClock = TestClock(), on: Bool = true) async throws -> TestAgent {
        let agent = try await TestAgent.start(clock: clock, downloadMedia: false, sources: F.sources)
        if on { try await agent.agent.library.setMediaDownload(.init(enabled: true, sources: [Source.ins.id])) }
        return agent
    }

    private func save(_ agent: TestAgent, _ raw: JSONValue, action: String = "save") async throws -> Int64 {
        let reply = try await agent.post("/v1/collect", F.collect(action, raw: raw))
        #expect(reply.status == 200, "\(reply.body)")
        await agent.downloaded()
        return try #require(try agent.rows("SELECT id FROM items").first?.first?.integer)
    }

    private func files(_ agent: TestAgent) throws -> [String] {
        try agent.rows("SELECT name || ' ' || state FROM files ORDER BY CAST(name AS INTEGER)").compactMap { $0[0].text }
    }

    private func note(_ agent: TestAgent, _ id: Int64) async throws -> NoteAPI.Reply {
        try NoteAPI.Reply.decoded(try await agent.get("\(NoteAPI.path)?id=\(id)").data)
    }

    @Test("勾着就下：图、视频和它的封面、头像都到本机，内容.md 和详情指本机那一份；地址全变了的重新抓取一张都不重下，文件名不变")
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

    @Test("没勾：不去下；详情从网上看，单独下一张、存原图、导出都换成带签名的地址去要")
    func onDemand() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await start(on: false)
        defer { agent.stop() }
        let taken = F.Taken(host: images.url(""))
        let id = try await save(agent, taken.mixed())
        #expect(try files(agent) == ["1.webp remote", "2.webp remote", "3.webp remote", "4.mp4 remote"])
        #expect((Self.photos + [Self.clip]).map { images.requests($0) } == [0, 0, 0, 0])

        #expect(try await agent.send("POST", MediaAPI.download, body: Data("{\"ids\": [\(id)], \"file\": \"4.mp4\"}".utf8), origin: nil).status == 200)
        await agent.downloaded()
        #expect(try files(agent) == ["1.webp remote", "2.webp remote", "3.webp remote", "4.mp4 done"])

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
        #expect(try files(agent) == ["1.webp remote", "2.webp remote", "3.webp remote", "4.mp4 done"], "导出不写资料库")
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
        _ = try await save(agent, F.Taken(host: images.url(""), round: 2).mixed(), action: "refresh")
        #expect(try files(agent) == ["1.webp done", "2.webp done", "3.webp done", "4.mp4 done"])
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
