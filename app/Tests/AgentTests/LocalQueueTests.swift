import Foundation
import Shared
import Testing
@testable import Agent

// 本地处理队列（搜索第 06 张，规格 .scratch/搜索/spec.md 用户故事 5、6、20）：不急的（打开语义搜索以前存的、关着时改过的、导入的旧推文、算不成过的）
// 什么时候算。时钟、这台电脑（多久没人动、插没插电）都是假的，队列不自己每分钟看，检查里叫 tick；向量服务是假的（假向量服务.py），推文全是编的。
// 看的是用户看得到的：设置「本地处理」写的进度、哪几条搜得到（算好了）、先算哪条（假向量服务记下的先后）。
@Suite struct LocalQueueTests {
    typealias T = FakeTweets
    typealias Ready = SemanticSearchTests.Ready

    @Test("打开以前存的、关着时改过的、导入的旧推文都排成不急的：白天不算；点「现在开始」从新到旧算完，进度写对、量出一条几秒，算完了「现在开始」自己清掉")
    func startsNow() async throws {
        let clock = TestClock()
        let ready = try await Ready.start(clock: clock)
        defer { ready.stop() }
        let agent = ready.agent
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100", text: "开着时存的一条讲记忆")]))
        try await help.settled(agent)
        try await agent.act(.off)
        for (id, text) in [("200", "关着时存的第一条讲画画"), ("300", "关着时存的第二条讲跑步")] {
            clock.advance(hours: 1)
            _ = try await agent.post("/v1/collect", T.collect(root: id, [T.tweet(id, text: text)]))
        }
        // 关着时重新抓取了开着时存的那条：多了一条评论，打开以后照新的再算
        _ = try await agent.post("/v1/collect", T.collect("refresh", root: "100", [T.tweet("100", text: "开着时存的一条讲记忆"),
                                                                              T.tweet("101", handle: "bob", text: "@tester 关着时多出来的评论", replyTo: "100")]))
        try await agent.act(.on)
        await agent.agent.localQueue.settled()
        #expect(try await agent.agent.library.semanticLater() == 3, "防：打开以前存的、关着时改过的不进队伍，永远搜不到")
        #expect(try await agent.agent.library.semanticQueued() == 0, "不急的不和新存的抢")

        // 导入旧推文：导进来的排成不急的
        let work = TestTemp.root.appending(path: "himind-queue-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: work) }
        let old = try OldTweetFixture(in: work)
        try old.web(T.tweet("900", handle: "old", text: "导入的旧推文讲做饭"), conversation: "900")
        #expect(try await OldTweetImportTests.start(agent, old.url.path).status == 200)
        await agent.agent.importer.finished()
        #expect(try await agent.agent.library.semanticLater() == 4)
        #expect(try await agent.agent.library.semanticQueued() == 0, "防：导入的一大批马上算，开着电脑就转风扇")

        // 白天 9 点、只在夜里：看一回也不算
        await agent.agent.localQueue.tick()
        try await Task.sleep(for: .milliseconds(300))
        var queue = try await Self.queue(agent)
        #expect(queue.total == 4 && queue.done == 0 && !queue.running && queue.mode == .night && queue.from == "23:00" && queue.to == "08:00" && queue.plug && !queue.slow,
                "\(queue)")
        #expect(queue.perItem == nil)

        // 点「现在开始」：不管时段，从新到旧一条条算完
        queue = try await Self.change(agent, LocalModelAPI.QueueChange(running: true))
        try await help.until { try await agent.agent.library.semanticLater() == 0 }
        try await help.until { try await !Self.queue(agent).running }
        queue = try await Self.queue(agent)
        #expect(queue.done == 4 && queue.total == 4 && (queue.perItem ?? -1) >= 0, "\(queue)")
        // 开着时存的那条正文算过（字一样照用），这回只交出多出来的评论
        let order = try Self.order(ready, among: ["关着时存的第二条讲跑步", "关着时存的第一条讲画画", "关着时多出来的评论", "导入的旧推文讲做饭"])
        #expect(order == ["关着时存的第二条讲跑步", "关着时存的第一条讲画画", "关着时多出来的评论", "导入的旧推文讲做饭"], "按保存时间从新到旧：\(order)")
        #expect(try await help.passages(agent, 1).contains { $0.comment }, "关着时多出来的评论也算进去了")
        #expect(try await !agent.agent.library.storedLocalQueue().startedNow, "防：算完了还记着点过「现在开始」，下回导入不管时段就算")
    }

