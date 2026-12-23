import Foundation
import Shared
import Testing
@testable import Agent

// 自动备份的规矩（第 1 段第 29 张工单，BackupSchedule）：时间、空闲、电源都是假的，一条条看。还有说备份怎样的那一句、restic 历史版本的读法。
struct BackupScheduleTests {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }()

    /// 2026-11-19 10:00（上海）起，过了多少小时
    static func at(_ hours: Double) -> Date {
        Date(timeIntervalSince1970: 1_795_053_600).addingTimeInterval(hours * 3600)
    }

    static func machine(_ hours: Double, idle: TimeInterval = 0, power: Bool = true) -> BackupSchedule.Machine {
        .init(now: at(hours), idle: idle, onPower: power)
    }

    static func due(_ past: BackupSchedule.Past, _ schedule: BackupAPI.Schedule = .standard, at hours: Double, reachable: Bool = true,
                    idle: TimeInterval = 0, power: Bool = true) -> Bool {
        BackupSchedule.due(past, reachable: reachable, schedule, machine(hours, idle: idle, power: power), calendar: calendar)
    }

    @Test("10:00 这个时刻对得上（下面都从它算）") func anchor() {
        #expect(Self.calendar.dateComponents([.year, .month, .day, .hour], from: Self.at(0)) == DateComponents(year: 2026, month: 11, day: 19, hour: 10))
    }

    @Test("每隔几小时：从上次成功算，还没成过从添加的时候算；刚加的不马上备份（防：一加上就自己开始传，和点立即备份撞在一起）")
    func everyHours() {
        let fresh = BackupSchedule.Past(addedAt: Self.at(0))
        #expect(!Self.due(fresh, at: 0.5))
        #expect(Self.due(fresh, at: 1))
        let done = BackupSchedule.Past(addedAt: Self.at(-100), okAt: Self.at(0), triedAt: Self.at(0))
        #expect(!Self.due(done, at: 0.99))
        #expect(Self.due(done, at: 1))
        let three = BackupAPI.Schedule(mode: .hours, hours: 3)
        #expect(!Self.due(done, three, at: 2.9))
        #expect(Self.due(done, three, at: 3))
        #expect(BackupSchedule.next(done, three, calendar: Self.calendar) == Self.at(3))
    }

    @Test("外接硬盘没连上就跳过；连上时已经过了时间马上补（防：硬盘一直插着才备份，拔过一回就等下一个整点）")
    func unplugged() {
        let done = BackupSchedule.Past(addedAt: Self.at(-100), okAt: Self.at(0), triedAt: Self.at(0))
        #expect(!Self.due(done, at: 5, reachable: false))
        #expect(Self.due(done, at: 5.01, reachable: true))
        // 拔着时点过立即备份（记了「没连上」，但没真去备份）：不挡连上以后马上补
        #expect(Self.due(.init(addedAt: Self.at(-100), okAt: Self.at(0), triedAt: Self.at(0)), at: 1.2))
    }

    @Test("没成的隔 1 小时再试，不每分钟去撞（防：钥匙错了一直连、一直写日志）") func retry() {
        let failed = BackupSchedule.Past(addedAt: Self.at(-100), okAt: Self.at(0), triedAt: Self.at(1))
        #expect(!Self.due(failed, at: 1.5))
        #expect(Self.due(failed, at: 2))
        #expect(BackupSchedule.next(failed, .standard, calendar: Self.calendar) == Self.at(2))
        // 每 6 小时的：没成的过 1 小时再试，不等 6 小时
        let six = BackupAPI.Schedule(mode: .hours, hours: 6)
        let sixFailed = BackupSchedule.Past(addedAt: Self.at(-100), okAt: Self.at(-10), triedAt: Self.at(-4))
        #expect(!Self.due(sixFailed, six, at: -3.5))
        #expect(Self.due(sixFailed, six, at: -3))
    }

    @Test("每天几点：上次成功在最近一个那个点之前就该备份；电脑睡着错过了，醒来就补") func daily() {
        let noon = BackupAPI.Schedule(mode: .daily, hour: 12)
        let morning = BackupSchedule.Past(addedAt: Self.at(-100), okAt: Self.at(-1), triedAt: Self.at(-1))  // 9:00 备份过
        #expect(!Self.due(morning, noon, at: 1.9))  // 11:54
        #expect(Self.due(morning, noon, at: 2))  // 12:00
        #expect(BackupSchedule.next(morning, noon, calendar: Self.calendar) == Self.at(2))
        let afterNoon = BackupSchedule.Past(addedAt: Self.at(-100), okAt: Self.at(2.5), triedAt: Self.at(2.5))  // 12:30 备份过
        #expect(!Self.due(afterNoon, noon, at: 25.9))
        #expect(Self.due(afterNoon, noon, at: 26))  // 明天 12:00
        // 明天中午电脑睡着，后天早上 8 点醒来：马上补
        #expect(Self.due(afterNoon, noon, at: 46))
        // 刚加的：等到下一个 12 点
        let fresh = BackupSchedule.Past(addedAt: Self.at(3))
        #expect(!Self.due(fresh, noon, at: 20))
        #expect(Self.due(fresh, noon, at: 26))
    }

    @Test("电脑空闲时：离上次过了 1 小时、10 分钟没人动；一直有人用也一天补一回") func idle() {
        let idle = BackupAPI.Schedule(mode: .idle)
        let done = BackupSchedule.Past(addedAt: Self.at(-100), okAt: Self.at(0), triedAt: Self.at(0))
        #expect(!Self.due(done, idle, at: 0.5, idle: 3600))
        #expect(!Self.due(done, idle, at: 2, idle: 9 * 60))
        #expect(Self.due(done, idle, at: 2, idle: 10 * 60))
        #expect(!Self.due(done, idle, at: 23.9, idle: 0))
        #expect(Self.due(done, idle, at: 24, idle: 0))
    }

    @Test("只手动：从不自动备份，也不说好久没备份成（是用户自己不让自动备份）") func manual() {
        let manual = BackupAPI.Schedule(mode: .manual)
        let old = BackupSchedule.Past(addedAt: Self.at(-1000), okAt: Self.at(-900))
        #expect(!Self.due(old, manual, at: 0, idle: 3600))
        #expect(BackupSchedule.next(old, manual, calendar: Self.calendar) == nil)
        #expect(!BackupSchedule.stale(old, manual, now: Self.at(0)))
        #expect(BackupSchedule.stale(old, .standard, now: Self.at(0)))
    }

    @Test("只在插电时：用电池时都不自动备份，插上电就补；没勾时用电池照样备份") func power() {
        let plug = BackupAPI.Schedule(mode: .hours, onlyOnPower: true)
        let done = BackupSchedule.Past(addedAt: Self.at(-100), okAt: Self.at(0), triedAt: Self.at(0))
        #expect(!Self.due(done, plug, at: 3, power: false))
        #expect(Self.due(done, plug, at: 3, power: true))
        #expect(Self.due(done, .standard, at: 3, power: false))
    }

    @Test("3 天没备份成：从上次成功算，还没成过从添加的时候算") func stale() {
        let done = BackupSchedule.Past(addedAt: Self.at(-1000), okAt: Self.at(0), triedAt: Self.at(70))
        #expect(!BackupSchedule.stale(done, .standard, now: Self.at(71.9)))
        #expect(BackupSchedule.stale(done, .standard, now: Self.at(72)))
        let never = BackupSchedule.Past(addedAt: Self.at(0))
        #expect(!BackupSchedule.stale(never, .standard, now: Self.at(71)))
        #expect(BackupSchedule.stale(never, .standard, now: Self.at(72)))
    }

    @Test("清过期旧版本一周一回，从上次清算起（还没清过从添加算）；留几份照规格") func prune() {
        #expect(!BackupSchedule.pruneDue(addedAt: Self.at(0), prunedAt: nil, now: Self.at(167)))
        #expect(BackupSchedule.pruneDue(addedAt: Self.at(0), prunedAt: nil, now: Self.at(168)))
        #expect(!BackupSchedule.pruneDue(addedAt: Self.at(0), prunedAt: Self.at(200), now: Self.at(367)))
        #expect(BackupAPI.keep.map { "\($0.0) \($0.1)" } == ["hourly 24", "daily 30", "weekly 12", "monthly 24"])
    }

    @Test("恢复演练一个月一回，从上回演练算起（还没演练过从添加算）") func drill() {
        #expect(!BackupSchedule.drillDue(addedAt: Self.at(0), drilledAt: nil, now: Self.at(30 * 24 - 1)))
        #expect(BackupSchedule.drillDue(addedAt: Self.at(0), drilledAt: nil, now: Self.at(30 * 24)))
        #expect(!BackupSchedule.drillDue(addedAt: Self.at(0), drilledAt: Self.at(1000), now: Self.at(1000 + 30 * 24 - 1)))
        #expect(BackupSchedule.drillDue(addedAt: Self.at(0), drilledAt: Self.at(1000), now: Self.at(1000 + 30 * 24)))
    }

    @Test("restic 的历史版本那一行读得出：时间带 9 位小数、时区；没有 summary 的也读") func snapshots() throws {
        let line = """
            [{"time":"2026-11-19T22:12:00.123456789+08:00","paths":["/x"],"hostname":"himind","tags":["himind"],"id":"aaaabbbbccccdddd","short_id":"aaaabbbb",\
            "summary":{"total_files_processed":12,"total_bytes_processed":3456}},{"time":"2026-11-18T08:00:00Z","id":"1111222233334444"}]
            """
        let versions = try #require(Restic.snapshots(["别的一行", line])).compactMap(\.version)
        #expect(versions.count == 2)
        #expect(versions[0] == BackupAPI.Version(id: "aaaabbbb", time: try #require(Restic.time("2026-11-19T14:12:00.123Z")), files: 12, bytes: 3456))
        #expect(versions[1].id == "11112222")
        #expect(versions[1].time == Date(timeIntervalSince1970: 1_794_988_800))
        #expect(Restic.snapshots(["不是 JSON"]) == nil)
    }
}
