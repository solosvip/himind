import Foundation
import Shared
import Synchronization
import Testing
@testable import Agent

/// 问模型一时不通，自己再问（待定第 300 张，AskAgain）：哪些再问、隔多久，同一家说太频繁时别的一起等，排着队的活让着点。
/// 接口是本机的（Scripted），一回回照写好的回；等的时间都调短了。
@Suite struct AskAgainTests {
    typealias Failure = AIClient.Failure

    /// 本机的假接口：第几回来问就回第几样，写完了的一直回最后一样
    final class Scripted: Sendable {
        private let server: HTTPServer
        private let count: Counter

        private final class Counter: Sendable {
            let asked = Mutex(0)
        }

        init(_ replies: [Response]) throws {
            let count = Counter()
            self.count = count
            server = try HTTPServer(port: 0, maxBodyBytes: 1 << 20) { _ in
                let nth = count.asked.withLock { asked in
                    asked += 1
                    return asked
                }
                return replies[min(nth, replies.count) - 1]
            }
            server.start()
        }

        var asked: Int { count.asked.withLock { $0 } }
        var base: String { "http://127.0.0.1:\(server.port)/v1" }
        func stop() { server.stop() }

        static let fine = Response.json(.object(["choices": .array([.object(["message": .object(["content": .string("好")])])])]))
        static func no(_ status: Int, _ error: [String: JSONValue], _ headers: [(String, String)] = []) -> Response {
            var reply = Response.json(.object(["error": .object(error)]), status: status)
            reply.headers += headers
            return reply
        }
        static func lines(_ events: String...) -> Response {
            Response(status: 200, headers: [("Content-Type", "text/event-stream")], body: Data(events.map { "data: \($0)\n\n" }.joined().utf8))
        }
    }

    static let quick = AskPace(blip: [0.01, 0.01, 0.01], busy: [0.01, 0.01, 0.01], most: 5)
    static let hello = [AIClient.Message(role: "user", content: "hi")]

    static func ask(_ replies: Response..., pace: AskPace = quick) async throws -> (said: Result<String, Failure>, asked: Int) {
        let server = try Scripted(replies)
        defer { server.stop() }
        let said = await AIClient(network: .ephemeral, pace: pace).chat(url: server.base, model: "m", key: "k", messages: hello)
        return (said, server.asked)
    }

    @Test("服务出错、说太频繁、回 200 里面写着出错的：隔一会儿自己再问，问成了就当没事；一直不行的才报，不没完没了") func again() async throws {
        let busy = Scripted.no(503, ["message": .string("Overloaded")])
        #expect(try await Self.ask(busy, busy, Scripted.fine) == (.success("好"), 3), "防：接口抖一下就报给用户")
        #expect(try await Self.ask(Scripted.no(429, ["message": .string("Please try again in 20ms")]), Scripted.fine) == (.success("好"), 2))
        let wrapped = Response.json(.object(["error": .object(["code": .int(502), "message": .string("Upstream error")])]))
        #expect(try await Self.ask(wrapped, Scripted.fine) == (.success("好"), 2), "转接的网站出错也回 200")
        let never = try await Self.ask(busy)
        #expect(never.asked == 4 && never.said.failure?.temporary == .server, "\(never)")
        #expect(try await Self.ask(busy, pace: .test).asked == 2, "点「测试」的只再试一下，他等着看")
    }

    @Test("再问也没用的只问一回：密钥不对、没钱、一天的额度用完、内容不让过、接口说了别再问、要等很久的", arguments: [
        Scripted.no(401, ["message": .string("Incorrect API key provided")]),
        Scripted.no(403, ["message": .string("额度不足"), "code": .string("insufficient_user_quota")]),
        Scripted.no(403, ["message": .string("内容审计未通过：触发风险规则")]),
        Scripted.no(429, ["message": .string("You exceeded your current quota"), "code": .string("insufficient_quota")]),
        Scripted.no(429, ["message": .string("Quota exceeded"), "details": .array([
            .object(["violations": .array([.object(["quotaId": .string("GenerateRequestsPerDayPerProjectPerModel-FreeTier")])])]),
            .object(["retryDelay": .string("2s")]),
        ])]),
        Scripted.no(503, ["message": .string("Overloaded")], [("x-should-retry", "false")]),
        Scripted.no(429, ["message": .string("Rate limit")], [("Retry-After", "3600")]),
    ]) func once(_ reply: Response) async throws {
        let said = try await Self.ask(reply, Scripted.fine)
        #expect(said.asked == 1 && said.said.failure != nil, "\(said)")
    }

