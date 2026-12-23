import Foundation
import Shared
import Testing
@testable import Agent

// 实况图（小红书这条线第 07 张）：小红书笔记、抖音图文里会动的那几张图，动的那一段也存（视频/，接在全部图后面编号），照「下载媒体」视频那一格下；
// 内容.md 紧跟在那张图下面写一行；详情里那张图带上它；卡片还是几张图；不转文字、画面搜索不另算；以前存的开后台补记一遍。
// 防：实况那段没存（地址过些天失效就没了）、存成带签名几天就失效的地址、图片改了名、卡片张数多算、拿实况那段去转文字、
// 没勾视频也下、勾了不下、以前存的要用户一条条重新抓取。
@Suite struct LivePhotoTests {
    typealias F = FakeXhs
    static let folder = XhsCollectTests.folder
    static let fileIds = ["photo/1080x1440", "photo/900x1200"]
    /// 两张图，第一张是实况图
    static func note() -> JSONValue { F.note(images: [F.livePhoto(fileIds[0], clip: "live-1"), F.image(fileIds[1])]) }

    static func save(_ agent: TestAgent) async throws -> Int64 {
        #expect(try await agent.post("/v1/collect", F.collect(raw: note())).body["status"].string == "accepted")
        await agent.downloaded()
        return try #require(try agent.rows("SELECT id FROM items").first?.first?.integer)
    }

    static func files(_ agent: TestAgent, _ id: Int64) throws -> [[String]] {
        try agent.rows("SELECT name, state FROM files WHERE item_id = \(id) ORDER BY name").map { $0.compactMap(\.text) }
    }

    @Test("读笔记：实况图取不带签名的 sns-bak 地址；不是实况图、只有带签名地址的、stream 空着的是 nil；几组都有取组名排前面的")
    func reading() throws {
        #expect(try XhsNote(Self.note()).images.map(\.live) == [F.liveClip("live-1"), nil])
        let signedOnly = JSONValue.object(["EF4": .array([.object(["masterUrl": .string("https://sns-video-v4.xhscdn.com/stream/fake/x.mp4?sign=1")])])])
        let backup = { (name: String) in JSONValue.array([.object(["backupUrls": .array([.string("http://sns-bak-v1.xhscdn.com/stream/fake/\(name).mp4")])])]) }
        let both = JSONValue.object(["EF5": backup("hevc"), "EF4": backup("h264")])
        let odd = try XhsNote(F.note(images: [F.livePhoto("a", clip: "x", stream: signedOnly), F.livePhoto("b", clip: "y", stream: .object([:])),
                                              F.livePhoto("c", clip: "z", stream: both)]))
        #expect(odd.images.map(\.live) == [nil, nil, "https://sns-bak-v1.xhscdn.com/stream/fake/h264.mp4"])
    }

