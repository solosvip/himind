import Foundation
import Shared
import Testing
@testable import Agent

// 导入旧推文数据库（第 1 段第 35 张工单）：只用编的旧库（OldTweetFixture，照用户旧库的结构，内容全是虚构的）。
// 看的是用户看得到的：导进来几条、文件夹和 内容.md 和插件存的一样、收藏时间照旧库、旧库文件一个字节不变、停了接着导不漏不重复。
@Suite struct OldTweetImportTests {
    typealias T = FakeTweets
    typealias F = OldTweetFixture

    /// 在导入的那个对话里，第一条的保存时间（旧库 fetched_at 的前 19 位）
    static let firstFetched = "2025-11-03T12:34:56.123456Z"

    static func work() -> URL {
        TestTemp.root.appending(path: "himind-old-tweets-\(UUID().uuidString)", directoryHint: .isDirectory)
    }

    /// 对话 1000：第一条带两张图、作者接着发一条、别人评论一条（X 网页原始数据）
    static let conversationA = [
        T.tweet("1000", handle: "alice", text: "虚构的推文串开头", media: .photos(2)),
        T.tweet("1001", handle: "alice", text: "@alice 虚构的第二条", conversation: "1000", replyTo: "1000"),
        T.tweet("1002", handle: "bob", text: "@alice 虚构的评论", conversation: "1000", replyTo: "1000"),
    ]

    /// 七个对话，各是一种情形；7000 先在 himind 里存过
    static func fixture(_ folder: URL) throws -> F {
        let old = try F(in: folder)
        try old.web(conversationA[0], conversation: "1000", fetched: firstFetched)
        try old.web(conversationA[1], conversation: "1000", fetched: "2025-11-03T13:00:00.000001Z")
        try old.web(conversationA[2], conversation: "1000", fetched: "2025-11-03T14:00:00.000001Z")
        let quoted = F.apiTweet("1500", handle: "zed", text: "虚构的被引用推文")
        try old.twitterAPI(F.apiTweet("2000", handle: "carol", text: "虚构的 twitterapi 推文 https://t.co/l2000", photo: true,
                                      link: ("https://t.co/l2000", "https://example.com/b"), quote: quoted))
        try old.twitterAPI(F.apiTweet("2001", handle: "dave", text: "@carol 虚构回复", conversation: "2000", replyTo: "2000"))
        try old.article(F.apiTweet("3000", handle: "frank", text: "https://t.co/a3000"), title: "虚构长文标题")
        // 第一条不在旧库里，只有一条回复
        try old.web(T.tweet("4005", handle: "erin", text: "@someone 虚构的回复", conversation: "4000", replyTo: "4000"), conversation: "4000")
        // conversation_id 空着
        try old.web(T.tweet("5000", handle: "gina", text: "虚构的孤单推文"), conversation: nil)
        try old.raw(id: "6000", conversation: "6000", text: "不是 JSON")
        try old.web(T.tweet("7000", handle: "hank", text: "虚构的已存推文"), conversation: "7000")
        return old
    }

    static func state(_ agent: TestAgent) async throws -> ImportAPI.State {
        try WindowAPI.decoder.decode(ImportAPI.State.self, from: try await agent.get(ImportAPI.state).data)
    }

    static func start(_ agent: TestAgent, _ path: String) async throws -> TestAgent.Reply {
        try await agent.post(ImportAPI.start, .object(["path": .string(path)]), origin: nil)
    }

    static func item(_ agent: TestAgent, _ sourceId: String) throws -> [String: SQLite.Value] {
        try #require(try agent.items().first { $0["source_id"]?.text == sourceId }, "没有 \(sourceId) 这一条")
    }

