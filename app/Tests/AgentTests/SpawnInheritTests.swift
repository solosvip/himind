// 只在 Linux 上跑检查时有用，Mac 上这个文件是空的：Mac 上起程序本来就什么都不带过去。
#if os(Linux)
import Foundation
import Glibc
import Testing
@testable import Agent

/// 起一个程序时，这个进程正开着的连接、文件、管道会不会被它带走（见 Agent 的 OnLinux.swift 里的 Process）。
/// 带走了，这边关了也断不开：问话的读不到头，一直等到那个程序退出（2026-12-23 在 Linux 上偶发「120 秒没等到回话」就是它）
@Suite struct SpawnInheritTests {
    @Test("起程序的那一刻别的线程正在开新的：一个都不带给它（防：后台回完话断不开，问话的等到那个程序退出）")
    func nothingLeaks() throws {
        let opening = Opening()
        opening.start()
        defer { opening.stop() }
        var leaked: [String] = []
        for _ in 0..<30 {
            let child = Process()
            child.executableURL = URL(filePath: "/bin/sleep")
            child.arguments = ["30"]
            try child.run()
            defer { kill(child.processIdentifier, SIGKILL) }
            let folder = "/proc/\(child.processIdentifier)/fd"
            // 0、1、2 是它自己的输入输出；另有一头是系统拿来知道它退没退的，本来就要留给它
            let held = try FileManager.default.contentsOfDirectory(atPath: folder).compactMap(Int.init).filter { $0 > 2 }
            leaked += held.compactMap { try? FileManager.default.destinationOfSymbolicLink(atPath: "\(folder)/\($0)") }.filter { $0 == Opening.file }
        }
        #expect(leaked.isEmpty, "30 个程序一共带走了 \(leaked.count) 个")
    }

    /// 另一条线程不停地开 200 个、再全关掉
    private final class Opening: @unchecked Sendable {
        static let file = "/etc/hostname"
        private let lock = NSLock(), done = DispatchSemaphore(value: 0)
        private var stopped = false

        func start() {
            Thread.detachNewThread { [self] in
                while !lock.withLock({ stopped }) {
                    let open = (0..<200).map { _ in Glibc.open(Self.file, O_RDONLY) }
                    for one in open where one >= 0 { close(one) }
                }
                done.signal()
            }
        }

        func stop() {
            lock.withLock { stopped = true }
            done.wait()
        }
    }
}
#endif