    @Test("只在夜里：到点了、插着电才算，没插电等插上；点了暂停到下一晚开头再接着；改成「马上」不等夜里")
    func night() async throws {
        let clock = TestClock()
        let machine = TestMachine(clock: clock)
        let ready = try await Ready.start(clock: clock, machine: machine)
        defer { ready.stop() }
        let agent = ready.agent
        let queue = agent.agent.localQueue
        try await Self.later(agent, clock, ["400": "第一条攒到夜里算的", "500": "第二条攒到夜里算的"])
        #expect(try await agent.agent.library.semanticLater() == 2)

        // 23:30（假时钟从 9 点起）：没插电不算
        clock.advance(hours: 14.5)
        machine.set(onPower: false)
        await queue.tick()
        try await Task.sleep(for: .milliseconds(300))
        #expect(try await agent.agent.library.semanticLater() == 2, "防：勾了只在插电时，用电池时也算")
        machine.set(onPower: true)
        await queue.tick()
        try await help.until { try await agent.agent.library.semanticLater() == 0 }

        // 夜里点了暂停：这一晚不算了
        _ = try await Self.change(agent, LocalModelAPI.QueueChange(running: false))
        try await Self.later(agent, clock, ["600": "暂停以后攒的"])
        await queue.tick()
        try await Task.sleep(for: .milliseconds(300))
        #expect(try await agent.agent.library.semanticLater() == 1, "防：点了暂停还接着算")
        // 第二天 9 点过了时段，晚上 23:00 又到点：接着算
        clock.advance(hours: 9.5)
        await queue.tick()
        clock.advance(hours: 14)
        await queue.tick()
        try await help.until { try await agent.agent.library.semanticLater() == 0 }
        #expect(try await !agent.agent.library.storedLocalQueue().paused, "下一晚开头把暂停清掉")

        // 改成「马上」：白天也算；钟点不像钟点的不收
        clock.advance(hours: 10)
        try await Self.later(agent, clock, ["700": "改成马上以后攒的"])
        await queue.tick()
        try await Task.sleep(for: .milliseconds(300))
        #expect(try await agent.agent.library.semanticLater() == 1)
        _ = try await Self.change(agent, LocalModelAPI.QueueChange(mode: .now))
        try await help.until { try await agent.agent.library.semanticLater() == 0 }
        let bad = try await agent.post(LocalModelAPI.queue, .object(["from": .string("23点")]), origin: nil)
        #expect(bad.status == 400 && bad.body["error"].string?.contains("23:00") == true, "\(bad.body)")
        #expect(try await Self.queue(agent).from == "23:00")
    }

