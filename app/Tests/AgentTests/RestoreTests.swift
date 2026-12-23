import Foundation
import Shared
import Testing
@testable import Agent

// 从备份还原（第 1 段第 30 张工单）：用真的 restic，旧资料库 A 存几条（假数据）、备份到临时文件夹，再往一个新的空资料库 B 里还原。
// 拿回数据库以后后台要重开：检查里 restart 只记一下，再自己关掉 B、照同一个资料库再开一个（和 main 里退出、系统再开起来走的是同一段）。
@Suite struct RestoreTests {
    typealias T = FakeTweets

    /// 叫过几回重开
    final class Restarts: @unchecked Sendable {
        private let lock = NSLock()
        private var count = 0
        var value: Int { lock.withLock { count } }
        func hit() { lock.withLock { count += 1 } }
    }

    /// 旧 Mac：存 4 条（每条隔一小时）、设好备份密码、备份到 T7；回 T7 那个文件夹和收藏的全部文件
    static func oldMac(_ work: URL) async throws -> (destination: URL, files: [String: Data]) {
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock, backupSecrets: MemorySecrets(), restic: try BackupTests.restic())
        defer { agent.stop() }
        for (index, handle) in ["alice", "bob", "carol", "dave"].enumerated() {
            _ = try await agent.post("/v1/collect", T.collect(root: "\(index + 1)00", [T.tweet("\(index + 1)00", handle: handle, text: "\(handle) 的第 \(index + 1) 条")]))
            clock.advance(hours: 1)
        }
        let destination = work.appending(path: "T7", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        _ = try await BackupTests.post(agent, BackupAPI.password, ["password": .string(BackupTests.password)])
        #expect(try await BackupTests.addFolder(agent, destination).status == 200)
        #expect(try await BackupTests.backUp(agent).destinations.first?.lastResult == .ok)
        return (destination, try BackupTests.files(agent.library.appending(path: "收藏")))
    }

    static func newMac(_ library: URL? = nil, _ secrets: MemorySecrets, _ restarts: Restarts, sftp: Bool = false,
                       restic: URL? = nil) async throws -> TestAgent {
        try await TestAgent.start(library: library, backupSecrets: secrets, restic: try restic ?? BackupTests.restic(),
                                  sftpCommand: sftp ? "/usr/libexec/sftp-server" : nil, restart: { restarts.hit() })
    }

    static func state(_ agent: TestAgent) async throws -> RestoreAPI.Restore {
        try WindowAPI.decoder.decode(RestoreAPI.Restore.self, from: try await agent.get(RestoreAPI.state).data)
    }

    static func check(_ agent: TestAgent, _ body: [String: JSONValue]) async throws -> RestoreAPI.Checked {
        let reply = try await BackupTests.post(agent, RestoreAPI.check, body)
        try #require(reply.status == 200, "\(reply.body)")
        return try WindowAPI.decoder.decode(RestoreAPI.Checked.self, from: reply.data)
    }

    static func folder(_ path: URL, password: String = BackupTests.password) -> [String: JSONValue] {
        ["kind": .string("folder"), "path": .string(path.path), RestoreAPI.backupPassword: .string(password)]
    }

    /// 等到还原的样子合 done 的意；等不到就把最后看到的交回去
    static func wait(_ agent: TestAgent, until done: (RestoreAPI.Restore) -> Bool) async throws -> RestoreAPI.Restore {
        for _ in Patience() {
            let state = try await state(agent)
            if done(state) { return state }
            try await Task.sleep(for: .milliseconds(100))
        }
        return try await state(agent)
    }

    /// 资料库里每条收藏的编号和文件夹，从新到旧
    static func items(_ library: URL) throws -> [(id: Int64, folder: String)] {
        let database = try SQLite(path: library.appending(path: "数据库/核心库.sqlite").path)
        return try database.rows("SELECT id, folder FROM items ORDER BY saved_at DESC").compactMap { row in
            guard let id = row[0].integer, let folder = row[1].text else { return nil }
            return (id, folder)
        }
    }

    /// 后台叫重开：关掉，照同一个资料库再开一个（开的时候换上拿回来的数据库）
    static func reopen(_ agent: TestAgent, _ secrets: MemorySecrets, _ restarts: Restarts, sftp: Bool = false, restic: URL? = nil,
                       before: (URL) throws -> Void = { _ in }) async throws -> TestAgent {
        agent.stop(keepLibrary: true)
        try await Task.sleep(for: .milliseconds(200))
        try before(agent.library)
        return try await newMac(agent.library, secrets, restarts, sftp: sftp, restic: restic)
    }

