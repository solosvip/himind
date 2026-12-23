import Foundation
import Testing
@testable import Agent

/// 备份里一把放不掉的独占锁。真事是旧 Mac 清旧版本清到一半断了电，换新 Mac 马上来还原：锁是别的电脑的、又不满 30 分钟，restic unlock 不敢放。
/// 一台电脑上造不出别的电脑的锁，这里让一个正拿着锁的 prune 停住不动：主人还在，unlock 同样不放，别的命令同样报「锁着」。
/// 能放掉的旧锁见 StaleLock
final class HeldLock {
    private let holder: Process
    private let file: URL

    private init(_ holder: Process, _ file: URL) { (self.holder, self.file) = (holder, file) }
    deinit { kill(holder.processIdentifier, SIGKILL) }

    static func take(on repository: URL, password: String = BackupTests.password) async throws -> HeldLock {
        let folder = repository.appending(path: "locks")
        // 可能刚看见锁它就做完放掉了：再来一回
        for _ in 0..<20 {
            let holder = Process()
            holder.executableURL = try BackupTests.restic()
            holder.arguments = ["prune", "--repo", repository.path, "--no-cache"]
            holder.environment = ["RESTIC_PASSWORD": password, "HOME": NSHomeDirectory(), "PATH": "/usr/bin:/bin"]
            holder.standardOutput = FileHandle.nullDevice
            try holder.run()
            while holder.isRunning {
                // 写好的锁名字是 64 个字；「编号-tmp-…」是还没写完的
                if let name = (try? FileManager.default.contentsOfDirectory(atPath: folder.path))?.first(where: { $0.count == 64 }) {
                    kill(holder.processIdentifier, SIGSTOP)
                    try await Task.sleep(for: .milliseconds(20))
                    let held = HeldLock(holder, folder.appending(path: name))
                    if held.isThere { return held }
                    break
                }
                try await Task.sleep(for: .milliseconds(1))
            }
        }
        throw Missed()
    }

    struct Missed: Error, CustomStringConvertible { var description: String { "（检查自己的准备：没停在拿着锁的时候）" } }

    var isThere: Bool { FileManager.default.fileExists(atPath: file.path) }
}