    @Test("编的旧库导进来：一个对话一条，收藏时间照旧库，himind 里有的不动，旧库文件一个字节不变") func importsFixture() async throws {
        let work = Self.work()
        defer { try? FileManager.default.removeItem(at: work) }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let old = try Self.fixture(work)
        _ = try await agent.post("/v1/collect", T.collect(root: "7000", [T.tweet("7000", handle: "hank", text: "虚构的已存推文")]))
        try agent.sql("UPDATE items SET trashed_at = '2026-11-10T01:00:00.000Z' WHERE source_id = '7000'")
        let before = try F.checksum(old.url)

        let started = try await Self.start(agent, old.url.path)
        #expect(started.status == 200, "\(started.body)")
        await agent.agent.importer.finished()
        let state = try await Self.state(agent)
        #expect(state == ImportAPI.State(phase: .done, path: old.url.path, done: 7, total: 7, added: 5, existing: 1, unreadable: 1))
        #expect(try F.checksum(old.url) == before, "旧库文件被改了")

        #expect(try agent.items().count == 6)
        let thread = try Self.item(agent, "1000")
        #expect(thread["saved_at"]?.text == "2025-11-03T12:34:56.000Z", "收藏时间是这个对话最早抓到的那一刻")
        let folder = try #require(thread["folder"]?.text)
        #expect(try agent.tweetIds(folder) == ["1000", "1001", "1002"])
        #expect(try agent.rows("SELECT count(*) FROM files f JOIN items i ON i.id = f.item_id WHERE i.source_id = '1000'")[0][0].integer == 2)

        let api = try Self.item(agent, "2000")
        let text = try agent.contents(try #require(api["folder"]?.text))
        #expect(text.contains("https://example.com/b") && !text.contains("https://t.co/l2000"), "短链换回原链接")
        #expect(text.contains("虚构的被引用推文"), "引用的推文也读出来了")
        #expect(text.contains("虚构回复") && !text.contains("@carol 虚构回复"), "回复开头的 @某某 去掉了")
        #expect(try agent.rows("SELECT f.url FROM files f JOIN items i ON i.id = f.item_id WHERE i.source_id = '2000' AND f.kind = 'image'")
            .map { $0[0].text } == ["https://pbs.twimg.com/media/fake-2000.jpg?name=orig"])
        // 媒体下载第 01 张：导入时什么都不下，图片只记原地址、内容.md 写原地址，头像也先不下（防：一导几万条，一下子去 X 下几万张图）；
        // 第 02 张：导完以后头像排进慢慢下（同一网站隔 1～3 秒一个），图片照旧只记地址、等用户自己点补
        #expect(text.contains("](https://pbs.twimg.com/media/fake-2000.jpg?name=orig)"))
        #expect(try agent.rows("SELECT DISTINCT state FROM files") == [[.text("remote")]])
        #expect(try agent.rows("SELECT DISTINCT state FROM avatars") == [[.text("slow")]])
        // 设置里那一行照它写「几个里下了几个」（防：导完补头像时一直写 0 / N、进度条不动）
        let avatars = try #require(try agent.rows("SELECT count(*) FROM avatars")[0][0].integer)
        let backfill = try WindowAPI.decoder.decode(BackfillAPI.State.self, from: try await agent.get(BackfillAPI.state).data)
        #expect(backfill.total == Int(avatars) && backfill.phase != .idle)
        #expect(try await agent.agent.library.pendingDownloads(limit: 10, skipping: []).isEmpty, "下载队伍是空的")
        #expect(!FileManager.default.fileExists(atPath: agent.library.appending(path: "收藏/X/.头像").path))

        #expect(try Self.item(agent, "3000")["author_handle"]?.text == "frank")
        #expect(try agent.rows("SELECT lead FROM items WHERE source_id = '3000'")[0][0].text == "虚构长文标题", "长文用标题")
        #expect(try Self.item(agent, "4005")["author_handle"]?.text == "erin", "第一条不在旧库里：记在读得到的最早那条名下")
        #expect(try Self.item(agent, "5000")["author_handle"]?.text == "gina")
        let kept = try Self.item(agent, "7000")
        #expect(kept["saved_at"]?.text == CoreDatabase.timestamp(TestAgent.now), "himind 里本来有的不动")
        #expect(try agent.rows("SELECT trashed_at IS NOT NULL FROM items WHERE source_id = '7000'")[0][0].integer == 1, "在废纸篓里的不放回来")
    }