    @Test("换新 Mac：先拿回数据库、后台重开换上，列表马上都在；点开还没下到的那一条先下它；接着从新到旧下完、逐个核对，一字不差；还原期间不备份")
    func restoresIntoEmptyLibrary() async throws {
        let work = try BackupTests.temporary("还原")
        defer { try? FileManager.default.removeItem(at: work.deletingLastPathComponent()) }
        let (destination, files) = try await Self.oldMac(work)
        let secrets = MemorySecrets(), restarts = Restarts()
        var agent = try await Self.newMac(nil, secrets, restarts)
        defer { agent.stop() }

        #expect(try await Self.state(agent) == RestoreAPI.Restore(phase: .idle))
        // 找一找：密码不对、那里没有备份各说各的、说是哪一项（防：只说「不行」，用户不知道改哪）
        let wrong = try await Self.check(agent, Self.folder(destination, password: "not the password"))
        #expect(wrong == RestoreAPI.Checked(ok: false, message: "备份密码错误，请输入创建此备份时设置的密码", field: RestoreAPI.backupPassword))
        let empty = try await Self.check(agent, Self.folder(work))
        #expect(empty.ok == false && empty.field == "path" && empty.message?.hasPrefix("此处没有 himind 的备份") == true, "\(empty)")
        let noPassword = try await BackupTests.post(agent, RestoreAPI.check, ["kind": .string("folder"), "path": .string(destination.path)])
        #expect(noPassword.status == 400 && noPassword.body["error"].string == "backup_password 要写备份密码")
        // 选外接硬盘（himind备份 外面那一层）也认得出
        let found = try await Self.check(agent, Self.folder(destination))
        #expect(found.ok && found.time != nil && (found.files ?? 0) >= 4 && (found.bytes ?? 0) > 0, "\(found)")

        // 开始：先拿回数据库，叫后台重开
        let started = try await BackupTests.post(agent, RestoreAPI.start, Self.folder(destination))
        #expect(started.status == 200, "\(started.body)")
        await agent.agent.restorer.finish()
        var state = try await Self.state(agent)
        #expect(state.phase == .restart && state.snapshotTime == found.time && restarts.value == 1, "\(state)")
        #expect(secrets.all[Backups.account] == BackupTests.password, "备份密码存进钥匙串：还原完接着备份用它")
        #expect(try await BackupTests.post(agent, BackupAPI.run).status == 409, "还原期间不备份")

        // 重开：换上拿回来的数据库，列表马上都在（这回先暂停着，看点开一条先下它）
        agent = try await Self.reopen(agent, secrets, restarts) { library in
            var record = try #require(RestoreRecord.read(library))
            record.paused = true
            try record.write(library)
        }
        state = try await Self.state(agent)
        #expect(state.phase == .files && state.paused, "\(state)")
        let items = try Self.items(agent.library)
        #expect(items.count == 4, "列表马上都在")
        let backup = try await BackupTests.state(agent)
        #expect(backup.password && backup.destinations.map(\.name) == ["T7"], "备份目的地跟着数据库回来了：\(backup)")
        let busy = try await BackupTests.post(agent, BackupAPI.run)
        #expect(busy.status == 409 && busy.body["error"].string == "正在从备份还原，请在还原完成后再备份")
        let oldest = try #require(items.last)
        #expect(!FileManager.default.fileExists(atPath: agent.library.appending(path: oldest.folder).path), "还没下")
        let detail = try await agent.get("\(ItemDetail.path)?id=\(oldest.id)")
        #expect(detail.status == 200, "点开最旧的那一条：先下它，等它下来再回详情（\(detail.body)）")
        let present = items.filter { FileManager.default.fileExists(atPath: agent.library.appending(path: $0.folder).path) }.map(\.folder)
        #expect(present == [oldest.folder], "只单独下了点开的那一条：\(present)")

        // 接着：从新到旧下完，整份过一遍、逐个核对
        let resumed = try await BackupTests.post(agent, RestoreAPI.pause, ["paused": .bool(false)])
        #expect(resumed.status == 200, "\(resumed.body)")
        await agent.agent.restorer.finish()
        state = try await Self.state(agent)
        #expect(state.phase == .done && state.done == 4 && state.total == 4 && state.mismatched == 0 && state.message == nil, "\(state)")
        #expect(state.blocked?.hasPrefix("资料库中已有 4 条收藏") == true, "还原好了，不能再往里还原：\(state)")
        #expect(try BackupTests.files(agent.library.appending(path: "收藏")) == files, "收藏里的文件一字不差")
        let databases = try FileManager.default.contentsOfDirectory(atPath: agent.library.appending(path: "数据库").path).sorted()
        #expect(!databases.contains(RestoreRecord.staging) && !databases.contains(RestoreRecord.before), "暂存、换下来的空数据库都删了：\(databases)")
        #expect(try await BackupTests.post(agent, RestoreAPI.start, Self.folder(destination)).status == 409)
        #expect(try await BackupTests.backUp(agent).destinations.first?.lastResult == .ok, "还原好了接着往 T7 备份")
        #expect(restarts.value == 1)
    }

