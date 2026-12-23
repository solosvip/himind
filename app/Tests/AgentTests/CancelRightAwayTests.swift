// 只在 Linux 上跑检查时有用，Mac 上这个文件是空的（见 Agent 的 OnLinux.swift 里的 URLSessionConfiguration）
#if os(Linux)
import Foundation
import Testing
@testable import Agent

/// 网络请求刚开始就取消、机器又忙的时候，Linux 的 Foundation 偶尔自己退出，正在跑的检查一起算没过
/// （2026-12-23「后台 6/7」：换下载源时取消旧的那一个，121 条第一回没过）
@Suite struct CancelRightAwayTests {
    @Test("机器忙着，请求刚开始就取消：几千回都不崩（防：检查程序偶尔自己退出，几十上百条一起白判没过）")
    func cancelled() async throws {
        let server = try HTTPServer(port: 0, maxBodyBytes: 1024) { _ in Response(status: 200, body: Data("好".utf8)) }
        server.start()
        defer { server.stop() }
        let source = URL(string: "http://127.0.0.1:\(server.port)/")!
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let crowd = Crowd()
        defer { crowd.leave() }
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<16 {
                group.addTask {
                    for _ in 0..<200 {
                        let asking = Task { _ = try? await session.data(from: source) }
                        try? await Task.sleep(for: .microseconds(Int.random(in: 0...300)))
                        asking.cancel()
                        await asking.value
                    }
                }
            }
        }
    }

    /// 占着处理器的几条线程：每个核四条
    private final class Crowd: @unchecked Sendable {
        private let lock = NSLock()
        private var over = false

        init() {
            for _ in 0..<(ProcessInfo.processInfo.activeProcessorCount * 4) {
                Thread.detachNewThread { [self] in while !lock.withLock({ over }) {} }
            }
        }

        func leave() { lock.withLock { over = true } }
    }
}
#endif