    @Test("导进来的文件夹名和 内容.md，和插件在同一时刻存同一个对话一模一样；旧库路径里有空格、中文、# ? % 也打得开") func sameAsPlugin() async throws {
        let work = Self.work()
        defer { try? FileManager.default.removeItem(at: work) }
        let imported = try await TestAgent.start()
        defer { imported.stop() }
        // 路径里有空格、中文和 # ? %：只读打开时要转义，不然 SQLite 把后面当成参数（防：放在「旧 服务」这种文件夹里就打不开）
        let old = try F(in: work.appending(path: "旧 服务 #1 ?%", directoryHint: .isDirectory))
        for (tweet, fetched) in zip(Self.conversationA, [Self.firstFetched, "2025-11-03T13:00:00Z", "2025-11-03T14:00:00Z"]) {
            try old.web(tweet, conversation: "1000", fetched: fetched)
        }
        #expect(try await Self.start(imported, old.url.path).status == 200)
        await imported.agent.importer.finished()
        #expect(try await Self.state(imported).added == 1)

        let clock = TestClock()
        clock.advance(seconds: try Date.ISO8601FormatStyle().parse("2025-11-03T12:34:56Z").timeIntervalSince(TestAgent.now))
        let plugin = try await TestAgent.start(clock: clock, downloadMedia: false)  // 导入时不下图（媒体下载第 01 张）：和不下载时插件存的一样
        defer { plugin.stop() }
        _ = try await plugin.post("/v1/collect", T.collect(root: "1000", Self.conversationA))

        let left = try #require(try Self.item(imported, "1000")["folder"]?.text)
        let right = try #require(try Self.item(plugin, "1000")["folder"]?.text)
        #expect(left == right)
        #expect(try imported.contents(left) == plugin.contents(right))
    }

    /// 导到第 2 个对话时把它停掉（和后台被关掉一样）
    final class Stopper: @unchecked Sendable {
        var importer: OldTweetImporter?
    }

    @Test("导到一半后台被关掉，重开接着导：不漏不重复") func resumesAfterStop() async throws {
        let work = Self.work()
        defer { try? FileManager.default.removeItem(at: work) }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let old = try F(in: work)
        for n in 1...7 { try old.web(T.tweet("\(n)00", handle: "user\(n)"), conversation: "\(n)00") }

        let stopper = Stopper()
        let first = OldTweetImporter(library: agent.agent.library, downloads: agent.agent.downloads, slow: agent.agent.slow, batch: 2) { state in
            if state.done >= 2 { await stopper.importer?.stop() }
        }
        stopper.importer = first
        _ = try await first.start(path: old.url.path)
        await first.finished()
        let stopped = try await first.state()
        #expect(stopped.phase == .running && stopped.done == 2 && stopped.added == 2)
        #expect(try agent.items().count == 2)

        // 重开以后的那个：从核心库里记着的地方接着
        let second = OldTweetImporter(library: agent.agent.library, downloads: agent.agent.downloads, slow: agent.agent.slow, batch: 2)
        await second.resume()
        await second.finished()
        #expect(try await second.state() == ImportAPI.State(phase: .done, path: old.url.path, done: 7, total: 7, added: 7))
        let ids = try agent.items().compactMap { $0["source_id"]?.text }
        #expect(ids.sorted() == (1...7).map { "\($0)00" })
    }

