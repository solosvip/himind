import Foundation
import Shared
import Testing
@testable import Agent

// 自动备份真跑一遍（第 1 段第 29 张工单）：资料库的时钟、这台电脑多久没人动、插没插电都是假的，restic 是真的、备份到临时文件夹。
// 看：按点备份、刚加的不马上备份；硬盘拔了跳过不记失败、插回来马上补；只在插电时；3 天没备份成通知一回、备份成了以后再出事再通知；
// 每周清一回过期的旧版本，留下的照规矩（restic 自己的规矩，这里看 himind 交给它的参数对、分组对）；历史版本新的在前；接口能改规矩、看历史版本。
@Suite struct BackupSchedulerTests {
    /// 假的「现在」和这台电脑的样子
    final class FakeMachine: @unchecked Sendable {
        private let lock = NSLock()
        private var now: Date
        private var idle: TimeInterval = 0
        private var power = true

        init(_ now: Date) { self.now = now }
        var time: Date { lock.withLock { now } }
        var machine: BackupSchedule.Machine { lock.withLock { .init(now: now, idle: idle, onPower: power) } }
        func pass(hours: Double) { lock.withLock { now = now.addingTimeInterval(hours * 3600) } }
        func plug(_ on: Bool) { lock.withLock { power = on } }
    }

    final class Notes: BackupNotifier, @unchecked Sendable {
        private let lock = NSLock()
        private var said: [String] = []
        var all: [String] { lock.withLock { said } }
        func notify(title: String, body: String) async { lock.withLock { said.append(body) } }
    }

    struct Setup {
        let fake: FakeMachine
        let library: Library
        let backups: Backups
        let scheduler: BackupScheduler
        let notes: Notes
        let disk: URL
        let id: String
    }

