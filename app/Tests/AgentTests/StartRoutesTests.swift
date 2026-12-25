import Foundation
import Shared
import Testing
@testable import Agent

// 「开始使用」清单（第 1 段第 36 张第二件）：每一件做没做照资料库里本来就记着的算，走真接口在设置里做一件、清单上勾一件；
// 关掉记在资料库里，后台重开还是关着。
@Suite struct StartRoutesTests {
    static func state(_ agent: TestAgent) async throws -> StartAPI.State {
        try WindowAPI.decoder.decode(StartAPI.State.self, from: try await agent.get(StartAPI.path).data)
    }

    static func done(_ agent: TestAgent) async throws -> Set<StartAPI.Key> {
        Set(try await state(agent).items.filter(\.done).map(\.key))
    }

    @Test("七件照顺序列，刚装时都没做；插件来过、iPhone 存进来过、填了 GitHub 用户名、加了 AI 模型、加了备份的地方、旧推文导完了、语义搜索下好开着，各勾上一件") func ticks() async throws {
        let phone = FakePhoneList()
        let work = OldTweetImportTests.work()
        defer {
            try? FileManager.default.removeItem(at: work)
        }
        let models = try FakeModelServer.start()
        defer { models.stop() }
        let agent = try await TestAgent.start(phoneList: phone.list, phoneEvery: .milliseconds(100),
                                              restic: try BackupTests.restic(), semanticSources: models.sources())
        defer { agent.stop() }
        let fresh = try await Self.state(agent)
        #expect(fresh.items.map(\.key) == StartAPI.Key.allCases && fresh.items.allSatisfy { !$0.done } && !fresh.hidden, "\(fresh)")

        // 插件来查一回蓝勾（防：装好插件、存过东西了，清单上还没勾）
        _ = try await agent.post("/v1/collected", .object(["version": .int(PluginProtocol.version), "source": .string("x"), "ids": .array([.string("1")])]))
        #expect(try await Self.done(agent) == [.plugin])

        _ = try await PhoneInboxTests.turn(agent, true)
        phone.put("https://x.com/alice/status/100")
        try await PhoneInboxTests.waitUntil { phone.texts.isEmpty }
        #expect(try await Self.done(agent) == [.plugin, .phone])
        _ = try await PhoneInboxTests.turn(agent, false)
        #expect(try await Self.done(agent) == [.plugin, .phone], "防：做过的事，关掉接收以后又变成没做")

        let model = try await agent.post(AIModelAPI.models, .object(["name": .string("虚构的模型"), "url": .string("https://example.com/v1"),
                                                                       "model": .string("fake-model"), "key": .string("sk-fake")]), origin: nil)
        #expect(model.status == 200, "\(model.body)")
        #expect(try await Self.done(agent) == [.plugin, .phone, .ai])

        _ = try await BackupTests.post(agent, BackupAPI.password, ["password": .string(BackupTests.password)])
        let added = try await BackupTests.addFolder(agent, try BackupTests.temporary("备份"))
        #expect(added.status == 200, "\(added.body)")
        #expect(try await Self.done(agent) == [.plugin, .phone, .ai, .backup])

        let old = try OldTweetImportTests.fixture(work)
        #expect(try await OldTweetImportTests.start(agent, old.url.path).status == 200)
        await agent.agent.importer.finished()
        #expect(try await Self.done(agent) == [.plugin, .phone, .ai, .backup, .oldTweets], "旧推文导完了也勾上")

        _ = try await agent.act(.download)
        _ = try await agent.semanticUntil { $0.state == .ready }
        #expect(try await Self.done(agent) == Set(StartAPI.Key.allCases).subtracting([.github]))
        try await agent.agent.library.setStarFollow(StarFollow(user: "made-up-reader"))
        #expect(try await Self.done(agent) == Set(StartAPI.Key.allCases), "语义搜索下好了（下好自动打开）也勾上")
        _ = try await agent.act(.off)
        #expect(try await !Self.done(agent).contains(.semantic), "防：下好了又关掉，清单上还写「好了」")
    }

