import Foundation
import Shared
import Testing
import UniformTypeIdentifiers
@testable import Agent

/// 给 GitHub 项目换封面（GitHub这条线第 09 张）：项目原来的封面在本机的假图片服务器上，自己选的是现画的一张。
/// 防：换回原来的要重新下、原网址没了就再也换不回；换的一下墙上先画成星图；重新抓取把换上的冲掉；连点几张后点的反被先点的盖掉。
@Suite struct GitHubCoverTests {
    typealias G = FakeGitHub
    typealias API = ProjectCoverAPI
    static let red = "/color/red/1280x640.jpg"

    private struct Stage {
        let agent: TestAgent
        let images: FakeImageServer

        func stop() {
            agent.stop()
            images.stop()
        }

        func collect(_ action: String = "save", cover: String? = red, readme: String = "<p>只有字</p>") async throws {
            let own: [String: JSONValue] = cover.map { ["cover": .string(images.url($0))] } ?? [:]
            let raw = G.project(readme: G.readme(readme), extra: own, without: cover == nil ? ["cover"] : [])
            _ = try await agent.post("/v1/collect", G.collect(action, raw: raw))
            await agent.downloaded()
        }

        func use(_ name: String) async throws -> TestAgent.Reply {
            try await agent.post(API.use, .object(["id": .int(1), "name": .string(name)]), origin: nil)
        }

        /// 自己选一张：一整张蓝的
        func add(_ color: (UInt8, UInt8, UInt8) = (30, 40, 220), width: Int = 2400, height: Int = 1200) async throws -> TestAgent.Reply {
            let file = TestTemp.root.appending(path: "cover-\(UUID().uuidString).png")
            try #require(FakeImageServer.solid(color, width, height, .png)).write(to: file)
            return try await add(file.path)
        }

        func add(_ path: String) async throws -> TestAgent.Reply {
            try await agent.post(API.add, .object(["id": .int(1), "path": .string(path)]), origin: nil)
        }

        /// 点开看到的那几张
        func covers() async throws -> [API.Choice] {
            let saved = try WindowAPI.decoder.decode(SavedArticle.Reply.self, from: try await agent.get("\(SavedArticle.path)?id=1").data)
            return try #require(saved.project).covers
        }

        /// 墙上那一张是什么颜色；没有图、画星图的是 nil
        func wall() async throws -> String? {
            let page = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?source=github").data)
            guard let thumb = page.items.first?.media.first?.thumb else { return nil }
            return try await color(thumb)
        }

        func color(_ address: String) async throws -> String {
            guard let image = ListImage(url: try #require(URL(string: address))) else { return address }
            let reply = try await agent.get(image.requestPath)
            guard reply.status == 200 else { return "\(reply.status)" }
            let point = try ImageReaderTests.pixel(reply.data, x: 20, y: 20)
            return point.red > 150 && point.blue < 100 ? "red" : point.blue > 150 && point.red < 100 ? "blue" : "\(point)"
        }
    }

    private func stage() async throws -> Stage {
        Stage(agent: try await TestAgent.start(downloadMedia: false), images: try FakeImageServer.start())
    }

    private func choices(_ reply: TestAgent.Reply) throws -> [API.Choice] {
        try #require(reply.status == 200, "\(reply.body)")
        return try WindowAPI.decoder.decode(API.Choices.self, from: reply.data).covers
    }