    @Test("还原到一半外接硬盘拔了：说清楚、隔一会儿自己再试，插回来接着下完（防：断了就停在那里，或者从头再来）")
    func retriesWhenUnplugged() async throws {
        let work = try BackupTests.temporary("拔了")
        defer { try? FileManager.default.removeItem(at: work.deletingLastPathComponent()) }
        let (destination, files) = try await Self.oldMac(work)
        let secrets = MemorySecrets(), restarts = Restarts()
        var agent = try await Self.newMac(nil, secrets, restarts)
        defer { agent.stop() }
        #expect(try await BackupTests.post(agent, RestoreAPI.start, Self.folder(destination)).status == 200)
        await agent.agent.restorer.finish()
        let unplugged = work.appending(path: "拔下来的 T7")
        let repository = Library.realPath(destination.appending(path: BackupAPI.folderName)).path
        agent = try await Self.reopen(agent, secrets, restarts) { _ in try FileManager.default.moveItem(at: destination, to: unplugged) }
        var state = try await Self.wait(agent) { $0.message != nil }
        #expect(state.phase == .files && state.message == "找不到 \(repository)：外接硬盘未连接，连接后将继续下载", "\(state)")
        try FileManager.default.moveItem(at: unplugged, to: destination)
        state = try await Self.wait(agent) { $0.phase == .done }
        #expect(state.phase == .done && state.mismatched == 0 && state.message == nil, "\(state)")
        #expect(try BackupTests.files(agent.library.appending(path: "收藏")) == files)
    }

    @Test("资料库里已经有收藏：不让还原，说为什么（防：把正在用的资料库换掉）")
    func refusesNonEmptyLibrary() async throws {
        let agent = try await TestAgent.start(backupSecrets: MemorySecrets(), restic: try BackupTests.restic())
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100", handle: "alice", text: "已经有的一条")]))
        let state = try await Self.state(agent)
        #expect(state.phase == .idle && state.blocked == "资料库中已有 1 条收藏。从备份还原仅适用于空资料库（如更换 Mac 时）")
        let started = try await BackupTests.post(agent, RestoreAPI.start, Self.folder(agent.library))
        #expect(started.status == 409 && started.body["error"].string == state.blocked)
        #expect(RestoreRecord.read(agent.library) == nil)
    }

    @Test("从服务器还原：拿回数据库以后服务器的账号存到恢复出来的那个目的地名下，接着往那里备份；还原用的那一条钥匙串删掉")
    func restoresFromServer() async throws {
        let work = try BackupTests.temporary("SFTP")
        defer { try? FileManager.default.removeItem(at: work.deletingLastPathComponent()) }
        let folder = work.appending(path: "NAS/himind备份").path
        let server = ["kind": "sftp", "host": "nas.local", "port": "22", "user": "alice", "login": "password", "password": "nas-pass", "folder": folder]
        let old = try await TestAgent.start(backupSecrets: MemorySecrets(), restic: try BackupTests.restic(), sftpCommand: "/usr/libexec/sftp-server")
        _ = try await old.post("/v1/collect", T.collect(root: "100", [T.tweet("100", handle: "alice", text: "放在 NAS 上的一条")]))
        _ = try await BackupTests.post(old, BackupAPI.password, ["password": .string(BackupTests.password)])
        #expect(try await BackupTests.post(old, BackupAPI.add, BackupRemoteTests.fields(server)).status == 200)
        #expect(try await BackupTests.backUp(old).destinations.first?.lastResult == .ok)
        let files = try BackupTests.files(old.library.appending(path: "收藏"))
        old.stop()

        let secrets = MemorySecrets(), restarts = Restarts()
        var agent = try await Self.newMac(nil, secrets, restarts, sftp: true)
        defer { agent.stop() }
        var body = BackupRemoteTests.fields(server)
        body[RestoreAPI.backupPassword] = .string(BackupTests.password)
        #expect(try await Self.check(agent, body).ok)
        #expect(try await BackupTests.post(agent, RestoreAPI.start, body).status == 200)
        await agent.agent.restorer.finish()
        #expect(secrets.all[Restorer.account] != nil, "还原期间服务器的账号在钥匙串里（后台重开要用）")
        agent = try await Self.reopen(agent, secrets, restarts, sftp: true)
        let state = try await Self.wait(agent) { $0.phase == .done }
        #expect(state.phase == .done && state.mismatched == 0, "\(state)")
        #expect(try BackupTests.files(agent.library.appending(path: "收藏")) == files)
        let destination = try #require(try await BackupTests.state(agent).destinations.first)
        #expect(secrets.all[BackupRemote.account(for: destination.id)] != nil && secrets.all[Restorer.account] == nil, "\(secrets.all.keys.sorted())")
        #expect(try await BackupTests.backUp(agent).destinations.first?.lastResult == .ok, "接着往 NAS 备份")
    }

