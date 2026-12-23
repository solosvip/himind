import Foundation
import Shared
import Testing
@testable import Agent

// 换新 Mac 从备份还原，备份里还留着一把放不掉的锁（HeldLock）：旧 Mac 清旧版本、从备份删除、换密码做到一半就没了，多半正是它坏了才换的新 Mac。
// 界面上没有放锁的地方，被挡住就还原不了；可也不能图省事一直不上锁：取回来要几个小时，不上锁，另一台这时清旧版本会把正在取的清掉
@Suite struct RestoreStaleLockTests {
    typealias R = RestoreTests

    /// 照常办事的备份程序，叫过的每一句都记下来
    struct Recorder {
        let program: URL
        private let calls: URL

        init() throws {
            let folder = try BackupTests.temporary("工具")
            (program, calls) = (folder.appending(path: "restic"), folder.appending(path: "叫过"))
            let real = try BackupTests.restic().path
            try "#!/bin/sh\necho \"$*\" >> '\(calls.path)'\nexec '\(real)' \"$@\"\n".write(to: program, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: program.path)
        }

        /// 某一步叫过几回：上着锁的、不上锁的
        func count(_ step: String) -> (locking: Int, lockless: Int) {
            let lines = ((try? String(contentsOf: calls, encoding: .utf8)) ?? "").split(separator: "\n").filter { $0.hasPrefix(step + " ") }
            let lockless = lines.filter { $0.contains(" --no-lock") }.count
            return (lines.count - lockless, lockless)
        }
    }

    /// 在新 Mac 上从头还原到底，回收藏里的全部文件
    private func restore(_ destination: URL, with recorder: Recorder) async throws -> [String: Data] {
        let secrets = MemorySecrets(), restarts = R.Restarts()
        var agent = try await R.newMac(nil, secrets, restarts, restic: recorder.program)
        defer { agent.stop() }
        let started = try await BackupTests.post(agent, RestoreAPI.start, R.folder(destination))
        try #require(started.status == 200, "\(started.body)")
        await agent.agent.restorer.finish()
        let fetched = try await R.state(agent)
        try #require(fetched.phase == .restart, "数据库拿回来了：\(fetched)")
        agent = try await R.reopen(agent, secrets, restarts, restic: recorder.program)
        let state = try await R.wait(agent) { $0.phase == .done }
        #expect(state.phase == .done && state.mismatched == 0 && state.message == nil, "\(state)")
        return try BackupTests.files(agent.library.appending(path: "收藏"))
    }

    @Test("旧 Mac 清旧版本清到一半就坏了，备份还锁着：换新 Mac 照样列得出旧版本（防：说「读取失败」，界面上又没有别的办法）")
    func lists() async throws {
        let work = try BackupTests.temporary("还原")
        defer { try? FileManager.default.removeItem(at: work.deletingLastPathComponent()) }
        let (destination, _) = try await R.oldMac(work)
        let lock = try await HeldLock.take(on: destination.appending(path: BackupAPI.folderName))
        let agent = try await R.newMac(nil, MemorySecrets(), R.Restarts())
        defer { agent.stop() }
        let found = try await R.check(agent, R.folder(destination))
        #expect(found.ok && (found.files ?? 0) >= 4, "\(found)")
        #expect(lock.isThere, "（检查自己的准备：锁一直在）")
    }

    @Test("备份还锁着：整份还原得回来，一字不差；每一步都先试过上锁，锁不上才不上锁地读")
    func restoresAll() async throws {
        let work = try BackupTests.temporary("还原")
        defer { try? FileManager.default.removeItem(at: work.deletingLastPathComponent()) }
        let (destination, files) = try await R.oldMac(work)
        let lock = try await HeldLock.take(on: destination.appending(path: BackupAPI.folderName))
        let recorder = try Recorder()
        #expect(try await restore(destination, with: recorder) == files)
        #expect(lock.isThere, "（检查自己的准备：锁一直在）")
        for step in ["snapshots", "restore", "ls"] {
            let (locking, lockless) = recorder.count(step)
            #expect(lockless > 0 && locking == lockless * 2, "\(step)：上锁试了 \(locking) 回（放旧锁前后各一回），不上锁读了 \(lockless) 回")
        }
    }

    @Test("没有旧锁：还原从头到尾都上着锁（防：图省事一直不上锁，取到一半，另一台清旧版本把正在取的清掉）")
    func keepsLocking() async throws {
        let work = try BackupTests.temporary("还原")
        defer { try? FileManager.default.removeItem(at: work.deletingLastPathComponent()) }
        let (destination, files) = try await R.oldMac(work)
        let recorder = try Recorder()
        #expect(try await restore(destination, with: recorder) == files)
        for step in ["snapshots", "restore", "ls"] {
            let (locking, lockless) = recorder.count(step)
            #expect(locking > 0 && lockless == 0, "\(step)：上锁 \(locking) 回，不上锁 \(lockless) 回")
        }
    }
}