    @Test("新存的插在前面：慢速时每条之间歇一下，正算着不急的时候来了新存的，下一条先算它；算不成的排到最后，隔 10 分钟再试；电脑空闲时（10 分钟没人动）才算的照这个等")
    func urgentFirstAndFailures() async throws {
        let clock = TestClock()
        let machine = TestMachine(clock: clock)
        let ready = try await Ready.start(clock: clock, machine: machine, queueSlowPause: .milliseconds(200))
        defer { ready.stop() }
        let agent = ready.agent
        let library = agent.agent.library
        try await Self.later(agent, clock, ["400": "慢慢算的第一条", "500": "慢慢算的第二条", "600": "慢慢算的第三条"])
        // 不急的头一条正算着时让假向量服务先别回（见 工具/全链路检查/假向量服务.py），这会儿存一条新的、等它进了队伍再放：
        // 它一定在头一条算完、歇完以前排上了，下一条就该先算它。原来是等头一条算完、赶在真的 2 秒歇着里存，
        // CI 挤时存晚了，歇完先拿了第二条不急的（待定第 117 张）。所以歇多久都一样，歇 0.2 秒就够
        let hold = ready.model.appending(path: "先别回.txt")
        try Data().write(to: hold)
        _ = try await Self.change(agent, LocalModelAPI.QueueChange(mode: .now, slow: true))
        try await help.until { try ready.embedCalls().contains { $0.texts.contains("慢慢算的第三条") } }
        _ = try await agent.post("/v1/collect", T.collect(root: "800", [T.tweet("800", text: "算着的时候新存的")]))
        try await help.until { try await library.semanticQueued() == 1 }
        try FileManager.default.removeItem(at: hold)
        try await help.until { try await library.semanticLater() == 0 }
        let order = try Self.order(ready, among: ["慢慢算的第三条", "算着的时候新存的", "慢慢算的第二条", "慢慢算的第一条"])
        #expect(order == ["慢慢算的第三条", "算着的时候新存的", "慢慢算的第二条", "慢慢算的第一条"], "防：新存的排在一大批后面，要等一夜才搜得到：\(order)")

        // 向量服务出错：那条排到最后，不一条接一条地撞；10 分钟以后再试，好了就算完
        _ = try await Self.change(agent, LocalModelAPI.QueueChange(mode: .idle, slow: false))
        let broken = ready.model.appending(path: "算不成.txt")
        try Data().write(to: broken)
        try await Self.later(agent, clock, ["900": "旧一点的那条", "1000": "新一点的那条先试没算成"])
        machine.set(idle: 11 * 60)
        await agent.agent.localQueue.tick()
        let model = ready.model
        try await help.until { try LocalModelTests().embedCalls(model).contains { $0.texts.contains("新一点的那条先试没算成") } }
        try await Task.sleep(for: .milliseconds(300))
        let tries = try ready.embedCalls().filter { $0.texts.contains("新一点的那条先试没算成") || $0.texts.contains("旧一点的那条") }
        #expect(tries.count == 1, "防：向量服务坏了还一条接一条地试，把队伍里的都推到最后：\(tries)")
        try FileManager.default.removeItem(at: broken)
        await agent.agent.localQueue.tick()
        try await Task.sleep(for: .milliseconds(300))
        #expect(try await library.semanticLater() == 2, "没到 10 分钟不再试")
        let fixed = try ready.embedCalls().count
        clock.advance(seconds: 11 * 60)
        await agent.agent.localQueue.tick()
        try await help.until { try await library.semanticLater() == 0 }
        let after = try Self.order(ready, among: ["旧一点的那条", "新一点的那条先试没算成"], from: fixed)
        #expect(after == ["旧一点的那条", "新一点的那条先试没算成"], "算不成过的排到最后：\(after)")
        // 有人在用电脑：空闲时才算的不算
        machine.set(idle: 0)
        try await Self.later(agent, clock, ["1100": "有人在用时攒的"])
        await agent.agent.localQueue.tick()
        try await Task.sleep(for: .milliseconds(300))
        #expect(try await library.semanticLater() == 1)
    }

    @Test("一条收藏「现在处理」：白天也马上算；没打开语义搜索时不行；带 Origin 的不收；三边消息样例的请求读得懂")
    func processNow() async throws {
        let clock = TestClock()
        let ready = try await Ready.start(clock: clock)
        defer { ready.stop() }
        let agent = ready.agent
        try await Self.later(agent, clock, ["400": "白天点了现在处理的", "500": "没点的那条"])
        let reply = try await agent.post(LocalModelAPI.process, .object(["ids": .array([.int(1)])]), origin: nil)
        #expect(reply.status == 200 && reply.body["queued"].int == 1, "\(reply.body)")
        try await help.settled(agent)
        #expect(try await help.passages(agent, 1).map(\.text) == ["白天点了现在处理的"])
        let untouched = try await help.passages(agent, 2).isEmpty
        let waiting = try await agent.agent.library.semanticLater()
        #expect(untouched && waiting == 1, "没点的那条照旧等夜里")
        #expect(try await agent.post(LocalModelAPI.process, .object(["ids": .array([.int(1)])]), origin: TestAgent.pluginOrigin).status == 403)
        #expect(try await agent.post(LocalModelAPI.process, .object(["ids": .array([])]), origin: nil).status == 400)

        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Samples/WindowMessages.json")
        let samples = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any] ?? [:]
        let web = try #require(samples["webToShell"] as? [String: [String: Any]])
        for name in ["startLocalQueue", "processNow"] {
            let sample = try #require(web[name])
            let sent = try await agent.send(sample["method"] as! String, sample["path"] as! String, body: Data((sample["body"] as! String).utf8), origin: nil)
            #expect(sent.status == 200, "\(name)：\(sent.body)")
        }
        let processed = try #require(samples["processed"])
        let decoded = try WindowAPI.decoder.decode(LocalModelAPI.Processed.self, from: JSONSerialization.data(withJSONObject: processed))
        #expect(try JSONSerialization.jsonObject(with: WindowAPI.encoder.encode(decoded)) as? NSDictionary == processed as? NSDictionary)