    @Test("收下：图照旧 图片/1.webp、2.webp，实况那段接着编 视频/3.mp4；没勾视频只记地址；内容.md 紧跟在第一张下面；卡片还是两张")
    func collects() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        _ = try await Self.save(agent)
        #expect(try agent.rows("SELECT name, kind, url, state FROM files ORDER BY name").map { $0.compactMap(\.text) } == [
            ["1.webp", "image", F.original(Self.fileIds[0]), "remote"],
            ["2.webp", "image", F.original(Self.fileIds[1]), "remote"],
            ["3.mp4", "video", F.liveClip("live-1"), "remote"],
        ])
        let text = try agent.contents(Self.folder)
        let (first, second) = (F.original(Self.fileIds[0]) + XhsImageLink.jpeg, F.original(Self.fileIds[1]) + XhsImageLink.jpeg)
        #expect(text.contains("\n![](\(first))\n![实况](\(F.liveClip("live-1")))\n![](\(second))\n"), "\(text)")
        let page = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?source=xhs&limit=10").data)
        #expect(page.items.first?.noteCount == 2 && page.items.first?.duration == nil)
    }

    @Test("勾了小红书的图片、没勾视频：图下了，实况那段只记地址、不去取")
    func followsVideoSetting() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start(downloadMedia: false, sources: F.sources(imageHost: images.url("/")))
        defer { agent.stop() }
        try await agent.agent.library.setMediaDownload(.init(enabled: true, images: [Source.xhs.id], videos: []))
        let id = try await Self.save(agent)
        #expect(try Self.files(agent, id) == [["1.webp", "done"], ["2.webp", "done"], ["3.mp4", "remote"]])
    }

    @Test("详情：实况图带上会动的那段（没下给原地址，带文件名、下没下）；不是实况图的不带；图的文件名不变")
    func detail() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        let id = try await Self.save(agent)
        let reply = try NoteAPI.Reply.decoded(try await agent.get("\(NoteAPI.path)?id=\(id)").data)
        #expect(reply.images.map(\.file) == ["1.webp", "2.webp"] && reply.video == nil)
        #expect(reply.images.map(\.live) == [NoteAPI.Live(src: F.liveClip("live-1"), file: "3.mp4", state: .remote), nil])
    }

    @Test("不当视频转文字、画面搜索不另算：几条一起转写时这条没有要转的；按意思搜只算两张图")
    func notAVideo() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        let id = try await Self.save(agent)
        #expect(try await agent.agent.library.enqueueTranscriptions([id], youtube: false).queued == 0)
        let contents = XhsContents.render(try XhsNote(Self.note()), saved: Date(), timeZone: .gmt)
        #expect(contents.passages.compactMap(\.media?.path) == ["图片/1.webp", "图片/2.webp"])
    }

    @Test("以前存的（这一版以前实况图只存了静图）：开后台补记一遍，只记地址不下、图不改名；过完了记下不再过")
    func recordsOldNotes() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        let id = try await Self.save(agent)
        await agent.agent.oldVideos.value  // 开后台时那一遍先过完再摆旧样子，免得它晚到把「过完了」又记上（待定第 195 张）
        try agent.sql("DELETE FROM files WHERE kind = 'video'")
        try agent.sql("DELETE FROM settings WHERE key = 'xhs-live-recorded'")
        await agent.agent.library.recordOldVideos()
        #expect(try Self.files(agent, id) == [["1.webp", "remote"], ["2.webp", "remote"], ["3.mp4", "remote"]])
        #expect(try agent.contents(Self.folder).contains("![实况]("))
        #expect(try agent.rows("SELECT value FROM settings WHERE key = 'xhs-live-recorded'").first?[0].text == "1")
    }

    @Test("重新抓取：以前只存了静图的（插件当时没交实况那段）这回交了，补上 视频/3.mp4，图不改名")
    func refetchFills() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        let flat = F.note(images: Self.fileIds.map { F.image($0) })
        #expect(try await agent.post("/v1/collect", F.collect(raw: flat)).body["status"].string == "accepted")
        let id = try #require(try agent.rows("SELECT id FROM items").first?.first?.integer)
        #expect(try Self.files(agent, id) == [["1.webp", "remote"], ["2.webp", "remote"]])
        #expect(try await agent.post("/v1/collect", F.collect("refresh", raw: Self.note())).status == 200)
        await agent.downloaded()
        #expect(try Self.files(agent, id) == [["1.webp", "remote"], ["2.webp", "remote"], ["3.mp4", "remote"]])
    }

    @Test("抖音图文：勾了抖音的视频，第一张图会动的那段存的时候下到 视频/4.mp4，内容.md 写本地路径，详情里放本机那一份")
    func douyinDownloads() async throws {
        let server = try FakeImageServer.start()
        defer { server.stop() }
        let agent = try await TestAgent.start(downloadMedia: false, sources: FakeDouyin.sources(playHost: server.url("/vid/1080x1920/")))
        defer { agent.stop() }
        try await agent.agent.library.setMediaDownload(.init(enabled: true, images: [], videos: [Source.douyin.id]))
        #expect(try await agent.post("/v1/collect", FakeDouyin.collectPhotos()).body["status"].string == "accepted")
        await agent.downloaded()
        let id = try #require(try agent.rows("SELECT id FROM items").first?.first?.integer)
        #expect(server.requests("/vid/1080x1920/" + FakeDouyin.clipId) == 1)
        #expect(try agent.contents(DouyinPhotoTests.folder).contains("\n![实况](视频/4.mp4)\n"))
        let reply = try NoteAPI.Reply.decoded(try await agent.get("\(NoteAPI.path)?id=\(id)").data)
        let live = try #require(reply.images.first?.live)
        #expect(live.src.hasPrefix("himind://files/item/\(id)/4.mp4") && live.file == "4.mp4" && live.state == .done, "\(live)")
    }
}