    /// 资料库、设好密码的备份、一个外接硬盘（临时文件夹）；从真的现在算起
    static func setup() async throws -> Setup {
        let fake = FakeMachine(Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down)))  // 整秒：存进库再读回来一样
        let root = try BackupTests.temporary("资料库")
        let library = try Library(root: root, now: { fake.time })
        let secrets = MemorySecrets()
        try secrets.setKey(BackupTests.password, for: Backups.account)
        let backups = Backups(library: library, secrets: secrets, program: try BackupTests.restic(), machine: { fake.machine })
        let notes = Notes()
        let disk = try BackupTests.temporary("T7")
        let added = try await backups.addFolder(path: disk.path, name: "T7")
        return Setup(fake: fake, library: library, backups: backups, scheduler: BackupScheduler(backups: backups, notifier: notes, every: .seconds(3600)),
                     notes: notes, disk: disk, id: try #require(added.destinations.first?.id))
    }

    /// 看一回，有开始备份的等它做完
    static func tick(_ setup: Setup) async -> [String] {
        let started = await setup.scheduler.tick()
        await setup.backups.finish()
        return started
    }

    static func only(_ setup: Setup) async throws -> BackupAPI.Destination {
        try #require(try await setup.backups.state().destinations.first)
    }

    @Test("按点备份、刚加的不马上备份；硬盘拔了跳过不记失败，插回来马上补；只在插电时；3 天没备份成通知一回，成了以后再出事再通知")
    func schedule() async throws {
        let setup = try await Self.setup()
        let repository = setup.disk.appending(path: BackupAPI.folderName)
        let away = setup.disk.appending(path: "拔掉了")
        #expect(await Self.tick(setup) == [], "刚加的：不马上自己开始传")
        setup.fake.pass(hours: 0.5)
        #expect(await Self.tick(setup) == [])
        setup.fake.pass(hours: 0.6)
        #expect(await Self.tick(setup) == [setup.id], "加上以后过了 1 小时：自动备份")
        var row = try await Self.only(setup)
        #expect(row.lastResult == .ok && row.lastOkAt == setup.fake.time)
        let first = setup.fake.time
        setup.fake.pass(hours: 0.5)
        #expect(await Self.tick(setup) == [], "离上次半小时：不备份")
        #expect(try await setup.backups.state().nextAt == first.addingTimeInterval(3600))

        // 硬盘拔了：到点也跳过，不记「没备份成」；插回来马上补
        try FileManager.default.moveItem(at: repository, to: away)
        setup.fake.pass(hours: 2)
        #expect(await Self.tick(setup) == [])
        row = try await Self.only(setup)
        #expect(row.lastAt == first && row.lastResult == .ok, "拔着时自动备份不记失败（防：每小时记一回红字）")
        #expect(try await setup.backups.state().nextAt == nil, "没有连着的目的地：不说下次几点")
        try FileManager.default.moveItem(at: away, to: repository)
        #expect(await Self.tick(setup) == [setup.id], "插回来：马上补")

        // 只在插电时：用电池时不备份，插上电补；网页那边看得到在用电池
        _ = try await setup.backups.setSchedule(.init(mode: .hours, onlyOnPower: true))
        setup.fake.pass(hours: 1.5)
        setup.fake.plug(false)
        #expect(await Self.tick(setup) == [])
        #expect(try await setup.backups.state().onBattery)
        setup.fake.plug(true)
        #expect(await Self.tick(setup) == [setup.id])
        _ = try await setup.backups.setSchedule(.standard)

        // 3 天没备份成：通知一回，再看还是那一回；设置里那一行标着
        try FileManager.default.moveItem(at: repository, to: away)
        setup.fake.pass(hours: 71)
        #expect(await Self.tick(setup) == [])
        #expect(setup.notes.all.isEmpty, "还没到 3 天")
        setup.fake.pass(hours: 1.1)
        _ = await Self.tick(setup)
        #expect(setup.notes.all == ["「T7」已 3 天未成功备份：外接硬盘未连接，连接后将自动备份"])
        #expect(try await Self.only(setup).stale)
        setup.fake.pass(hours: 5)
        _ = await Self.tick(setup)
        #expect(setup.notes.all.count == 1, "通知只发一回（防：每分钟弹一个）")
        try FileManager.default.moveItem(at: away, to: repository)
        #expect(await Self.tick(setup) == [setup.id])
        #expect(try await Self.only(setup).stale == false, "备份成了：不再标着")
        try FileManager.default.moveItem(at: repository, to: away)
        setup.fake.pass(hours: 73)
        _ = await Self.tick(setup)
        #expect(setup.notes.all.count == 2, "成过以后又 3 天没成：再通知一回")

        // 只手动：到点不备份，也不通知
        try FileManager.default.moveItem(at: away, to: repository)
        _ = try await setup.backups.setSchedule(.init(mode: .manual))
        setup.fake.pass(hours: 200)
        #expect(await Self.tick(setup) == [])
        #expect(setup.notes.all.count == 2)
        #expect(try await setup.backups.state().nextAt == nil)
    }

    @Test("隔几天打开电脑：正在补备份时不通知「好久没备份成」，补成了就不通知；补也没成，下一回看的时候通知一回（第 43 张工单）")
    func catchUp() async throws {
        let setup = try await Self.setup()
        let keys = setup.disk.appending(path: BackupAPI.folderName).appending(path: "keys")
        setup.fake.pass(hours: 1.1)
        #expect(await Self.tick(setup) == [setup.id])
        // 合上 4 天再打开：这一回马上补，补成了
        setup.fake.pass(hours: 96)
        #expect(await Self.tick(setup) == [setup.id])
        #expect(try await Self.only(setup).lastResult == .ok)
        #expect(setup.notes.all.isEmpty, "防：补备份刚开始就弹「3 天没备份成了」，一会儿就成了")
        // 再合上 4 天，这回补也没成（硬盘连着，那里的备份打不开：钥匙不见了）
        try FileManager.default.moveItem(at: keys, to: setup.disk.appending(path: "钥匙挪开"))
        try FileManager.default.createDirectory(at: keys, withIntermediateDirectories: true)
        setup.fake.pass(hours: 96)
        #expect(await Self.tick(setup) == [setup.id])
        let failed = try await Self.only(setup)
        #expect(failed.lastResult == .failed)
        #expect(setup.notes.all.isEmpty, "这一回正在补：先不说")
        setup.fake.pass(hours: 0.1)
        #expect(await Self.tick(setup) == [], "没成的隔 1 小时再试")
        #expect(setup.notes.all == ["「T7」已 3 天未成功备份：\(failed.lastMessage ?? "")"], "补也没成：下一回看的时候通知一回")
    }

    @Test("每周清一回过期的旧版本：最近 24 个钟头各留一份……照规矩留，最老的一份留着；资料库挪过地方也算同一串；历史版本新的在前")
    func prune() async throws {
        let setup = try await Self.setup()
        let repository = setup.disk.appending(path: BackupAPI.folderName)
        // 十天前那一天 0 点到 23 点每小时一份、第二天 0 点 1 点各一份（26 份），在另一个文件夹里拍（路径不一样）
        let elsewhere = try BackupTests.temporary("别的地方")
        try Data("旧的".utf8).write(to: elsewhere.appending(path: "a.txt"))
        let day = Calendar.current.startOfDay(for: Date().addingTimeInterval(-10 * 86_400))
        let times = (0..<26).map { day.addingTimeInterval(Double($0) * 3600) }
        let restic = Restic(program: try BackupTests.restic(), cache: try BackupTests.temporary("缓存"))
        let format = DateFormatter()
        format.dateFormat = "yyyy-MM-dd HH:mm:ss"
        format.locale = Locale(identifier: "en_US_POSIX")
        let tag = try await setup.backups.ownTag()
        // 第一份单独拍，其余 4 份 4 份地拍（待定第 134 张）：缓存是空的时几个 restic 同时打开它，一个刚建出缓存里的 version 文件、还没写进去，
        // 另一个读到空的，「unable to open cache: readVersion」退出码 1（restic 0.19.1 自己的毛病，本机 4 个同时开新缓存 100 回里 3 回）。
        // 第一份把缓存建好，之后同时开就不会了；不一下子起 26 个，机器挤时也不拖。没成时带上 restic 的原话
        let batches = [0..<1] + stride(from: 1, to: times.count, by: 4).map { $0..<min($0 + 4, times.count) }
        for batch in batches {
            try await withThrowingTaskGroup(of: Restic.Finished.self) { group in
                for time in times[batch] {
                    let stamp = format.string(from: time)
                    group.addTask {
                        try await restic.run(["backup", elsewhere.path, "--host", Backups.host, "--tag", "himind", "--tag", tag, "--time", stamp],
                                             repository: repository.path, password: BackupTests.password)
                    }
                }
                for try await done in group {
                    #expect(done.code == 0, "restic 没成：\(done.said)｜\(done.complaints.joined(separator: "｜"))")
                }
            }
        }
        #expect(try await setup.backups.history(id: setup.id).versions.count == 26)

        // 加上以后过了 8 天：自动备份一回，接着清
        setup.fake.pass(hours: 8 * 24)
        #expect(await Self.tick(setup) == [setup.id])
        let record = try #require(try await setup.library.backupDestinations().first)
        #expect(record.prunedAt == setup.fake.time, "清过的时间记下了（下回一周以后再清）")
        let versions = try await setup.backups.history(id: setup.id).versions
        // 最近的 24 个钟头：这回的一份 + 第二天那两份 + 十天前 3 点到 23 点那 21 份；每天、每周、每月最晚的一份都在里面。
        // 再加最老的那一份（十天前 0 点）：restic 的规矩，某一条要留 30 天、实际只有 3 天的，最老的那份也留着。十天前 1、2 点那两份清掉了。
        // 分组照电脑名和标签：要是照路径分，这 26 份自成一串，只会清掉 1 点那一份（防：资料库挪过地方，旧的一串永远不清）
        #expect(versions.count == 25, "\(versions.map(\.time))")
        let kept = Set(versions.map(\.time))
        #expect(kept.contains(times[0]) && !kept.contains(times[1]) && !kept.contains(times[2]) && times[3...].allSatisfy(kept.contains))
        #expect(versions.map(\.time) == versions.map(\.time).sorted(by: >), "新的在前")
        #expect(versions.first?.files ?? 0 > 0)
    }

    @Test("接口：改什么时候自动备份、看历史版本；写错了说是哪一项") func routes() async throws {
        let agent = try await BackupTests.start()
        defer { agent.stop() }
        #expect(try await BackupTests.state(agent).schedule == .standard)
        _ = try await BackupTests.post(agent, BackupAPI.password, ["password": .string(BackupTests.password)])
        let changed = try await BackupTests.post(agent, BackupAPI.schedule, ["mode": .string("daily"), "hours": .int(1), "hour": .int(3), "only_on_power": .bool(true)])
        #expect(changed.status == 200, "\(changed.body)")
        #expect(try await BackupTests.state(agent).schedule == BackupAPI.Schedule(mode: .daily, hours: 1, hour: 3, onlyOnPower: true))
        let refused: [([String: JSONValue], String)] = [
            (["mode": .string("weekly"), "hours": .int(1), "hour": .int(3), "only_on_power": .bool(false)], "mode 要是 hours、daily、idle 或者 manual"),
            (["mode": .string("hours"), "hours": .int(5), "hour": .int(3), "only_on_power": .bool(false)], "备份间隔只能为 1、2、3、6、12 小时"),
            (["mode": .string("daily"), "hours": .int(1), "hour": .int(24), "only_on_power": .bool(false)], "每天的备份时间应为 0～23 点"),
            (["mode": .string("daily"), "hours": .int(1), "hour": .string("3"), "only_on_power": .bool(false)], "hour 要写成整数"),
            (["mode": .string("daily"), "hours": .int(1), "hour": .int(3)], "only_on_power 要写成 true 或者 false"),
            (["mode": .string("daily"), "hours": .int(1), "hour": .int(3), "only_on_power": .bool(false), "at": .int(1)], "不认识的一项：at"),
        ]
        for (body, said) in refused {
            let reply = try await BackupTests.post(agent, BackupAPI.schedule, body)
            #expect(reply.status == 400 && reply.body["error"].string == said, "\(body) → \(reply.body)")
        }
        #expect(try await BackupTests.state(agent).schedule.hour == 3, "写错了什么都不改")

        let disk = try BackupTests.temporary("T7")
        let added = try await BackupTests.addFolder(agent, disk)
        let id = try #require(try WindowAPI.decoder.decode(BackupAPI.Backup.self, from: added.data).destinations.first?.id)
        _ = try await BackupTests.backUp(agent)
        let history = try await BackupTests.post(agent, BackupAPI.history, ["id": .string(id)])
        let versions = try WindowAPI.decoder.decode(BackupAPI.History.self, from: history.data).versions
        #expect(history.status == 200 && versions.count == 1, "\(history.body)")
        let missing = try await BackupTests.post(agent, BackupAPI.history, ["id": .string("nope")])
        #expect(missing.status == 404)
        try FileManager.default.moveItem(at: disk.appending(path: BackupAPI.folderName), to: disk.appending(path: "挪开"))
        let unplugged = try await BackupTests.post(agent, BackupAPI.history, ["id": .string(id)])
        #expect(unplugged.status == 400 && (unplugged.body["error"].string ?? "").contains("外接硬盘未连接"), "\(unplugged.body)")
    }
}