    @Test("一个字一个字回的：字还没出来就断的再问；出来一半的不再问（听着的那头已经收下前半截）") func halfway() async throws {
        let piece = #"{"choices":[{"delta":{"content":"你"}}]}"#, broken = #"{"error":{"message":"overloaded"}}"#
        func stream(_ first: Response) async throws -> (said: Result<String, Failure>, heard: [String], asked: Int) {
            let server = try Scripted([first, Scripted.lines(piece, "[DONE]")]), heard = Steps()
            defer { server.stop() }
            let client = AIClient(network: .ephemeral, pace: Self.quick)
            let said = await client.stream(url: server.base, model: "m", key: nil, messages: Self.hello) { heard.add($0) }
            return (said, heard.all, server.asked)
        }
        #expect(try await stream(Scripted.lines(broken)) == (.success("你"), ["你"], 2))
        let half = try await stream(Scripted.lines(piece, broken))
        #expect(half.asked == 1 && half.heard == ["你"] && half.said.failure?.temporary == .server, "防：前半截听了两遍 \(half)")
    }

    @Test("画图：服务出错的可能已经收下了单子，不自己再下（画一张付一次钱）；说太频繁的没收，等一等再下") func draws() async throws {
        func draw(_ reply: Response) async throws -> Int {
            let server = try Scripted([reply])
            defer { server.stop() }
            let client = ImageClient(client: AIClient(network: .ephemeral, pace: Self.quick), pause: .milliseconds(5))
            _ = await client.draw("一盏纸灯笼", .init(url: server.base, model: "draw-1", key: "k"))
            return server.asked
        }
        #expect(try await draw(Scripted.no(503, ["message": .string("Overloaded")])) == 1)
        #expect(try await draw(Scripted.no(429, ["message": .string("Rate limit")])) == 4)
    }

    // MARK: - 隔多久