    @Test("手机收集：收件箱开着但 iPhone 还没存进来过、Telegram 只填了口令都不算；Telegram 配对好了算") func phone() async throws {
        let agent = try await TestAgent.start(phoneList: FakePhoneList().list, phoneEvery: .milliseconds(100))
        defer { agent.stop() }

        _ = try await PhoneInboxTests.turn(agent, true)
        try await PhoneInboxTests.waitUntil { try await agent.get(PhoneAPI.inbox, origin: nil).body["state"].string == "watching" }
        #expect(try await Self.done(agent).isEmpty, "防：打开了收件箱、iPhone 上的快捷指令还没装，就写「好了」")

        try await agent.agent.library.setTelegram(TelegramSaved(bot: "himind_test_bot", offset: 0))
        #expect(try await Self.done(agent).isEmpty, "防：填了机器人口令、还没在 Telegram 里配对，就写「好了」")

        try await agent.agent.library.setTelegram(TelegramSaved(bot: "himind_test_bot", userID: 42, userName: "someone", offset: 0))
        #expect(try await Self.done(agent) == [.phone])
    }

    @Test("关闭清单：记在资料库里，后台重开还是关着；只给窗口用，写错的拒收") func hides() async throws {
        let first = try await TestAgent.start()
        let hidden = try await first.send("PUT", StartAPI.path, body: Data(#"{"hidden": true}"#.utf8), origin: nil)
        #expect(hidden.status == 200 && hidden.body["hidden"] == .bool(true), "\(hidden.body)")
        #expect(hidden.body["items"].array?.first?["key"].string == "plugin", "回的是整张清单")
        first.stop(keepLibrary: true)

        let again = try await TestAgent.start(library: first.library)
        defer { again.stop() }
        #expect(try await Self.state(again).hidden, "防：关掉了，后台重开又出来")

        #expect(try await again.send("GET", StartAPI.path, origin: "https://x.com").status == 403)
        #expect(try await again.send("POST", StartAPI.path, body: Data(#"{"hidden": true}"#.utf8), origin: nil).status == 405)
        for bad in [#"{"hidden": "yes"}"#, "{}", "不是 JSON"] {
            #expect(try await again.send("PUT", StartAPI.path, body: Data(bad.utf8), origin: nil).status == 400, "\(bad)")
        }
    }

    @Test("三边消息样例：后台写出来的清单和样例一样；网页发的读清单、关闭清单后台读得懂") func samples() async throws {
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Samples/WindowMessages.json")
        let samples = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any] ?? [:]
        let written = try #require(samples["start"])
        let decoded = try WindowAPI.decoder.decode(StartAPI.State.self, from: JSONSerialization.data(withJSONObject: written))
        #expect(decoded.items.map(\.key) == StartAPI.Key.allCases)
        // 防：后台改了字段名（old_tweets 这种），网页读不出哪件做了
        #expect(try JSONSerialization.jsonObject(with: WindowAPI.encoder.encode(decoded)) as? NSDictionary == written as? NSDictionary)

        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let web = try #require(samples["webToShell"] as? [String: [String: Any]])
        let ask = try #require(web["requestStart"]), hide = try #require(web["hideStart"])
        #expect(try await agent.send(ask["method"] as? String ?? "", ask["path"] as? String ?? "", origin: nil).status == 200)
        let hidden = try await agent.send(hide["method"] as? String ?? "", hide["path"] as? String ?? "", body: Data((hide["body"] as? String ?? "").utf8), origin: nil)
        #expect(hidden.status == 200 && hidden.body["hidden"] == .bool(true))
        #expect(WindowAPI.forwarded.contains(StartAPI.path), "防：后台加了路，外框没放行（网页一点就是「外框不转这条路」）")
    }
}
