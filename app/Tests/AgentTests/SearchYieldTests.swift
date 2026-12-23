import Foundation
import Shared
import Testing
@testable import Agent

// 按意思搜时后台让路（本地模型统一管理第 04 张，docs/adr/0012）：假装 8 GB（两个本地模型装不下一起），向量服务、语音识别服务都是假的。
// 后台在转一个三段的视频，第 2 段卡在语音识别服务里时按意思搜：转文字马上停下让路、搜索出结果；搜完留 searchHold（检查里手动拨到点）没再搜，
// 转文字从停下的第 2 段接着转，转完的文字和没让路时一样。只看外面看得到的：回话、视频的状态、两个服务起没起着、交给语音识别的是哪几段。
@Suite struct SearchYieldTests {
    static let said = Data(#"[{"start": 0, "end": 1, "text": "一", "language": "Chinese"}, {"start": 1, "end": 2, "text": "二", "language": "Chinese"}, {"start": 2, "end": 3, "text": "三", "language": "Chinese"}]"#.utf8)
    static let transcribed: [ItemDetail.TranscriptSegment] = [.init(start: 0, end: 1, text: "一"), .init(start: 1, end: 2, text: "二"), .init(start: 2, end: 3, text: "三")]

    @Test("内存不够、后台在转文字时按意思搜：转文字马上停下让路，回话带上谁让了路（网页弹提示条），视频写让搜索先用、不算没成；搜索出结果；搜完留够了接着转——只重做停下的那一段，转完的文字和没让路时一样")
    func searchFirst() async throws {
        // 第 2 段卡住等放行、留多久手动拨（待定第 106 张）：原来每段真的转 1 秒、搜完真的留 1 秒，CI 里机器满时搜索晚到，
        // 第 2 段已经转完、停下的成了第 3 段，交的就不是 [0, 1, 1, 2]
        let hold = ManualHold()
        let (agent, servers) = try await LocalMemoryTests.ready(memory: LocalMemoryTests.tight, searchHold: hold.timer)
        defer { agent.stop(); servers.stop() }
        let speech = try await Self.transcribingSecondPiece(agent)

        let first = try await SemanticSearchTests().search(agent, "你好", wait: false)
        #expect(first.preparing && first.paused == SpeechSetup.work, "向量模型不在内存里：叫它起来、回正在准备，带上转文字让了路：\(first)")
        try await LocalMemoryTests.until { try await agent.transcript()?.waitingFor == SemanticSetup.searchWork }
        let paused = try await agent.transcript()
        #expect(paused?.state != .failed && paused?.error == nil, "让路不是没成：\(String(describing: paused))")
        #expect(try await !agent.model(.asr).running, "防：两个一起装进内存")
        try Self.release(speech.model)

        var found = try await SemanticSearchTests().search(agent, "你好")
        while found.preparing { found = try await SemanticSearchTests().search(agent, "你好") }
        #expect(!found.items.isEmpty && found.paused == nil, "搜得出来；已经让过路了，提示条不再弹：\(found)")

        // 头一回不带 wait，那一句在后台算，机器忙时这会儿可能还没算完、算完又留一回：转完之前留一回就到点一回
        await hold.expireAll(until: { await agent.agent.transcriber.idle() })
        let done = try await agent.transcript()
        #expect(done?.state == .done && done?.segments == Self.transcribed && done?.waitingFor == nil, "\(String(describing: done))")
        let sent = try Self.pieces(speech.model, after: speech.before)
        #expect(sent == [0, 1, 1, 2], "停下的第 2 段重交一回，第 1 段不重做：\(sent)")
        #expect(try await !agent.model(.semantic).running, "搜完留满了没再搜：向量模型卸掉，轮到转文字")
    }

    @Test("一上来就带 wait 搜也让路（回话带上谁让了路）；留着的时候又搜了一回：照常搜，转文字接着等，语音识别服务不在两回搜索中间又起来")
    func searchAgain() async throws {
        // 留多久手动拨（待定第 100 张）：原来真的留 6 秒、隔 3 秒再搜、再等 4.5 秒查，CI 里机器满时第二回晚到、
        // 头一回的已经留满，模型换回去了（2026-12-02 #280、12-03 #328 都撞到）。现在头一回留满、第二回还没满这一刻由测试拨出来
        let hold = ManualHold()
        let (agent, servers) = try await LocalMemoryTests.ready(memory: LocalMemoryTests.tight, searchHold: hold.timer)
        defer { agent.stop(); servers.stop() }
        let speech = try await Self.transcribingSecondPiece(agent)
        let found = try await SemanticSearchTests().search(agent, "你好")
        #expect(!found.preparing && !found.items.isEmpty && found.paused == SpeechSetup.work, "\(found)")
        try Self.release(speech.model)
        let starts = try LocalMemoryTests.lines(speech.model.appending(path: "starts.txt"))

        let again = try await SemanticSearchTests().search(agent, "你好")
        #expect(!again.preparing && !again.items.isEmpty && again.paused == nil, "\(again)")
        await hold.expireAllButLatest()
        #expect(try LocalMemoryTests.lines(speech.model.appending(path: "starts.txt")) == starts, "防：头一回搜完留满时装回来，又被第二回赶走")
        #expect(try await agent.transcript()?.waitingFor == SemanticSetup.searchWork, "头一回的留满了，第二回的还没满：转文字接着等")

        await hold.expireAll()
        await agent.agent.transcriber.idle()
        #expect(try await agent.transcript()?.segments == Self.transcribed)
        let sent = try Self.pieces(speech.model, after: speech.before)
        #expect(sent == [0, 1, 1, 2], "\(sent)")
    }

    @Test("内存够：按意思搜不让路，转文字一直转、不重交，两个一起跑")
    func enoughMemory() async throws {
        let (agent, servers) = try await LocalMemoryTests.ready(memory: .pretend(1_000_000_000_000))
        defer { agent.stop(); servers.stop() }
        let speech = try await Self.transcribingSecondPiece(agent)
        let starts = try LocalMemoryTests.lines(speech.model.appending(path: "starts.txt"))
        var found = try await SemanticSearchTests().search(agent, "你好", wait: false)
        while found.preparing { found = try await SemanticSearchTests().search(agent, "你好") }
        #expect(!found.items.isEmpty && found.paused == nil, "\(found)")
        let asrRunning = try await agent.model(.asr).running
        let waiting = try await agent.transcript()?.waitingFor
        #expect(asrRunning && waiting == nil)

        try Self.release(speech.model)
        await agent.agent.transcriber.idle()
        #expect(try await agent.transcript()?.segments == Self.transcribed)
        let sent = try Self.pieces(speech.model, after: speech.before)
        #expect(sent == [0, 1, 2], "\(sent)")
        #expect(try LocalMemoryTests.lines(speech.model.appending(path: "starts.txt")) == starts)
    }

    // MARK: - 小工具

    /// 视频三段；点「转写」，等到第 2 段交出去：它卡在假语音识别服务里，测试 release 了才转得完（不靠「每段转 1 秒、赶在这 1 秒里搜」掐时间）。
    /// 回语音识别模型的文件夹、点之前交过几回
    static func transcribingSecondPiece(_ agent: TestAgent) async throws -> (model: URL, before: Int) {
        let model = agent.library.appending(path: "模型/Tiny-ASR")
        try said.write(to: model.appending(path: "说的话.json"))
        try Data().write(to: gate(model))
        let before = try LocalSpeechTests().calls(model).count
        #expect(try await agent.startTranscribe().status == 200)
        try await LocalMemoryTests.until { try pieces(model, after: before).contains(1) }
        return (model, before)
    }

    /// 放行卡住的第 2 段：让路时那一回已经被打断，重交的照常转；不用让路的照常转完
    static func release(_ model: URL) throws {
        try FileManager.default.removeItem(at: gate(model))
    }

    /// 假语音识别服务看到它就卡住第 2 段（piece 从 0 数）
    private static func gate(_ model: URL) -> URL {
        model.appending(path: "卡住-1.txt")
    }

    /// 带着语言交的那几回（转的那一遍，不算先听语言的那一回）各是第几段
    static func pieces(_ model: URL, after before: Int) throws -> [Int] {
        try LocalSpeechTests().calls(model).dropFirst(before).filter { $0.language != nil }.map(\.piece)
    }
}
