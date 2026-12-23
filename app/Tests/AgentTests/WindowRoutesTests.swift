import Foundation
import Shared
import Testing
@testable import Agent

// 窗口用的接口（第 1 段第 05 张工单，Shared 的 WindowAPI）：列表、推送。从本地接口喂收件请求，再像外框那样来要。
@Suite struct WindowRoutesTests {
    typealias T = FakeTweets

    @Test("列表：最近存的在前，作者、正文、时间都在") func recentFirst() async throws {
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100", text: "先存的这条")]))
        clock.advance(days: 1)
        _ = try await agent.post("/v1/collect", T.collect(root: "200", [T.tweet("200", handle: "alice", text: "后存的这条")]))

        let reply = try await agent.get("/v1/items")
        #expect(reply.status == 200)
        let items = reply.body["items"].array ?? []
        #expect(items.map { $0["lead"].string } == ["后存的这条", "先存的这条"])
        #expect(items.first?["author_handle"].string == "alice")
        #expect(items.first?["url"].string == "https://x.com/alice/status/200")
        #expect(items.first?["source"].string == "x")
        #expect(items.last?["saved_at"].string == "2026-11-10T01:00:00Z")
        #expect(try await agent.get("/v1/items?limit=1").body["items"].array?.count == 1)
    }

