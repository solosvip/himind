import Foundation
import Shared
import Testing
@testable import Agent

// 改备份密码真跑一遍（第 1 段第 30 张工单的第三段）：restic 是真的，备份到两个临时文件夹（一个「拔掉」），密码记在内存里的密钥簿。
// 看：连着的当场换成新的（旧密码打不开、新的打得开、以前的备份都在）；没连着的记着还是旧密码、照样看得到历史版本，插回来备份前自动换；
// 半路退出（那里其实已经换好了）下回认得出；旧密码不对、新的太短、和旧的一样、正在备份时不改；移除目的地时记着的旧密码一起删；接口写错说哪一项。
@Suite struct BackupPasswordTests {
    static let new = "brand new horse staple"

    struct Two {
        let setup: BackupSchedulerTests.Setup
        let other: String
        let otherDisk: URL
        var repository: URL { setup.disk.appending(path: BackupAPI.folderName) }
        var otherRepository: URL { otherDisk.appending(path: BackupAPI.folderName) }
    }

    /// T7 和「旧硬盘」两个文件夹，都备份过一回
    static func two() async throws -> Two {
        let setup = try await BackupSchedulerTests.setup()
        let otherDisk = try BackupTests.temporary("旧硬盘")
        let added = try await setup.backups.addFolder(path: otherDisk.path, name: "旧硬盘")
        let other = try #require(added.destinations.first { $0.name == "旧硬盘" }?.id)
        _ = try await setup.backups.start()
        await setup.backups.finish()
        return Two(setup: setup, other: other, otherDisk: otherDisk)
    }

    /// 拿这个密码打开那份备份，回 restic 的退出码（0 打得开，12 密码不对）
    static func opens(_ repository: URL, _ password: String) async throws -> Int32 {
        let restic = Restic(program: try BackupTests.restic(), cache: try BackupTests.temporary("缓存"))
        return try await restic.run(["cat", "config"], repository: repository.path, password: password).code
    }

    static func versions(_ repository: URL, _ password: String) async throws -> Int {
        let restic = Restic(program: try BackupTests.restic(), cache: try BackupTests.temporary("缓存"))
        let listed = try await restic.run(["snapshots"], repository: repository.path, password: password, keep: true)
        return Restic.snapshots(listed.output)?.count ?? -1
    }

    static func row(_ setup: BackupSchedulerTests.Setup, _ id: String) async throws -> BackupAPI.Destination {
        try #require(try await setup.backups.state().destinations.first { $0.id == id })
    }

    @Test("连着的当场换成新的，以前的备份都在；没连着的记着还是旧密码、照样看得到历史版本，插回来备份前自动换成新的")
    func change() async throws {
        let two = try await Self.two()
        let backups = two.setup.backups
        let secrets = await backups.secrets
        let away = two.otherDisk.appending(path: "拔掉了")
        try FileManager.default.moveItem(at: two.otherRepository, to: away)

        let started = try await backups.changePassword(old: BackupTests.password, new: Self.new)
        #expect(started.running?.phase == .password, "马上回：正在换")
        await backups.finish()
        #expect(try secrets.key(for: Backups.account) == Self.new, "钥匙串里换成新的了")
        #expect(try await Self.opens(two.repository, BackupTests.password) == Restic.Code.wrongPassword, "防：连着的那份旧密码还打得开")
        #expect(try await Self.opens(two.repository, Self.new) == 0)
        #expect(try await Self.versions(two.repository, Self.new) == 1, "以前的备份用新密码都打得开")
        #expect(try await Self.row(two.setup, two.setup.id).oldPassword == false)
        #expect(try await Self.row(two.setup, two.other).oldPassword == true, "防：没连着的不说，插回来备份才发现密码对不上")
        #expect(try secrets.key(for: Backups.oldAccount(two.other)) == BackupTests.password)

        // 插回来：还没换时历史版本照样看得到（用它的旧密码）
        try FileManager.default.moveItem(at: away, to: two.otherRepository)
        #expect(try await backups.history(id: two.other).versions.count == 1)
        // 下一回备份：先换成新的，再备份
        _ = try await backups.start()
        await backups.finish()
        let row = try await Self.row(two.setup, two.other)
        #expect(row.oldPassword == false && row.lastResult == .ok, "\(row)")
        #expect(try secrets.key(for: Backups.oldAccount(two.other)) == nil, "换好了：记着的旧密码删掉")
        #expect(try await Self.opens(two.otherRepository, BackupTests.password) == Restic.Code.wrongPassword)
        #expect(try await Self.versions(two.otherRepository, Self.new) == 2, "换完接着备份了")
    }