        try await agent.act(.off)
        #expect(try await agent.post(LocalModelAPI.process, .object(["ids": .array([.int(2)])]), origin: nil).status == 409, "防：关着时点了说排上了，其实不会算")
    }

    @Test("点「立即开始」：还有要算的，回话里就是正在处理、电脑不睡；都算完了再点，不说在处理（防：什么都没做却弹「已开始处理」）")
    func startAnswer() async throws {
        let clock = TestClock()
        let ready = try await Ready.start(clock: clock)
        defer { ready.stop() }
        let agent = ready.agent
        let slow = ready.model.appending(path: "算慢点.txt")
        try Data("1".utf8).write(to: slow)
        try await Self.later(agent, clock, ["400": "点了立即开始才算的"])
        #expect(try await !Self.queue(agent).running, "白天不算")
        let started = try await Self.change(agent, LocalModelAPI.QueueChange(running: true))
        #expect(started.running && started.awake && !started.finishing, "回话里就得是在处理，不等下一回来问：\(started)")
        try await help.until { try await Self.queue(agent).done == 1 }
        try await help.until { try await !Self.queue(agent).running }
        #expect(try await !Self.queue(agent).awake)
        try FileManager.default.removeItem(at: slow)

        let again = try await Self.change(agent, LocalModelAPI.QueueChange(running: true))
        #expect(again.done == 1 && again.total == 1 && !again.running && !again.awake, "\(again)")
        try await help.until { try await !agent.agent.library.storedLocalQueue().startedNow }
    }

    @Test("新存的在算：写着正在处理（电脑照常睡）；点「暂停」：手上那条算完就停，这一批还没算的留到不急的，之后新存的照旧马上算")
    func pauseUrgent() async throws {
        let clock = TestClock()
        let ready = try await Ready.start(clock: clock)
        defer { ready.stop() }
        let agent = ready.agent
        let library = agent.agent.library
        // 第一条算着时让假向量服务先别回，点完「暂停」再放（待定第 136 张）：原来靠「算一条要 2 秒」卡住第一条，
        // CI 挤时从看到它在算到暂停落下超过 2 秒，第二条也接着算了
        let hold = ready.model.appending(path: "先别回.txt")
        try Data().write(to: hold)
        for (id, text) in [("400", "新存的第一条"), ("500", "新存的第二条")] {
            clock.advance(seconds: 60)
            _ = try await agent.post("/v1/collect", T.collect(root: id, [T.tweet(id, text: text)]))
        }
        try await help.until { try ready.embedCalls().contains { $0.texts.contains("新存的第一条") } }
        let computing = try await Self.queue(agent)
        #expect(computing.running && !computing.awake && !computing.finishing, "防：新存的正在算，按钮却写「立即开始」：\(computing)")

        let paused = try await Self.change(agent, LocalModelAPI.QueueChange(running: false))
        #expect(!paused.running && paused.finishing, "点了暂停按钮马上变，手上那条还没算完照实说：\(paused)")
        try FileManager.default.removeItem(at: hold)
        try await help.until { try await !Self.queue(agent).finishing }
        let stopped = try await Self.queue(agent)
        #expect(stopped.done == 1 && stopped.total == 2 && !stopped.running, "防：点了暂停，新存的还一条接一条地算：\(stopped)")
        #expect(try await library.semanticLater() == 1)

        clock.advance(seconds: 60)
        _ = try await agent.post("/v1/collect", T.collect(root: "600", [T.tweet("600", text: "暂停以后新存的")]))
        try await help.settled(agent)
        #expect(try await help.passages(agent, 3).map(\.text) == ["暂停以后新存的"], "防：暂停以后新存的搜不到")
        #expect(try await library.semanticLater() == 1, "留着的那条等下一个时段")

        // 再点「立即开始」：留着的接着算
        _ = try await Self.change(agent, LocalModelAPI.QueueChange(running: true))
        try await help.until { try await library.semanticLater() == 0 }
    }

    @Test("时段：夜里跨过半夜、开头那一分钟算、结尾那一分钟不算；两个钟点一样是整天；钟点不像钟点的认不出")
    func window() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        func at(_ hour: Int, _ minute: Int) -> BackupSchedule.Machine {
            .init(now: calendar.date(from: DateComponents(year: 2026, month: 11, day: 10, hour: hour, minute: minute))!, idle: 0, onPower: true)
        }
        let night = LocalQueue.Stored()
        #expect(LocalQueue.open(night, at(23, 0), calendar) && LocalQueue.open(night, at(3, 0), calendar) && LocalQueue.open(night, at(7, 59), calendar))
        #expect(!LocalQueue.open(night, at(8, 0), calendar) && !LocalQueue.open(night, at(22, 59), calendar))
        var day = LocalQueue.Stored()
        (day.from, day.to) = ("12:00", "14:00")
        #expect(LocalQueue.open(day, at(12, 0), calendar) && !LocalQueue.open(day, at(14, 0), calendar) && !LocalQueue.open(day, at(3, 0), calendar))
        (day.from, day.to) = ("09:00", "09:00")
        #expect(LocalQueue.open(day, at(3, 0), calendar))
        #expect(LocalQueue.minutes("23:00") == 1380 && LocalQueue.minutes("24:00") == nil && LocalQueue.minutes("9:00") == nil && LocalQueue.minutes("23点") == nil)
    }

    // MARK: - 小工具

    let help = SemanticSearchTests()

    static func queue(_ agent: TestAgent) async throws -> LocalModelAPI.Queue {
        let reply = try await agent.get(LocalModelAPI.state)
        guard reply.status == 200 else { throw RawHTTP.Failure(description: "本地处理回了 \(reply.status)：\(reply.body)") }
        return try #require(try WindowAPI.decoder.decode(LocalModelAPI.State.self, from: reply.data).queue)
    }

    static func change(_ agent: TestAgent, _ change: LocalModelAPI.QueueChange) async throws -> LocalModelAPI.Queue {
        let reply = try await agent.send("POST", LocalModelAPI.queue, body: try JSONEncoder().encode(change), origin: nil)
        guard reply.status == 200 else { throw RawHTTP.Failure(description: "改本地处理回了 \(reply.status)：\(reply.body)") }
        return try #require(try WindowAPI.decoder.decode(LocalModelAPI.State.self, from: reply.data).queue)
    }

    /// 存几条不急的：关着语义搜索时存（不排），再打开（补队伍时排成不急的）
    static func later(_ agent: TestAgent, _ clock: TestClock, _ tweets: KeyValuePairs<String, String>) async throws {
        try await agent.act(.off)
        for (id, text) in tweets {
            clock.advance(seconds: 60)
            _ = try await agent.post("/v1/collect", T.collect(root: id, [T.tweet(id, text: text)]))
        }
        try await agent.act(.on)
        await agent.agent.localQueue.settled()
    }

    /// 这几句先后交给向量服务的次序（从第 from 回算起，每句只看头一回）
    static func order(_ ready: Ready, among texts: [String], from: Int = 0) throws -> [String] {
        var order: [String] = []
        for call in try ready.embedCalls().dropFirst(from) where call.instruction == nil {
            for text in call.texts where texts.contains(text) && !order.contains(text) { order.append(text) }
        }
        return order
    }
}
