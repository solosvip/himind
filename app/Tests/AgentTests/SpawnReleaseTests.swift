// 只在 Linux 上跑检查时有用，Mac 上这个文件是空的：Mac 的系统库自己放得掉。
#if os(Linux)
import Foundation
import Testing
@testable import Agent

/// 起过程序以后，交给它的管道放得掉没有（见 Agent 的 OnLinux.swift 里的 Process）。放不掉的话每起一回就少一两个文件号，
/// 攒过一千三百个，系统起程序时读过界、整个检查程序崩掉（2026-12-23「后台 6/7」）。看的是那一根管道本身，不数全进程的号：别的检查同时在跑
@Suite struct SpawnReleaseTests {
    @Test("程序结束后管道放得掉（防：开着的号越攒越多，检查程序自己崩掉）")
    func pipeReleased() async throws {
        weak var left: Pipe?
        do {
            let pipe = Pipe()
            left = pipe
            let child = Process()
            child.executableURL = URL(filePath: "/bin/echo")
            child.standardOutput = pipe
            try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, any Error>) in
                child.terminationHandler = { _ in done.resume() }
                do { try child.run() } catch { done.resume(throwing: error) }
            }
            _ = pipe.fileHandleForReading.readDataToEndOfFile()
        }
        for _ in Patience() {
            guard left != nil else { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(left == nil, "\(Patience.ranOut)：管道还被抓着")
    }
}
#endif
