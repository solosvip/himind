import Foundation
import Shared
import Testing
@testable import Agent

/// 转写那一队没通以后怎么再来（待定第 300 张，TranscribeWaits）：转、校对、翻译各歇各的，不用他点「重试」。
@Suite struct TranscribeWaitsTests {
    typealias Job = TranscribeWaits.Job
    static let start = Date(timeIntervalSince1970: 1_794_000_000)
    static let slow = AIClient.Failure(message: "出错", temporary: .server)

    @Test("一样歇着，另两样照做；老不通越歇越久，做成一个就清零") func gates() {
        var waits = TranscribeWaits()
        let job = Job(item: 1, video: "甲", step: .tidy)
        waits.busy(.tidy, Self.slow, Self.start)
        #expect(waits.steps(Self.start) == [.tidy] && waits.next(Self.start) == Self.start.addingTimeInterval(30))
        #expect(waits.steps(Self.start.addingTimeInterval(31)).isEmpty)
        waits.busy(.tidy, Self.slow, Self.start)
        #expect(waits.next(Self.start) == Self.start.addingTimeInterval(60))
        waits.passed(job)
        waits.busy(.tidy, Self.slow, Self.start)
        #expect(waits.next(Self.start) == Self.start.addingTimeInterval(30))
    }

    @Test("接口不收的到点重新排上；别的成了、就它两回都没成的不再自己来；问过不相干的那句、接口没事的也是") func refused() {
        var waits = TranscribeWaits()
        let odd = Job(item: 1, video: "甲", step: .translate), good = Job(item: 2, video: "乙", step: .translate)
        let first = waits.refused(odd, own: false, Self.start), early = waits.due(Self.start), due = waits.due(Self.start.addingTimeInterval(61))
        #expect(first && early.isEmpty && due == [odd] && waits.doubted == [odd])
        waits.passed(good)
        #expect(waits.steps(Self.start).isEmpty)
        let second = waits.refused(odd, own: false, Self.start)
        #expect(second && waits.doubts(odd))
        waits.passed(good)
        let third = waits.refused(odd, own: false, Self.start)
        #expect(!third, "防：一条不让过的，隔一分钟送一回，没有头")

        var other = TranscribeWaits()
        let again = other.refused(odd, own: false, Self.start), own = other.refused(odd, own: true, Self.start)
        #expect(again && !own)
    }

    @Test("一段声音很大：密钥不对时同一个最多自己再传五回；声音没拿到的隔一会儿再去，几回都不行就算了") func limits() {
        var waits = TranscribeWaits(), sends: [Bool] = [], fetches: [Bool] = []
        let job = Job(item: 1, video: "甲")
        for _ in 0..<6 { sends.append(waits.refused(job, own: false, Self.start)) }
        for _ in 0..<5 { fetches.append(waits.lost(job, Self.start)) }
        #expect(sends == [true, true, true, true, true, false] && fetches == [true, true, true, true, false])
    }

    @Test("校对：接口断了放回去排着、写着稍后自动继续，到点自己校对好；余额不足的写没成、稍后自动重试，充了钱自己接上") func tidies() async throws {
        let (ai, images) = (try FakeAIServer.start(), try FakeImageServer.start()), clock = TestClock()
        defer { ai.stop(); images.stop() }
        let agent = try await TestAgent.start(clock: clock, transcribeChunk: 1)
        defer { agent.stop() }
        ai.reply = { TranscribeTidyTests.tidied($0) }
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [TranscribeTests.tweet(images)]))
        await agent.downloaded()
        _ = try await agent.saveTranscribe(url: ai.base, key: FakeAIServer.key)
        #expect(try await agent.startTranscribe().status == 200)
        let transcriber = agent.agent.transcriber
        func settle() async {
            await transcriber.wake()
            await transcriber.idle()
        }
        await transcriber.idle()
        try await agent.useTidyModel(ai)

        ai.refuses = (503, "overloaded")
        #expect(try await agent.startTidy().status == 200)
        await transcriber.idle()
        #expect(try await agent.transcript()?.tidying == .init(state: .queued, error: "模型服务出错，稍后自动继续"))
        let asked = ai.asked.count
        await settle()
        #expect(ai.asked.count == asked, "防：还没到时候就一遍遍敲门")

        ai.refuses = (402, "Insufficient credits")
        clock.advance(seconds: 31)
        await settle()
        #expect(try await agent.transcript()?.tidying == .init(state: .failed, error: "所选模型的账户余额不足（稍后自动重试）"))

        ai.refuses = nil
        clock.advance(seconds: 61)
        await settle()
        let done = try #require(try await agent.transcript())
        #expect(done.tidied != nil && done.tidying == nil, "\(done)")
    }

    @Test("转文字：服务出错的放回去，到点自己转好；原视频没连上的隔一会儿再去拿") func transcribes() async throws {
        let (ai, images) = (try FakeAIServer.start(), try FakeImageServer.start()), clock = TestClock()
        defer { ai.stop(); images.stop() }
        let agent = try await TestAgent.start(clock: clock, downloadMedia: false, transcribeChunk: 1)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [TranscribeTests.tweet(images)]))
        await agent.downloaded()
        _ = try await agent.saveTranscribe(url: ai.base, key: FakeAIServer.key)
        images.failNext("/talk/320x180/a.mp4", times: 1)
        let transcriber = agent.agent.transcriber
        #expect(try await agent.startTranscribe().status == 200)
        await transcriber.idle()
        let lost = try #require(try await agent.transcript())
        #expect(lost.state == .queued && lost.error?.hasSuffix("，稍后自动重试") == true, "\(lost)")
        ai.refuses = (500, "boom")
        clock.advance(seconds: 61)
        await transcriber.wake()
        await transcriber.idle()
        #expect(try await agent.transcript() == ItemDetail.Transcript(state: .queued, error: "模型服务出错，稍后自动继续"))
        ai.refuses = nil
        clock.advance(seconds: 31)
        await transcriber.wake()
        await transcriber.idle()
        #expect(try await agent.transcript()?.state == .done)
    }
}