    @Test("重新抓取后列表里的正文跟着变") func leadFollowsRefresh() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100", text: "首页上截断的开头…")]))
        _ = try await agent.post("/v1/collect", T.collect("refresh", root: "100", [T.tweet("100", text: "进详情页才有的全文")]))
        #expect(try await agent.get("/v1/items").body["items"].array?.first?["lead"].string == "进详情页才有的全文")
    }

    @Test("只给窗口：插件、网页来要都拒收，写错的参数说清楚") func onlyForTheWindow() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        // 防：插件（或冒充插件的网页脚本）读到用户存过的全部内容
        #expect(try await agent.get("/v1/items", origin: TestAgent.pluginOrigin).status == 403)
        #expect(try await agent.get("/v1/events", origin: TestAgent.pluginOrigin).status == 403)
        #expect(try await agent.get("/v1/items", origin: "https://evil.example").status == 403)
        #expect(try await agent.send("POST", "/v1/items", origin: nil).status == 405)
        for bad in ["limit=0", "limit=abc", "limit=3001"] {
            let reply = try await agent.get("/v1/items?\(bad)")
            #expect(reply.status == 400, "\(bad)")
            #expect(reply.body["error"].string == "limit 要 1～3000 的整数")
        }
        #expect(try await agent.get("/v1/items/lookup?ids=1", origin: TestAgent.pluginOrigin).status == 403)
        #expect(try await agent.get("/v1/items/counts", origin: TestAgent.pluginOrigin).status == 403)
        #expect(try await agent.get("/v1/events?after=-1").status == 400)
        // 窗口的路不许拿来收件：收件那条只认插件的
        #expect(try await agent.get("/v1/collect").status == 405)
    }

    @Test("推送：第一次来先拿到编号；等着的时候存了一条，马上拿到是哪条") func pushesNewItems() async throws {
        let agent = try await TestAgent.start(eventsHold: .seconds(10))
        defer { agent.stop() }
        let first = try await agent.get("/v1/events")
        #expect(first.body["changed"] == .null)  // 没有上次的编号：全部重取
        let instance = try #require(first.body["instance"].string)
        let seq = try #require(first.body["seq"].int)

        let started = ContinuousClock.now
        async let waiting = agent.get("/v1/events?after=\(seq)&instance=\(instance)")
        try await Task.sleep(for: .milliseconds(200))
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100")]))
        let reply = try await waiting
        #expect(reply.body["changed"] == .array([.int(1)]))
        #expect(reply.body["seq"].int == seq + 1)
        #expect(ContinuousClock.now - started < .seconds(5))  // 防：等到时间到了才回（推送 10 秒才到）
    }

    @Test("推送：没人来要时攒着，下次一起给；重新抓取也算，同一条只给一次") func collectsChangesWhileAway() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let first = try await agent.get("/v1/events")
        let instance = first.body["instance"].string ?? "", seq = first.body["seq"].int ?? 0
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100")]))
        _ = try await agent.post("/v1/collect", T.collect(root: "200", [T.tweet("200")]))
        _ = try await agent.post("/v1/collect", T.collect("refresh", root: "100", [T.tweet("100")]))
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100")]))  // 已存过：没变，不算

        let reply = try await agent.get("/v1/events?after=\(seq)&instance=\(instance)")
        #expect(reply.body["changed"] == .array([.int(1), .int(2)]))
        #expect(reply.body["seq"].int == seq + 3)
    }

    @Test("推送：没有新东西，等一会儿回一个空的；后台重启过，窗口知道要全部重取") func emptyAfterWaitAndResetAfterRestart() async throws {
        let agent = try await TestAgent.start()
        let first = try await agent.get("/v1/events")
        let instance = first.body["instance"].string ?? "", seq = first.body["seq"].int ?? 0
        let quiet = try await agent.get("/v1/events?after=\(seq)&instance=\(instance)")
        #expect(quiet.body["changed"] == .array([]))
        #expect(quiet.body["seq"].int == seq)

        agent.stop(keepLibrary: true)
        let again = try await TestAgent.start(library: agent.library)
        defer { again.stop() }
        // 防：后台重启后从 0 数起，窗口拿旧的号来问，漏掉重启期间存的
        let reply = try await again.get("/v1/events?after=\(seq)&instance=\(instance)")
        #expect(reply.body["changed"] == .null)
        #expect(reply.body["instance"].string != instance)
    }

    @Test("推送：太久没来问，记不全了就让窗口全部重取") func tooOldMeansReset() async {
        let feed = ChangeFeed()
        feed.record(Array(1...Int64(ChangeFeed.kept + 10)))
        let stale = await feed.next(after: 5, instance: feed.instance, hold: .zero)
        #expect(stale.changed == nil)
        let recent = await feed.next(after: ChangeFeed.kept + 8, instance: feed.instance, hold: .zero)
        #expect(recent.changed == [Int64(ChangeFeed.kept + 9), Int64(ChangeFeed.kept + 10)])
    }

    @Test("收件核对：无关变化不拦写入，目标变化或记录过期时拦住旧结果") func collectionChanges() {
        let feed = ChangeFeed()
        let start = feed.sequence
        feed.record([7])
        #expect(!feed.hasChanges(to: [42], since: start))
        feed.record([42])
        #expect(feed.hasChanges(to: [42], since: start))
        feed.record(Array(repeating: 7, count: ChangeFeed.kept + 1))
        #expect(feed.hasChanges(to: [42], since: start))  // 42 的变化已滚出记录，不能据此误判没改过
        #expect(!feed.hasChanges(to: [], since: start))  // 没有旧收藏会被覆盖，新收件仍可进入
    }

    @Test("收件核对：只标了已读、星标的不拦写入，窗口照样收到这一条变了") func marksDoNotBlockCollection() async {
        let feed = ChangeFeed()
        let start = feed.sequence
        // 防：用户打开一条只有链接的（0.7 秒算读过），后台补全时以为它被改过，补到的推文白白丢掉
        feed.record([42], content: false)
        #expect(!feed.hasChanges(to: [42], since: start))
        #expect(await feed.next(after: start, instance: feed.instance, hold: .zero).changed == [42])
        feed.record([42])
        #expect(feed.hasChanges(to: [42], since: start))
    }

    @Test("推送：等的时间极短也照样回，不卡住", .timeLimit(.minutes(1))) func zeroHoldNeverHangs() async {
        let feed = ChangeFeed()
        let first = await feed.next(after: 0, instance: nil, hold: .zero)
        // 防：计时比排队先到，这一回就一直等到下一条新东西，窗口 30 秒后当成后台没开
        for _ in 0..<500 {
            let quiet = await feed.next(after: first.seq, instance: first.instance, hold: .zero)
            #expect(quiet.changed == [])
        }
    }

    @Test("等推送的时间比一个连接最多开着的时间短") func holdFitsInConnection() {
        // 防：有人把等推送调长，回话还没发出去连接就被后台断开，窗口一直当成后台没开
        #expect(WindowAPI.holdSeconds + 5 <= HTTPServer.idleSeconds)
    }
}