    @Test("自己选一张：墙上马上是它，重新抓取以后还是它；换回原来的不用再下，原网址没了也换得回，来回换几次都对")
    func ownAndBack() async throws {
        let stage = try await stage()
        defer { stage.stop() }
        try await stage.collect()
        #expect(try await stage.covers() == [.init(name: "original", kind: .original, current: true)])
        #expect(try await stage.wall() == "red")

        let added = try choices(try await stage.add())
        #expect(added.map(\.kind) == [.original, .own] && added.map(\.current) == [false, true] && added.last?.at == TestAgent.now, "\(added)")
        #expect(try await stage.wall() == "blue", "换完马上是新的，不等下载")
        #expect(try await stage.covers() == added, "点开看到的和回的是同一份")
        var colors: [String] = []
        for one in added { colors.append(try await stage.color(try #require(one.src))) }
        #expect(colors == ["red", "blue"], "小图各是各的")

        try await stage.collect("refresh", cover: "/missing.jpg")
        #expect(try await stage.wall() == "blue", "重新抓取，换上的还在")
        try await stage.collect("refresh")
        let own = try #require(added.last?.name)
        for (name, color) in [("original", "red"), (own, "blue"), (own, "blue"), ("original", "red"), ("original", "red")] {
            let now = try choices(try await stage.use(name))
            #expect(now.map(\.name) == ["original", own] && now.first(where: \.current)?.name == name, "\(now)")
            #expect(try await stage.wall() == color, "\(name)")
        }
        #expect(stage.images.requests(Self.red) == 1, "原来的那张只下过一回")
        #expect(try stage.agent.rows("SELECT COUNT(*) FROM files WHERE poster = 1") == [[.integer(1)]])
    }

    /// 防：在设置里点「删除已下载的」，自己换上的、从 HiGitHub 搬来的封面跟着没了，墙上只剩星图，又没有地方能下回来（2026-12-25 真出过）
    @Test("删除已下载的，不动自己换上的封面：整批删、单条删、去掉下载勾都一样；项目原来的那张照旧删") func keptWhenRemoving() async throws {
        let stage = try await stage()
        defer { stage.stop() }
        try await stage.collect()
        let github = JSONValue.object(["images": .array([.string("github")]), "videos": .array([])])
        _ = try choices(try await stage.add())
        #expect(try await stage.agent.post(BackfillAPI.local, github, origin: nil).body["files"].int == 0, "不算下载来的")
        #expect(try await stage.agent.post(BackfillAPI.remove, github, origin: nil).status == 200)
        #expect(try await stage.wall() == "blue")
        #expect(try await stage.agent.post(MediaAPI.remove, .object(["ids": .array([.int(1)])]), origin: nil).status == 200)
        #expect(try await stage.wall() == "blue")
        try await stage.agent.agent.library.setMediaDownload(.init(enabled: false, sources: []))
        try await stage.collect("refresh")
        #expect(try await stage.wall() == "blue")
        _ = try choices(try await stage.use("original"))
        #expect(try await stage.wall() == "red")
        _ = try await stage.agent.post(BackfillAPI.remove, github, origin: nil)
        #expect(try await stage.wall() == nil, "原来的那张是下载来的，照旧删；GitHub 的封面墙上只画本机存着的，删了画星图")
    }

    @Test("以前跟着删掉的封面：下次开后台自己照留着的那份补回来，不上网") func comesBack() async throws {
        var agent = try await TestAgent.start(downloadMedia: false)
        let images = try FakeImageServer.start()
        defer { (agent.stop(), images.stop()) }
        let first = Stage(agent: agent, images: images)
        try await first.collect()
        _ = try choices(try await first.add())
        // 以前那一版删完的样子
        try agent.sql("UPDATE files SET state = 'remote', thumbnail = 0, thumbnail_version = NULL, quality = NULL WHERE \(ProjectCover.isOwnRow)")
        #expect(try await first.wall() == nil)
        agent.stop(keepLibrary: true)
        agent = try await TestAgent.start(library: agent.library, downloadMedia: false)
        // 接着下是开起来以后另起的：这时问「下完没有」，还没开始也会当成没活
        let again = Stage(agent: agent, images: images)
        try await PhoneInboxTests.waitUntil { try await again.wall() == "blue" }
        // 从备份恢复：图片/ 里缺了这一张
        let library = agent.agent.library, stored = try await library.restoreStored(after: 0, limit: 10)
        for one in stored { try FileManager.default.removeItem(at: agent.library.appending(path: "\(one.folder)/\(one.place)")) }
        #expect(try await library.unloadAbsent(stored) == 1)
        await agent.agent.downloads.kick()
        await agent.downloaded()
        #expect(try await Stage(agent: agent, images: images).wall() == "blue")
        #expect(images.requests(Self.red) == 1)
    }

    @Test("自己选的太大先缩小，竖的也收；内容.md、原始数据都没动")
    func fits() async throws {
        let stage = try await stage()
        defer { stage.stop() }
        try await stage.collect()
        let folder = try #require(try stage.agent.items().first?["folder"]?.text)
        let before = try stage.agent.contents(folder)
        let raw = try stage.agent.rawData(folder)
        _ = try choices(try await stage.add(width: 4000, height: 2000))
        let tall = try choices(try await stage.add(width: 600, height: 900))
        let home = stage.agent.library.appending(path: folder)
        var sizes: [String] = []
        for one in tall.dropFirst() {
            let (width, height) = try ImageReaderTests.size(try Data(contentsOf: home.appending(path: ".封面/\(one.name)")))
            sizes.append("\(width)x\(height)")
        }
        #expect(sizes == ["1440x720", "600x900"])
        #expect(Set(tall.map(\.name)).count == 3, "同一秒里放进来两张，不互相盖掉")
        #expect(try stage.agent.contents(folder) == before)
        #expect(try stage.agent.rawData(folder) == raw)
    }

    @Test("说明书里的第一张图当封面、说明书的图也下着：换走再换回，说明书里那张一直在")
    func fromReadme() async throws {
        let stage = try await stage()
        defer { stage.stop() }
        try await stage.agent.agent.library.setMediaDownload(.init(enabled: true, sources: [Source.github.id]))
        try await stage.collect(cover: nil, readme: "<p><img src=\"\(stage.images.url(Self.red))\"/></p>")
        let folder = try #require(try stage.agent.items().first?["folder"]?.text)
        let picture = stage.agent.library.appending(path: "\(folder)/图片/1.webp")
        #expect(FileManager.default.fileExists(atPath: picture.path))
        #expect(try await stage.wall() == "red")
        _ = try choices(try await stage.add())
        #expect(try await stage.wall() == "blue")
        #expect(FileManager.default.fileExists(atPath: picture.path))
        #expect(try stage.agent.contents(folder).contains("![](图片/1.webp)"))
        _ = try choices(try await stage.use("original"))
        #expect(try await stage.wall() == "red")
        #expect(FileManager.default.fileExists(atPath: picture.path))
        #expect(stage.images.requests(Self.red) == 1)
    }

    @Test("项目自己没有封面：换上再换回去是星图；原来的那格不带图")
    func chart() async throws {
        let stage = try await stage()
        defer { stage.stop() }
        try await stage.collect(cover: nil)
        #expect(try await stage.wall() == nil)
        let added = try choices(try await stage.add())
        #expect(added.first == .init(name: "original", kind: .original))
        #expect(try await stage.wall() == "blue")
        _ = try choices(try await stage.use("original"))
        #expect(try await stage.wall() == nil)
        #expect(try stage.agent.rows("SELECT COUNT(*) FROM files") == [[.integer(0)]], "换下来的不留记录")
    }

    @Test("从 HiGitHub 搬来就带着封面、原来的没下过：换回去时现下；下不到说原因，封面不动")
    func neverStored() async throws {
        let agent = try await HiGitHubImportTests.paused()
        let stage = Stage(agent: agent, images: try FakeImageServer.start())
        defer { stage.stop() }
        let blue = try #require(FakeImageServer.solid((30, 40, 220), 640, 320, .png))
        try await HiGitHubImportTests.move(agent, try FakeHiGitHub.file(FakeHiGitHub.export([FakeHiGitHub.project(1)], covers: [1: blue])))
        await agent.downloaded()
        func readme(_ cover: String) async throws {
            let raw = G.project(name: "lamp-1", id: "5001", readme: G.readme("<p>只有字</p>"), extra: ["cover": .string(stage.images.url(cover))])
            _ = try await agent.post("/v1/collect", G.collect("refresh", id: "5001", raw: raw))
            await agent.downloaded()
        }
        try await readme("/missing.jpg")
        #expect(try await stage.covers() == [
            .init(name: "original", kind: .original, src: stage.images.url("/missing.jpg")),
            .init(name: "HiGitHub", kind: .moved, current: true, src: "himind://files/cover/1/HiGitHub"),
        ])
        let refused = try await stage.use("original")
        #expect(refused.status == 502 && refused.body["error"].string?.hasPrefix("默认封面无法下载：") == true, "\(refused.body)")
        #expect(try await stage.wall() == "blue")

        try await readme(Self.red)
        #expect(stage.images.requests(Self.red) == 0, "换着别的，原来的先不下")
        #expect(try choices(try await stage.use("original")).map(\.current) == [true, false])
        #expect(try await stage.wall() == "red")
        _ = try choices(try await stage.use("HiGitHub"))
        _ = try choices(try await stage.use("original"))
        #expect(try await stage.wall() == "red" && stage.images.requests(Self.red) == 1, "下过一回就留着")
    }

    @Test("接连点两张：先点的那张还在下、后到，也还是后点的那张")
    func lastWins() async throws {
        let agent = try await HiGitHubImportTests.paused()
        let stage = Stage(agent: agent, images: try FakeImageServer.start())
        defer { stage.stop() }
        try await stage.collect(cover: "/missing.jpg")
        let own = try #require(try choices(try await stage.add()).last?.name)
        try await stage.collect("refresh")
        stage.images.hold(Self.red)
        async let first = stage.use("original")
        try await PhoneInboxTests.waitUntil { stage.images.requests(Self.red) == 1 }
        #expect(try choices(try await stage.use(own)).last?.current == true)
        stage.images.release(Self.red)
        #expect(try choices(try await first).last?.current == true, "先点的那一回也说现在用着的是哪张")
        #expect(try await stage.wall() == "blue")
    }

    @Test("不是图片、没有这个文件、没有这一张、没有这个项目、别的来源的：说清楚，什么都不动；插件和网页碰不到")
    func refuses() async throws {
        let stage = try await stage()
        defer { stage.stop() }
        try await stage.collect()
        let before = try await stage.covers()
        let words = TestTemp.root.appending(path: "words-\(UUID().uuidString).png")
        try Data("不是图片".utf8).write(to: words)
        let notPicture = try await stage.add(words.path)
        #expect(notPicture.status == 400 && notPicture.body["error"].string == "所选文件不是可用的图片，或图片尺寸过大", "\(notPicture.body)")
        #expect(try await stage.add("/没有/这个.png").status == 400)
        #expect(try await stage.add("这个.png").status == 400)
        for name in ["own-1", "现用", "原来的网址", "../内容.md", ".."] { #expect(try await stage.use(name).status == 404, "\(name)") }
        #expect(try await stage.agent.post(API.use, .object(["id": .int(99), "name": .string("original")]), origin: nil).status == 404)
        #expect(try await stage.agent.post(API.use, .object(["id": .int(1), "name": .string("original")])).status == 403)
        _ = try await stage.agent.post("/v1/collect", FakeWeb.collect())
        let web = try await stage.agent.post(API.use, .object(["id": .int(2), "name": .string("original")]), origin: nil)
        #expect(web.status == 404, "\(web.body)")
        #expect(try await stage.covers() == before)
        #expect(try await stage.wall() == "red")
        #expect(try await stage.agent.get("/v1/files/cover/1/original").status == 404, "没换过就没留")
    }
}