    @Test("半路退出：那里其实已经换好了、还记着旧密码，下回备份认得出、不当成没换成")
    func interrupted() async throws {
        let two = try await Self.two()
        let backups = two.setup.backups
        let secrets = await backups.secrets
        _ = try await backups.changePassword(old: BackupTests.password, new: Self.new)
        await backups.finish()
        // 像是 restic 换好了、还没来得及删记着的旧密码就退出了
        try secrets.setKey(BackupTests.password, for: Backups.oldAccount(two.setup.id))
        #expect(try await Self.row(two.setup, two.setup.id).oldPassword)
        _ = try await backups.start()
        await backups.finish()
        let row = try await Self.row(two.setup, two.setup.id)
        #expect(row.oldPassword == false && row.lastResult == .ok, "\(row)")
        #expect(try await Self.versions(two.repository, Self.new) == 2)
    }

    @Test("旧密码不对、新的太短、和旧的一样、正在备份时：不改，说为什么；移除目的地时记着的旧密码一起删")
    func refused() async throws {
        let two = try await Self.two()
        let backups = two.setup.backups
        let secrets = await backups.secrets
        let refused: [(String, String, Rejection)] = [
            ("wrong horse battery", Self.new, .badRequest("旧密码错误")),
            (BackupTests.password, "short", .badRequest("新密码至少需要 8 个字符")),
            (BackupTests.password, BackupTests.password, .badRequest("新密码不能与旧密码相同")),
        ]
        for (old, new, rejection) in refused {
            await #expect(throws: rejection) { _ = try await backups.changePassword(old: old, new: new) }
        }
        _ = try await backups.start()
        await #expect(throws: Rejection(status: 409, message: "正在备份，请在备份完成后再更改密码")) {
            _ = try await backups.changePassword(old: BackupTests.password, new: Self.new)
        }
        await backups.finish()
        #expect(try secrets.key(for: Backups.account) == BackupTests.password, "没改")
        #expect(try await Self.opens(two.repository, BackupTests.password) == 0)

        try FileManager.default.moveItem(at: two.otherRepository, to: two.otherDisk.appending(path: "拔掉了"))
        _ = try await backups.changePassword(old: BackupTests.password, new: Self.new)
        await backups.finish()
        #expect(try secrets.hasKey(for: Backups.oldAccount(two.other)))
        _ = try await backups.remove(id: two.other)
        #expect(try secrets.hasKey(for: Backups.oldAccount(two.other)) == false, "防：移除了，旧密码还留在钥匙串里")
    }

    @Test("接口：改密码马上回、在换的时候再改说正在换；写错说哪一项") func routes() async throws {
        let agent = try await BackupTests.start()
        defer { agent.stop() }
        _ = try await BackupTests.post(agent, BackupAPI.password, ["password": .string(BackupTests.password)])
        _ = try await BackupTests.addFolder(agent, try BackupTests.temporary("T7"), name: "T7")
        let refused: [([String: JSONValue], String)] = [
            (["old": .int(1), "new": .string(Self.new)], "old 要写成一段字"),
            (["old": .string(BackupTests.password)], "new 要写成一段字"),
            (["old": .string("wrong horse battery"), "new": .string(Self.new)], "旧密码错误"),
            (["old": .string(BackupTests.password), "new": .string(Self.new), "again": .string(Self.new)], "不认识的一项：again"),
        ]
        for (body, said) in refused {
            let reply = try await BackupTests.post(agent, BackupAPI.changePassword, body)
            #expect(reply.status == 400 && reply.body["error"].string == said, "\(body) → \(reply.body)")
        }
        let changed = try await BackupTests.post(agent, BackupAPI.changePassword, ["old": .string(BackupTests.password), "new": .string(Self.new)])
        #expect(changed.status == 200 && changed.body["running"]["phase"].string == "password", "\(changed.body)")
        let again = try await BackupTests.post(agent, BackupAPI.changePassword, ["old": .string(Self.new), "new": .string("third horse battery")])
        #expect(again.status == 409 && again.body["error"].string == "正在更换备份密码，请在更换完成后再试", "\(again.body)")
        await agent.agent.backups.finish()
        #expect(try await BackupTests.state(agent).destinations.first?.oldPassword == false)
    }
}
