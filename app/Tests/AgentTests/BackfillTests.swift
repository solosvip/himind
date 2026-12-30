import Foundation
import Shared
import Testing
@testable import Agent

// 补下载、删掉已下载的（媒体下载第 02 张，规格 .scratch/媒体下载/spec.md 用户故事 21～30、33～40）：经窗口的接口（BackfillAPI）补、暂停、删，
// 看慢慢下的速度（假的随机数、记下要等多久的 sleep）、不同网站互不耽误、重开接着、补完内容.md 指回本地、删掉后指回原地址。
@Suite struct BackfillTests {
    @Test("慢慢下：同一网站一个下完才下下一个，两个之间隔 1～3 秒里随机的，每下 restEvery 个歇 500～800 秒里随机的；补完内容.md、详情、列表都指本地")
    func paced() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let waits = Waits()
        let pace = BackfillPace(restEvery: 2, random: { waits.pick($0) }, sleep: { host, seconds in waits.slept(host, seconds) })
        let agent = try await TestAgent.start(downloadMedia: false, backfillPace: pace)
        defer { agent.stop() }
        let paths = ["/photo/100x100.jpg", "/photo/101x100.jpg", "/photo/102x100.jpg"]
        let tweet = ListFixtures.tweet("100", media: paths.map { ListFixtures.photo(images.url($0), width: 100, height: 100) })
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [tweet]))
        await agent.downloaded()
        #expect(try await put(agent, enabled: true).status == 200)

        images.hold(paths[0])
        let started = try await state(agent, BackfillAPI.start, #"{"images": ["x"], "videos": ["x"]}"#)
        #expect(started.phase == .running && started.done == 0 && started.total == 3)
        try await until { images.requests(paths[0]) == 1 }
        // 防：补下载一口气同时去敲几十个，被 X 当成机器人
        #expect(images.requests(paths[1]) == 0 && images.requests(paths[2]) == 0, "同一网站一次只下一个")
        images.release(paths[0])
        await agent.backfilled()

        #expect(try agent.rows("SELECT name, state FROM files ORDER BY name") == [
            [.text("1.webp"), .text("done")], [.text("2.webp"), .text("done")], [.text("3.webp"), .text("done")],
        ])
        let host = String(images.url("").dropFirst("http://".count))
        // 下完第 1 个隔一下（1～3 秒里取的），第 2 个是第 restEvery 个、歇一次（500～800 秒里取的），第 3 个是最后一个、下完不再白等
        #expect(waits.sleeps == [Waits.Sleep(host: host, seconds: 3600), Waits.Sleep(host: host, seconds: 1_800_000)])
        #expect(waits.ranges == [1...3, 500...800, 1...3])
        let text = try agent.contents(try #require(try agent.items().first?["folder"]?.text))
        #expect(text.contains("](图片/1.webp)") && text.contains("](图片/3.webp)") && !text.contains("127.0.0.1"), "补完 内容.md 指回本地")
        let detail = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await agent.get("\(ItemDetail.path)?id=1").data)
        #expect(detail.root.media.map(\.state) == [.done, .done, .done])
        let listed = try #require(try await agent.get("/v1/items").body["items"].array?.first?["media"].array)
        #expect(listed.allSatisfy { $0["thumb"].string?.hasPrefix("himind://files/thumb/1/") == true })
        let finished = try await state(agent)
        #expect(finished.phase == .idle && finished.missing.isEmpty, "补完了：设置里写「都下好了」")
    }

    @Test("速度规矩就是用户定的那几个数（2026-11-21）：隔 1～3 秒、每 1000 个歇 500～800 秒；约多久按最慢的那个网站估")
    func liveNumbers() {
        let live = BackfillPace.live
        // 防：调试时改小了忘了改回去，补下载一下子去敲几千个
        #expect(live.gap == 1...3 && live.restEvery == 1000 && live.rest == 500...800 && live.backoff == 60...1800)
        // 2500 件：每件平均 2 秒隔＋1 秒下，中间歇两回、每回平均 650 秒；另一个网站 10 件，同时下，不加
        #expect(live.estimate(["pbs.twimg.com": 2500, "video.twimg.com": 10]) == 2500 * 3 + 2 * 650)
        #expect(live.estimate(["pbs.twimg.com": 1000]) == 3000, "正好 1000 个：最后一个下完不用再歇")
    }

    @Test("不同网站各排各的：一个网站连不上，歇一会儿（1 分钟起）再试同一件、不记成没下成，另一个照样下完；暂停了都停下，重开还暂停着")
    func hosts() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let offline = "127.0.0.1:9"
        let waits = Waits()
        let pace = BackfillPace(sleep: { host, seconds in
            waits.slept(host, seconds)
            if host == offline { try await Task.sleep(for: .seconds(3600)) }
        })
        let agent = try await TestAgent.start(downloadMedia: false, backfillPace: pace)
        let tweet = ListFixtures.tweet("100", media: [ListFixtures.photo("http://\(offline)/offline.jpg", width: 100, height: 100),
                                                      ListFixtures.photo(images.url("/photo/300x200.jpg"), width: 300, height: 200)])
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [tweet]))
        await agent.downloaded()
        #expect(try await put(agent, enabled: true).status == 200)
        _ = try await state(agent, BackfillAPI.start, #"{"images": ["x"], "videos": ["x"]}"#)

        // 防：X 在歇的时候别的网站也跟着干等
        try await until { try agent.rows("SELECT state FROM files WHERE name = '2.webp'") == [[.text("done")]] }
        var resting = try await state(agent)
        for _ in Patience() {
            guard resting.phase != .resting else { break }
            try await Task.sleep(for: .milliseconds(25))
            resting = try await state(agent)
        }
        #expect(resting.phase == .resting && resting.restUntil != nil && resting.done == 1 && resting.total == 2)
        // 防：网断一下，补下载就把几千张都记成「没下成」
        #expect(try agent.rows("SELECT state, error FROM files WHERE name = '1.webp'") == [[.text("slow"), .null]])
        #expect(waits.sleeps.filter { $0.host == offline } == [Waits.Sleep(host: offline, seconds: 60)])

        let paused = try await state(agent, BackfillAPI.pause, #"{"paused": true}"#)
        #expect(paused.phase == .paused && paused.done == 1 && paused.total == 2)
        await agent.backfilled()
        agent.stop(keepLibrary: true)

        let again = try await TestAgent.start(library: agent.library, backfillPace: pace)
        defer { again.stop() }
        #expect(try await state(again).phase == .paused, "暂停着的重开也还暂停着")
        #expect(try again.rows("SELECT state FROM files WHERE name = '1.webp'") == [[.text("slow")]])
    }

    @Test("同一件一直回 500：过一会儿再试 3 回还不行就记成没下成、接着下下一件，歇的时间接着翻倍（防：一张坏图把整个网站的补下载卡死）")
    func givesUp() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let waits = Waits()
        let pace = BackfillPace(random: { waits.pick($0) }, sleep: { host, seconds in waits.slept(host, seconds) })
        let agent = try await TestAgent.start(downloadMedia: false, backfillPace: pace)
        defer { agent.stop() }
        let paths = ["/photo/100x100.jpg", "/photo/101x100.jpg"]
        let tweet = ListFixtures.tweet("100", media: paths.map { ListFixtures.photo(images.url($0), width: 100, height: 100) })
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [tweet]))
        await agent.downloaded()
        images.failNext(paths[0], times: 100)
        #expect(try await put(agent, enabled: true).status == 200)
        _ = try await state(agent, BackfillAPI.start, #"{"images": ["x"], "videos": ["x"]}"#)
        await agent.backfilled()

        #expect(images.requests(paths[0]) == 3, "试了 3 回就不再敲")
        #expect(try agent.rows("SELECT name, state, error FROM files ORDER BY name") == [
            [.text("1.webp"), .text("failed"), .text("下载时原网站出错（500）")], [.text("2.webp"), .text("done"), .null],
        ])
        // 歇 1 分钟、2 分钟，第 3 回记成没下成；下一件下好了，没有再歇
        #expect(waits.sleeps.map(\.seconds) == [60, 120, 3600])
    }

    @Test("每下几个歇一次接着数：暂停再接着不从 0 数起（防：一停一开就能连着下几千个不歇）")
    func restCountSurvivesPause() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let waits = Waits()
        // 两件之间隔的那一下一直等着（像是正隔着时点了暂停），歇的马上过去
        let pace = BackfillPace(restEvery: 2, random: { waits.pick($0) }, sleep: { host, seconds in
            waits.slept(host, seconds)
            if seconds == 3600 { try await Task.sleep(for: .seconds(3600)) }
        })
        let agent = try await TestAgent.start(downloadMedia: false, backfillPace: pace)
        defer { agent.stop() }
        let paths = ["/photo/100x100.jpg", "/photo/101x100.jpg", "/photo/102x100.jpg"]
        let tweet = ListFixtures.tweet("100", media: paths.map { ListFixtures.photo(images.url($0), width: 100, height: 100) })
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [tweet]))
        await agent.downloaded()
        #expect(try await put(agent, enabled: true).status == 200)
        _ = try await state(agent, BackfillAPI.start, #"{"images": ["x"], "videos": ["x"]}"#)
        try await until { waits.sleeps.count == 1 }
        #expect(try await state(agent, BackfillAPI.pause, #"{"paused": true}"#).phase == .paused)
        _ = try await state(agent, BackfillAPI.pause, #"{"paused": false}"#)
        await agent.backfilled()
        // 第 1 个下完隔一下（被暂停打断）；接着以后第 2 个是第 restEvery 个：歇一次，再下第 3 个（最后一个，下完不等）
        #expect(waits.sleeps.map(\.seconds) == [3600, 1_800_000])
        #expect(try agent.rows("SELECT DISTINCT state FROM files") == [[.text("done")]])
    }

    @Test("后台重开：上回没补完、没暂停的自己接着补，下好的不重下")
    func resumes() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let paths = ["/photo/100x100.jpg", "/photo/101x100.jpg"]
        // 第一回：下完第一个就一直隔着，像是补到一半被关掉
        let stuck = BackfillPace(random: BackfillPace.hours, sleep: { _, _ in try await Task.sleep(for: .seconds(3600)) })
        let agent = try await TestAgent.start(downloadMedia: false, backfillPace: stuck)
        let tweet = ListFixtures.tweet("100", media: paths.map { ListFixtures.photo(images.url($0), width: 100, height: 100) })
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [tweet]))
        await agent.downloaded()
        #expect(try await put(agent, enabled: true).status == 200)
        _ = try await state(agent, BackfillAPI.start, #"{"images": ["x"], "videos": ["x"]}"#)
        try await until { try agent.rows("SELECT count(*) FROM files WHERE state = 'done'") == [[.integer(1)]] }
        agent.stop(keepLibrary: true)

        let again = try await TestAgent.start(library: agent.library)
        defer { again.stop() }
        try await until { try again.rows("SELECT DISTINCT state FROM files") == [[.text("done")]] }
        await again.backfilled()  // 先记下好了、再改 内容.md：等它停下来才读，忙的机器上差这一步就读到没改的
        #expect(paths.map { images.requests($0) } == [1, 1], "下好的不重下")
        let text = try again.contents(try #require(try again.items().first?["folder"]?.text))
        #expect(text.contains("](图片/1.webp)") && text.contains("](图片/2.webp)"))
    }

    @Test("要补多少：同一张图出现两次只算一件，拿不到的不算，没下的头像算进去；约多大、约多久照慢速估；总开关关着设置里不提")
    func plan() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        let same = ListFixtures.photo(images.url("/photo/100x100.jpg"), width: 100, height: 100)
        let root = ListFixtures.tweet("100", avatar: images.url("/photo/48x48.jpg"),
                                      media: [same, ListFixtures.photo(images.url("/photo/200x100.jpg"), width: 200, height: 100),
                                              ListFixtures.photo(images.url("/missing.jpg"), width: 100, height: 100)])
        let reply = FakeTweets.tweet("101", conversation: "100", replyTo: "100").setting(["legacy", "extended_entities", "media"], .array([same]))
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [root, reply]))
        await agent.downloaded()
        try agent.sql("UPDATE files SET state = 'gone' WHERE url LIKE '%missing.jpg'")
        try agent.sql("UPDATE avatars SET state = 'remote'")  // 像导入进来的：头像只记了地址

        #expect(try await state(agent).missing.isEmpty, "总开关关着：不提还有几张没下；Instagram 默认勾着也不把 X 没下的头像算进来（Instagram这条线第 04 张）")
        let plan = try WindowAPI.decoder.decode(BackfillAPI.Plan.self, from: try await send(agent, BackfillAPI.plan, #"{"images": ["x"], "videos": ["x"]}"#).data)
        // 两张图（重复的那张算一件）＋一个头像；资料库里还没有下好的图，图片按每张约 300 KB、头像约 30 KB 估；同一网站 3 件，每件平均 2 秒隔＋1 秒下
        #expect(plan == BackfillAPI.Plan(images: 3, videos: 0, bytes: 630_000, seconds: 9))
        #expect(try await put(agent, enabled: true).status == 200)
        #expect(try await state(agent).missing == plan)

        let empty = try WindowAPI.decoder.decode(BackfillAPI.Plan.self, from: try await send(agent, BackfillAPI.plan, #"{"images": [], "videos": []}"#).data)
        #expect(empty.isEmpty)
        // 防：网页传错了也照样动资料库
        #expect(try await send(agent, BackfillAPI.plan, #"{"images": ["douyin"], "videos": []}"#).status == 400, "暂不支持下载的来源")
        #expect(try await send(agent, BackfillAPI.start, #"{}"#).status == 400)
        #expect(try await send(agent, BackfillAPI.pause, #"{"paused": "yes"}"#).status == 400)
        #expect(try await agent.send("POST", BackfillAPI.start, body: Data(#"{"images": ["x"], "videos": ["x"]}"#.utf8), origin: "https://x.com").status == 403)
        #expect(try agent.rows("SELECT count(*) FROM files WHERE state = 'slow'") == [[.integer(0)]])
    }

    @Test("补着的时候新存的照样马上下：走原来的快队伍，不排在补下载后面")
    func newSavesStayFast() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let stuck = BackfillPace(random: BackfillPace.hours, sleep: { _, _ in try await Task.sleep(for: .seconds(3600)) })
        let agent = try await TestAgent.start(downloadMedia: false, backfillPace: stuck)
        defer { agent.stop() }
        let old = ListFixtures.tweet("100", media: [ListFixtures.photo(images.url("/photo/100x100.jpg"), width: 100, height: 100),
                                                    ListFixtures.photo(images.url("/photo/101x100.jpg"), width: 101, height: 100)])
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [old]))
        await agent.downloaded()
        #expect(try await put(agent, enabled: true).status == 200)
        _ = try await state(agent, BackfillAPI.start, #"{"images": ["x"], "videos": ["x"]}"#)
        try await until { try agent.rows("SELECT count(*) FROM files WHERE state = 'done'") == [[.integer(1)]] }

        let new = ListFixtures.tweet("200", media: [ListFixtures.photo(images.url("/photo/300x300.jpg"), width: 300, height: 300)])
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "200", [new]))
        await agent.downloaded()
        #expect(try agent.rows("SELECT f.state FROM files f JOIN items i ON i.id = f.item_id WHERE i.source_id = '200'") == [[.text("done")]])
        #expect(try agent.rows("SELECT state FROM files WHERE name = '2.webp' AND item_id = 1") == [[.text("slow")]], "补下载还在隔着")
    }

    @Test("删掉已下载的：先量占多少，删掉文件和缩略图、改回只记原地址，内容.md、详情、列表都指原地址，头像不删；之后还能再补回来")
    func remove() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let photo = images.url("/photo/400x300.jpg")
        let tweet = ListFixtures.tweet("100", avatar: images.url("/photo/48x48.jpg"), media: [ListFixtures.photo(photo, width: 400, height: 300)])
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [tweet]))
        await agent.downloaded()
        let folder = try #require(try agent.items().first?["folder"]?.text)
        let file = agent.library.appending(path: folder).appending(path: "图片/1.webp")
        let avatar = agent.library.appending(path: "收藏/X/.头像/u-tester.webp")
        #expect(FileManager.default.fileExists(atPath: file.path))

        // 收藏（图片）和缓存（缩略图）两段：编的资料库很小，总数里数据库的日志一涨就盖过了腾出的那一点
        let storage = {
            try WindowAPI.decoder.decode(SettingsAPI.Storage.self, from: try await agent.get(SettingsAPI.storage).data).parts
                .filter { ["items", "cache"].contains($0.name) }.reduce(0) { $0 + $1.bytes }
        }
        let before = try await storage()
        let measured = try WindowAPI.decoder.decode(BackfillAPI.Local.self, from: try await send(agent, BackfillAPI.local, #"{"images": ["x"], "videos": ["x"]}"#).data)
        #expect(measured.files == 2 && measured.bytes > 0, "图片和它的缩略图")
        #expect(FileManager.default.fileExists(atPath: file.path), "量一下不删")
        let freed = try WindowAPI.decoder.decode(BackfillAPI.Local.self, from: try await send(agent, BackfillAPI.remove, #"{"images": ["x"], "videos": ["x"]}"#).data)
        #expect(freed == measured, "腾出的和事先说的一样")
        let after = try await storage()
        #expect(after < before, "「已用空间」马上变小：\(before) → \(after)，腾出 \(freed.bytes)")

        #expect(!FileManager.default.fileExists(atPath: file.path))
        #expect(FileManager.default.fileExists(atPath: avatar.path), "头像是固定资源，不删")
        #expect(try agent.rows("SELECT state FROM files") == [[.text("remote")]])
        // 防：文件删了，内容.md、详情、列表还指着本地那张，打开全是破图
        let text = try agent.contents(folder)
        #expect(text.contains("](\(photo))") && !text.contains("图片/1.webp"))
        let detail = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await agent.get("\(ItemDetail.path)?id=1").data)
        #expect(detail.root.media.map(\.state) == [.remote] && detail.root.media.first?.src == photo)
        #expect(try await agent.get("/v1/items").body["items"].array?.first?["media"].array?.first?["thumb"].string == photo)
        let left = try WindowAPI.decoder.decode(BackfillAPI.Local.self, from: try await send(agent, BackfillAPI.local, #"{"images": ["x"], "videos": ["x"]}"#).data)
        #expect(left == BackfillAPI.Local(bytes: 0, files: 0))

        // 删掉的还能再补回来
        _ = try await state(agent, BackfillAPI.start, #"{"images": ["x"], "videos": ["x"]}"#)
        await agent.backfilled()
        #expect(try agent.rows("SELECT state FROM files") == [[.text("done")]])
        #expect(FileManager.default.fileExists(atPath: file.path) && images.requests("/photo/400x300.jpg") == 2)
        #expect(try agent.contents(folder).contains("](图片/1.webp)"))
    }

    // MARK: - 小工具

    /// 记下慢慢下的队伍要随机取的范围、要等的秒数（取多少照 BackfillPace.hours）
    final class Waits: @unchecked Sendable {
        struct Sleep: Equatable { let host: String; let seconds: Double }
        private let lock = NSLock()
        private var asked: [ClosedRange<Double>] = []
        private var waited: [Sleep] = []
        var ranges: [ClosedRange<Double>] { lock.withLock { asked } }
        var sleeps: [Sleep] { lock.withLock { waited } }
        func pick(_ range: ClosedRange<Double>) -> Double { lock.withLock { asked.append(range) }; return BackfillPace.hours(range) }
        func slept(_ host: String, _ seconds: Double) { lock.withLock { waited.append(Sleep(host: host, seconds: seconds)) } }
    }

    func until(_ condition: () throws -> Bool) async throws {
        for _ in Patience() { guard !(try condition()) else { break }; try await Task.sleep(for: .milliseconds(25)) }
        #expect(try condition())
    }

    func put(_ agent: TestAgent, enabled: Bool) async throws -> TestAgent.Reply {
        let body = try JSONValue.object(["media_download": .object(["enabled": .bool(enabled), "images": .array([.string("x")]), "videos": .array([.string("x")])])]).encoded()
        return try await agent.send("PUT", SettingsAPI.settings, body: body, origin: nil)
    }

    func send(_ agent: TestAgent, _ path: String, _ body: String) async throws -> TestAgent.Reply {
        try await agent.send("POST", path, body: Data(body.utf8), origin: nil)
    }

    func state(_ agent: TestAgent, _ path: String? = nil, _ body: String = "") async throws -> BackfillAPI.State {
        let reply = if let path { try await send(agent, path, body) } else { try await agent.get(BackfillAPI.state) }
        #expect(reply.status == 200, "\(reply.body)")
        return try WindowAPI.decoder.decode(BackfillAPI.State.self, from: reply.data)
    }
}