    @Test("下文件的顺序：按保存时间从新到旧一批批，接着游标往下；还原期间新存的不排")
    func queueOrder() async throws {
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock)
        defer { agent.stop() }
        for id in ["100", "200", "300", "400", "500"] {
            _ = try await agent.post("/v1/collect", T.collect(root: id, [T.tweet(id, handle: "alice", text: "第 \(id) 条")]))
            clock.advance(hours: 1)
        }
        let library = agent.agent.library
        let cut = TestAgent.now.addingTimeInterval(3.5 * 3600)
        #expect(try await library.restoreTotal(notAfter: cut) == 4)
        let first = try await library.restoreBatch(after: nil, notAfter: cut, limit: 3)
        let last = try #require(first.last)
        let second = try await library.restoreBatch(after: (last.savedAt, last.id), notAfter: cut, limit: 3)
        #expect(first.map(\.savedAt) == first.map(\.savedAt).sorted(by: >) && first.count == 3)
        #expect(second.count == 1 && second.first.map { $0.savedAt < last.savedAt } == true)
        #expect(Set((first + second).map(\.folder)).count == 4)
    }

    @Test("逐个核对：备份里有的文件，这里没有、大小不对的都数出来；数据库的快照不算")
    func mismatched() throws {
        let root = try BackupTests.temporary("核对")
        defer { try? FileManager.default.removeItem(at: root.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: root.appending(path: "收藏/a"), withIntermediateDirectories: true)
        try Data("12345".utf8).write(to: root.appending(path: "收藏/a/对的.md"))
        try Data("123".utf8).write(to: root.appending(path: "收藏/a/短了.md"))
        let lines = [
            #"{"message_type":"snapshot","id":"x"}"#,
            #"{"type":"dir","path":"/收藏/a","struct_type":"node"}"#,
            #"{"type":"file","path":"/收藏/a/对的.md","size":5,"struct_type":"node"}"#,
            #"{"type":"file","path":"/收藏/a/短了.md","size":9,"struct_type":"node"}"#,
            #"{"type":"file","path":"/收藏/a/没有.md","size":1,"struct_type":"node"}"#,
            #"{"type":"file","path":"/.备份快照/核心库.sqlite","size":100,"struct_type":"node"}"#,
        ]
        let check = RestoreCheck(root: root)
        lines.forEach(check.add)
        #expect(check.count == 2 && check.examples == ["收藏/a/短了.md", "收藏/a/没有.md"])
        #expect(check.message == "不一致的文件：收藏/a/短了.md、收藏/a/没有.md")
        #expect(RestoreCheck(root: root).message == nil, "都对得上不说")
    }

    @Test("逐个核对：对不上的再多也只留前三个名字和个数（第 44 张：整份清单不留在内存里）")
    func manyMismatched() throws {
        let root = try BackupTests.temporary("核对")
        defer { try? FileManager.default.removeItem(at: root.deletingLastPathComponent()) }
        let check = RestoreCheck(root: root)
        for index in 1...1000 { check.add(#"{"type":"file","path":"/收藏/a/\#(index).md","size":1,"struct_type":"node"}"#) }
        #expect(check.count == 1000 && check.examples == ["收藏/a/1.md", "收藏/a/2.md", "收藏/a/3.md"])
        #expect(check.message == "不一致的文件：收藏/a/1.md、收藏/a/2.md、收藏/a/3.md 等 1000 个")
    }
}