    @Test("一回比一回等得久；接口说了几秒的照它说的；当场一共等一分多钟，等不到、问了很久才断的就不当场再问") func paces() {
        let pace = AskPace(), server = Failure(message: "x", temporary: .server), busy = Failure(message: "x", temporary: .busy)
        func wait(_ failure: Failure, _ turn: Int, left: Double = 75, took: Double = 1) -> Double? { pace.wait(failure, turn: turn, left: left, took: took) }
        for (turn, want) in [1.0, 3, 8].enumerated() { #expect((want...want * 1.25).contains(wait(server, turn) ?? 0), "第 \(turn) 回") }
        for (turn, want) in [5.0, 15, 30].enumerated() { #expect((want...want + 3).contains(wait(busy, turn) ?? 0), "第 \(turn) 回") }
        #expect(wait(server, 3) == nil && wait(busy, 3) == nil)
        #expect((20...23).contains(wait(Failure(message: "x", temporary: .busy, wait: 20), 0) ?? 0))
        #expect(wait(Failure(message: "x", temporary: .busy, wait: 20), 0, left: 10) == nil, "防：一次次等下去，用户干等好几分钟")
        #expect(wait(server, 0, took: 61) == nil, "防：想了一分多钟才断的又问一遍，花两份钱")
        #expect(wait(Failure(message: "x"), 0) == nil && wait(Failure(message: "x", temporary: .server, later: true), 0) == nil)
        #expect(AskPace().busy.reduce(0, +) + 9 < AskPace().most, "三回都等得完")
    }

    @Test("排着队的活歇多久再来：接口说了的照它说的，老说几秒又不通的一回比一回久；没连上网的最多歇两分钟；要等很久的写「额度已用完」") func rests() {
        let delays: [Double] = [30, 60, 120, 300, 600]
        func rests(_ failure: Failure) -> [Double] { (1...6).map { failure.rests($0, delays) } }
        #expect(rests(.init(message: "x", temporary: .server)) == [30, 60, 120, 300, 600, 600])
        #expect(rests(.init(message: "x", temporary: .offline)) == [30, 60, 120, 120, 120, 120], "防：网好了还要再等十分钟")
        #expect(rests(.init(message: "x", temporary: .busy, wait: 7)) == [7, 60, 120, 300, 600, 600])
        #expect(rests(.init(message: "x", temporary: .busy, wait: 9000)) == Array(repeating: 9000, count: 6))
        #expect(Failure(message: "x", temporary: .busy, wait: 60).waits == "模型繁忙，稍后自动继续")
        #expect(Failure(message: "x", temporary: .busy, wait: 9000).waits == "模型的额度已用完，稍后自动继续")
        #expect(Failure(message: "x").waits == nil)
    }

    // MARK: - 同一家接口

    final class Steps: Sendable {
        private let log = Mutex<[(what: String, at: ContinuousClock.Instant)]>([])
        func add(_ what: String) { log.withLock { $0.append((what, .now)) } }
        var all: [String] { log.withLock { $0.map(\.what) } }
        func at(_ what: String) -> ContinuousClock.Instant? { log.withLock { $0.first { $0.what == what }?.at } }
    }

    static let busy = Result<String, Failure>.failure(.init(message: "太频繁了", temporary: .busy))

    @Test("同一家说了太频繁：这时别的功能要问它的一起等；别家的接口照问") func together() async throws {
        let again = AskAgain(AskPace(busy: [1])), steps = Steps()
        async let first = again(1) {
            steps.add("甲")
            return steps.all.count { $0 == "甲" } == 1 ? Self.busy : .success("好")
        }
        for _ in Patience() { if steps.at("甲") != nil { break }; try await Task.sleep(for: .milliseconds(5)) }
        try await Task.sleep(for: .milliseconds(100))
        async let second = again(1) { () -> Result<String, Failure> in
            steps.add("乙")
            return .success("好")
        }
        async let third = again(2) { () -> Result<String, Failure> in
            steps.add("丙")
            return .success("好")
        }
        #expect(await [first, second, third] == Array(repeating: .success("好"), count: 3))
        let start = try #require(steps.at("甲")), waited = try #require(steps.at("乙")) - start, other = try #require(steps.at("丙")) - start
        #expect(waited > .milliseconds(900), "防：一个被嫌快，别的接着敲门：\(waited)")
        #expect(other < waited, "\(other)")
    }

    /// 同时在问几个
    actor Crowd {
        private var now = 0
        private(set) var most = 0

        /// 问一会儿；至少等到有 others 个同时在问
        func ask(_ others: Int = 1) async -> Result<String, Failure> {
            now += 1
            most = max(most, now)
            for _ in 0..<300 where most < others { try? await Task.sleep(for: .milliseconds(10)) }
            try? await Task.sleep(for: .milliseconds(20))
            now -= 1
            return .success("好")
        }
        func reset() { most = 0 }
    }

    @Test("被嫌太快以后：排着队的活一次只问一件，问通几回再慢慢放开；用户正等着的不用排") func crowds() async {
        let again = AskAgain(.once), crowd = Crowd()
        func four(queued: Bool, together: Int) async -> Int {
            await crowd.reset()
            await AskAgain.$queued.withValue(queued) {
                await withTaskGroup(of: Void.self) { group in
                    for _ in 0..<4 { group.addTask { _ = await again(1) { await crowd.ask(together) } } }
                }
            }
            return await crowd.most
        }
        #expect(await four(queued: true, together: 4) == 4, "没被嫌过快的不限")
        _ = await again(1) { Self.busy }
        #expect(await four(queued: true, together: 1) == 1)
        #expect(await four(queued: false, together: 2) > 1)
        #expect(await four(queued: true, together: 2) > 1, "问通过几回，放开一点")
    }

    @Test("等着再问的时候停下（用户点了停止、后台关了）：马上回来，不再问") func cancels() async throws {
        let again = AskAgain(AskPace(busy: [30])), steps = Steps(), began = ContinuousClock.now
        let task = Task {
            await again(1) { () -> Result<String, Failure> in
                steps.add("问")
                return Self.busy
            }
        }
        for _ in Patience() { if !steps.all.isEmpty { break }; try await Task.sleep(for: .milliseconds(5)) }
        task.cancel()
        #expect(await task.value.failure != nil && steps.all.count == 1 && ContinuousClock.now - began < .seconds(20))
    }
}
