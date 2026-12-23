import Foundation
import Testing
@testable import Agent

// 每个本地模型一条队（本地模型共享第 01 张，docs/adr/0018；队是 Turns 分档）：交给模型服务的每一回先排到，同一时间只交一回；
// 按意思搜的最先、himind 自己的别的活其次、外来的最后，外来的之间先来先交；排着时取消了不交；服务被关掉，排着的一起作罢。
// 向量服务是假的（工具/全链路检查/假向量服务.py）：它把收到的每一回记进 calls.txt；「先别回.txt」在的时候头一回卡着不回，后面几回好一个个排上。
@Suite struct ModelQueueTests {
    @Test("头一回在算时排上外来的两回、himind 的一回、按意思搜的一回：按意思搜先交，再 himind 的，外来的照先来后到")
    func order() async throws {
        let (service, launch, folder) = try Self.fake()
        defer { try? FileManager.default.removeItem(at: folder) }
        let hold = try Self.hold(folder)
        var tasks = [Task { try await service.embed(["头一回"], instruction: nil, using: launch, who: .outside) }]
        try await Self.until { try Self.calls(folder).count == 1 }
        for (text, who) in [("外来一", ModelService.Who.outside), ("外来二", .outside), ("himind 的", .himind), ("按意思搜", .search)] {
            let queued = tasks.count
            tasks.append(Task { try await service.embed([text], instruction: nil, using: launch, who: who) })
            try await Self.until { await service.queued == queued }
        }
        try FileManager.default.removeItem(at: hold)
        for task in tasks { _ = try await task.value }
        #expect(try Self.calls(folder) == ["头一回", "按意思搜", "himind 的", "外来一", "外来二"],
                "防：几回一起交过去、谁先算看运气；外来的排在 himind 前面")
        await service.stop()
    }

    @Test("排着的那一回取消了（外来的断开了）：不交给服务，后面的照排")
    func cancelled() async throws {
        let (service, launch, folder) = try Self.fake()
        defer { try? FileManager.default.removeItem(at: folder) }
        let hold = try Self.hold(folder)
        let first = Task { try await service.embed(["头一回"], instruction: nil, using: launch, who: .outside) }
        try await Self.until { try Self.calls(folder).count == 1 }
        let gone = Task { try await service.embed(["断开的"], instruction: nil, using: launch, who: .outside) }
        try await Self.until { await service.queued == 1 }
        let next = Task { try await service.embed(["接着的"], instruction: nil, using: launch, who: .outside) }
        try await Self.until { await service.queued == 2 }
        gone.cancel()
        try await Self.until { await service.queued == 1 }
        try FileManager.default.removeItem(at: hold)
        _ = try await first.value
        _ = try await next.value
        await #expect(throws: CancellationError.self) { try await gone.value }
        #expect(try Self.calls(folder) == ["头一回", "接着的"], "防：断开了还照样算，白占模型")
        await service.stop()
    }

    @Test("服务被关掉（在 himind 里关掉、后台退出）：排着的马上作罢，不再交，也不把服务又起起来")
    func stopped() async throws {
        let (service, launch, folder) = try Self.fake()
        defer { try? FileManager.default.removeItem(at: folder) }
        let hold = try Self.hold(folder)
        let first = Task { try await service.embed(["头一回"], instruction: nil, using: launch, who: .himind) }
        try await Self.until { try Self.calls(folder).count == 1 }
        let waiting = Task { try await service.embed(["排着的"], instruction: nil, using: launch, who: .outside) }
        try await Self.until { await service.queued == 1 }
        await service.stop()
        try await Self.until { await service.queued == 0 }
        await #expect(throws: ModelService.Failure.self) { try await waiting.value }
        try FileManager.default.removeItem(at: hold)
        _ = try? await first.value
        #expect(try Self.calls(folder) == ["头一回"])
        let starts = try String(contentsOf: folder.appending(path: "starts.txt"), encoding: .utf8).split(separator: "\n")
        let running = await service.running
        #expect(starts.count == 1 && !running, "防：关掉以后排着的又把服务起起来、白占内存")
    }

    /// 假向量服务（不看内存）和起它要的；模型文件夹放在检查的临时文件夹里
    static func fake() throws -> (EmbeddingService, EmbeddingService.Launch, URL) {
        let folder = TestTemp.root.appending(path: "himind-turns-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let launch = EmbeddingService.Launch(python: URL(filePath: "/usr/bin/python3"), script: TestAgent.fakeEmbedding, model: folder,
                                             log: folder.appending(path: "日志/向量服务.log"))
        return (EmbeddingService(idle: .seconds(60)), launch, folder)
    }

    /// 放上「先别回.txt」：假服务收到以后一直等到它被删掉再回
    static func hold(_ folder: URL) throws -> URL {
        let file = folder.appending(path: "先别回.txt")
        try Data().write(to: file)
        return file
    }

    /// 假服务按先后收到的每一回（每回只交一句）
    static func calls(_ folder: URL) throws -> [String] {
        let file = folder.appending(path: "calls.txt")
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        return try String(contentsOf: file, encoding: .utf8).split(separator: "\n")
            .map { try JSONDecoder().decode(Call.self, from: Data($0.utf8)).texts.joined() }
    }

    private struct Call: Decodable { let texts: [String] }

    /// 等到条件成立
    static func until(_ condition: @Sendable () async throws -> Bool) async throws {
        for _ in Patience() {
            if try await condition() { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        Issue.record("\(Patience.ranOut)")
        throw CancellationError()
    }
}
