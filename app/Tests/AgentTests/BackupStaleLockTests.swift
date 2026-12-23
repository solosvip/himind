import Foundation
import Shared
import Testing
@testable import Agent

// 备份里留着上次断电时的旧锁（StaleLock）：只是打开看一眼的那几处不该被它挡住。
// 从备份删除、清旧版本碰上旧锁见 TidyEraseTroubleTests 的 crashed。
@Suite struct BackupStaleLockTests {
    @Test("服务器上留着旧锁：照样备份成（防：备份前连一下就当成连不上，从此每一回都失败）")
    func server() async throws {
        let work = try BackupTests.temporary("SFTP")
        let folder = work.appending(path: "himind备份")
        let agent = try await TestAgent.start(backupSecrets: MemorySecrets(), restic: try BackupTests.restic(), sftpCommand: "/usr/libexec/sftp-server")
        defer { agent.stop() }
        _ = try await BackupTests.post(agent, BackupAPI.password, ["password": .string(BackupTests.password)])
        let body = BackupRemoteTests.fields(["kind": "sftp", "host": "nas.local", "port": "22", "user": "alice", "login": "key", "folder": folder.path])
        let added = try await BackupTests.post(agent, BackupAPI.add, body)
        try #require(added.status == 200, "\(added.body)")
        #expect(try await BackupTests.backUp(agent).destinations.first?.lastResult == .ok)

        let lock = try await StaleLock.take(from: folder)
        try lock.put()
        let tested = try await BackupRemoteTests.tested(agent, body)
        #expect(tested.ok, "测试连接也不被挡住：\(tested)")
        #expect(lock.isThere, "只看一眼：不碰那把锁")
        let row = try await BackupTests.backUp(agent).destinations.first
        #expect(row?.lastResult == .ok, "\(String(describing: row))")
        #expect(!lock.isThere, "备份时放掉了")
    }

    @Test("添加一个已有备份的文件夹，里面留着旧锁：照样加得上（防：说「无法打开」，换个地方重新备份）")
    func addExisting() async throws {
        let setup = try await BackupSchedulerTests.setup()
        _ = try await setup.backups.start()
        await setup.backups.finish()
        _ = try await setup.backups.remove(id: setup.id)
        try await StaleLock.take(from: setup.disk.appending(path: BackupAPI.folderName)).put()
        let added = try await setup.backups.addFolder(path: setup.disk.path, name: "T7")
        #expect(added.destinations.map(\.name) == ["T7"])
    }

    @Test("换密码换到一半断了电，还留着旧锁：下回备份认得出那里已经换好了（防：说旧密码和新密码都打不开）")
    func passwordAlreadyChanged() async throws {
        let setup = try await BackupSchedulerTests.setup()
        _ = try await setup.backups.start()
        await setup.backups.finish()
        _ = try await setup.backups.changePassword(old: BackupTests.password, new: BackupPasswordTests.new)
        await setup.backups.finish()
        // 像是 restic 换好了、还没来得及删记着的旧密码就断电了
        try await setup.backups.secrets.setKey(BackupTests.password, for: Backups.oldAccount(setup.id))
        let repository = setup.disk.appending(path: BackupAPI.folderName)
        try await StaleLock.take(from: repository, password: BackupPasswordTests.new).put()
        _ = try await setup.backups.start()
        await setup.backups.finish()
        let row = try await BackupPasswordTests.row(setup, setup.id)
        #expect(row.oldPassword == false && row.lastResult == .ok, "\(row)")
    }
}
