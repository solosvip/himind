// 只在 Linux 上跑检查时有用，Mac 上这个文件是空的（见 Agent 的 OnLinux.swift 里的 Process）
#if os(Linux)
import Foundation
import Glibc
import Testing
@testable import Agent

/// 不少检查是写好一个假程序马上就跑。别的线程正好也在起程序时，Linux 偶尔说「文件正被占着」、不让跑
/// （2026-12-23「问不出版本」那条检查偶发没过就是它）
@Suite struct SpawnBusyTests {
    @Test("刚写好的脚本马上跑，别的线程同时在起程序：回回都跑得起来（防：假程序偶尔说「正被占着」，检查白判没过）")
    func freshScripts() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "himind-busy-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let others = Others()
        others.start()
        defer { others.stop() }
        var refused: [String] = []
        for index in 0..<400 {
            let script = folder.appending(path: "\(index).sh")
            try Data("#!/bin/sh\nexit 0\n".utf8).write(to: script)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
            let fresh = Process()
            fresh.executableURL = script
            do { try fresh.run() } catch { refused.append("\(error)") }
        }
        #expect(refused.isEmpty, "400 个里有 \(refused.count) 个没跑起来：\(refused.first ?? "")")
    }

    /// 另外八条线程不停地起小程序
    private final class Others: @unchecked Sendable {
        private let lock = NSLock(), group = DispatchGroup()
        private var stopped = false

        func start() {
            for _ in 0..<8 {
                group.enter()
                Thread.detachNewThread { [self] in
                    while !lock.withLock({ stopped }) {
                        let nap = Process()
                        nap.executableURL = URL(filePath: "/bin/sleep")
                        nap.arguments = ["0.1"]
                        try? nap.run()
                        usleep(2000)
                    }
                    group.leave()
                }
            }
        }

        func stop() {
            lock.withLock { stopped = true }
            group.wait()
        }
    }
}
#endif