    @Test("暂停在这一批导完处停下，接着从停下的地方导") func pausesAndContinues() async throws {
        let work = Self.work()
        defer { try? FileManager.default.removeItem(at: work) }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let old = try F(in: work)
        for n in 1...5 { try old.web(T.tweet("\(n)00", handle: "user\(n)"), conversation: "\(n)00") }

        let stopper = Stopper()
        let importer = OldTweetImporter(library: agent.agent.library, downloads: agent.agent.downloads, slow: agent.agent.slow, batch: 1) { state in
            if state.done == 1 { _ = try? await stopper.importer?.setPaused(true) }
        }
        stopper.importer = importer
        _ = try await importer.start(path: old.url.path)
        await importer.finished()
        let paused = try await importer.state()
        #expect(paused.paused && paused.done == 1 && paused.phase == .running, "暂停后：\(paused)")
        // 拆开（待定第 01 张：这一句偶发没过、只印 not evaluated）：先读出来，读不出来报那个错，条数不对印出是哪几条
        let saved = try agent.items()
        #expect(saved.count == 1, "暂停后核心库里有 \(saved.count) 条：\(saved.compactMap { $0["source_id"]?.text })")

        _ = try await importer.setPaused(false)
        await importer.finished()
        #expect(try await importer.state() == ImportAPI.State(phase: .done, path: old.url.path, done: 5, total: 5, added: 5))
    }

    @Test("导完再点一次只导旧库后来新添的；记着的进度没了从头再导，一条也不多") func importsAgainWithoutDuplicates() async throws {
        let work = Self.work()
        defer { try? FileManager.default.removeItem(at: work) }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let old = try F(in: work)
        for n in 1...3 { try old.web(T.tweet("\(n)00", handle: "user\(n)"), conversation: "\(n)00") }
        _ = try await Self.start(agent, old.url.path)
        await agent.agent.importer.finished()
        #expect(try await Self.state(agent).added == 3)

        // 旧服务后来又存了一条
        try old.web(T.tweet("900", handle: "late"), conversation: "900")
        #expect(try await Self.start(agent, old.url.path).status == 200)
        await agent.agent.importer.finished()
        #expect(try await Self.state(agent) == ImportAPI.State(phase: .done, path: old.url.path, done: 4, total: 4, added: 4))

        // 换一个没有记着进度的（比如进度那一行没了）：从头导，导过的都算本来就有
        try agent.sql("DELETE FROM settings WHERE key = 'old_tweets_import'")
        let fresh = OldTweetImporter(library: agent.agent.library, downloads: agent.agent.downloads, slow: agent.agent.slow)
        _ = try await fresh.start(path: old.url.path)
        await fresh.finished()
        #expect(try await fresh.state() == ImportAPI.State(phase: .done, path: old.url.path, done: 4, total: 4, existing: 4))
        #expect(try agent.items().count == 4)
    }

    @Test("选的不是旧推文数据库：说为什么，什么都不导") func rejectsOtherFiles() async throws {
        let work = Self.work()
        defer { try? FileManager.default.removeItem(at: work) }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        let note = work.appending(path: "笔记.txt")
        try Data("虚构的笔记".utf8).write(to: note)
        let cases: [(String, String)] = [
            (work.appending(path: "没有这个.db").path, "无法读取文件"),
            (note.path, "不是 SQLite 数据库"),
            (agent.library.appending(path: "数据库/核心库.sqlite").path, "不是旧推文数据库"),
            ("twitter.db", "完整路径"),
        ]
        for (path, reason) in cases {
            let reply = try await Self.start(agent, path)
            #expect(reply.status == 400)
            #expect(reply.body["error"].string?.contains(reason) == true, "\(path)：\(reply.body)")
        }
        #expect(try await Self.state(agent) == ImportAPI.State(phase: .idle))
        #expect(try await agent.post(ImportAPI.pause, .object(["paused": .bool(true)]), origin: nil).status == 409)
        #expect(try await agent.post(ImportAPI.pause, .object(["paused": .string("yes")]), origin: nil).status == 400)
        #expect(try await agent.get(ImportAPI.state, origin: TestAgent.pluginOrigin).status == 403, "插件读不到")
        #expect(try agent.items().isEmpty)
    }
}
