import Foundation
import Testing
@testable import Agent

/// 上次断电、被强行杀掉的 restic 在备份里留下的独占锁：主人已经不在了，锁还在。
/// 做法：趁 prune 拿着锁时把锁拷下来，等它做完，要用时放回去。放几回都行
struct StaleLock {
    private let folder: URL
    private let files: [(name: String, data: Data)]

    static func take(from repository: URL, password: String = BackupTests.password) async throws -> StaleLock {
        let folder = repository.appending(path: "locks")
        let killed = Process()
        killed.executableURL = try BackupTests.restic()
        killed.arguments = ["prune", "--repo", repository.path, "--no-cache"]
        killed.environment = ["RESTIC_PASSWORD": password, "HOME": NSHomeDirectory(), "PATH": "/usr/bin:/bin"]
        killed.standardOutput = FileHandle.nullDevice
        try killed.run()
        var held: [(name: String, data: Data)] = []
        while held.isEmpty, killed.isRunning {
            // 只拷写好的锁：restic 先写成「编号-tmp-…」再改名，拷到临时的那个放回去它不认，等于没有锁、什么都没查到
            for name in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] where name.count == 64 {
                if let data = try? Data(contentsOf: folder.appending(path: name)) { held.append((name, data)) }
            }
            try await Task.sleep(for: .milliseconds(1))
        }
        // 不用 waitUntilExit：上面 await 过，这里多半换了一条线程，它在这条线程上等「退出了」的消息，可能永远等不到（待定 80，本机卡过 40 分钟）
        while killed.isRunning { try await Task.sleep(for: .milliseconds(10)) }
        try #require(!held.isEmpty, "（检查自己的准备：没拷到锁）")
        return StaleLock(folder: folder, files: held)
    }

    func put() throws {
        for (name, data) in files { try data.write(to: folder.appending(path: name)) }
    }

    /// 还在那里（没人放掉它）
    var isThere: Bool { files.allSatisfy { FileManager.default.fileExists(atPath: folder.appending(path: $0.name).path) } }
}
