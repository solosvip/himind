import Foundation
import Shared

// 什么时候自动备份（第 1 段第 29 张工单，施工地图「这一版先支持哪些备份目的地」）：只算、不动手。
// 给它一个目的地的来历（什么时候加的、上次成功、上次试）、设的规矩和这台电脑现在怎样（几点、多久没人动、插没插电），
// 回它该不该备份、下次大约几点、是不是好久没备份成了。BackupScheduler 每分钟问一回；时间、空闲、电源都是传进来的，检查里换成假的。
// 规矩：
// - 从上次成功算（还没成功过从添加的时间算）：每隔几小时的，过了那么久就该备份；每天几点的，上次成功在最近一个那个点之前就该备份
//   （电脑睡着错过了，醒来就补）；电脑空闲时的，离上次过了 1 小时、10 分钟没人动键盘鼠标就备份，一直有人用也一天补一回；只手动的不自动备份。
// - 外接硬盘没连上就跳过、不记失败；连上时已经过了时间就马上补（下一回检查，最多等一分钟）。
// - 试过没成（连不上、钥匙不对）的，隔 1 小时再试，不每分钟去撞。
// - 勾了「只在插电时」：用电池时都不自动备份，插上电再补。点「立即备份」不管这些。
// - 3 天没备份成（还没成过从添加的时间算）算「好久没备份了」：设置里那一行标黄、系统通知一回；设成只手动的不算（是用户自己不让自动备份）。
// - 过期的旧版本每周清一回（BackupRetention），也从这里算到没到时候。
// - 恢复演练每月一回（第 30 张）：从上回演练算，还没演练过从添加的时间算，到了就接在下一回成功的备份后面做。上回没通过的，设置里那一行也标黄。
enum BackupSchedule {
    /// 没成的隔多久再试
    static let retryAfter: TimeInterval = 3600
    /// 多久没人动键盘鼠标算空闲
    static let idleAfter: TimeInterval = 10 * 60
    /// 空闲时备份的：两回之间至少隔多久、最多隔多久（一直有人用也补一回）
    static let idleGap: TimeInterval = 3600
    static let idleAtMost: TimeInterval = 24 * 3600
    /// 多久没备份成算好久没备份了
    static let staleAfter: TimeInterval = 3 * 24 * 3600
    /// 隔多久清一回过期的旧版本
    static let pruneEvery: TimeInterval = 7 * 24 * 3600
    /// 隔多久做一回恢复演练
    static let drillEvery: TimeInterval = 30 * 24 * 3600

    /// 这台电脑现在怎样
    struct Machine: Equatable, Sendable {
        var now: Date
        /// 多久没人动键盘鼠标了
        var idle: TimeInterval
        /// 插着电（台式机一直是）
        var onPower: Bool
    }

    /// 一个目的地的来历
    struct Past: Equatable, Sendable {
        var addedAt: Date
        /// 上次备份成（含有些文件读不到的）
        var okAt: Date?
        /// 上次真去备份了（外接硬盘没连上那回不算）
        var triedAt: Date?

        /// 从这里算起：上次成功，还没成功过是添加的时候
        var since: Date { okAt ?? addedAt }
    }

    /// 下次该备份的时候（早于现在就是该备份了）；只手动的没有。空闲时备份的是最早可以的时候，到时候还要看电脑空不空
    static func next(_ past: Past, _ schedule: BackupAPI.Schedule, calendar: Calendar) -> Date? {
        let planned: Date?
        switch schedule.mode {
        case .manual: return nil
        case .hours: planned = past.since.addingTimeInterval(TimeInterval(schedule.hours) * 3600)
        case .idle: planned = past.since.addingTimeInterval(idleGap)
        case .daily:
            planned = calendar.nextDate(after: past.since, matching: DateComponents(hour: schedule.hour, minute: 0, second: 0), matchingPolicy: .nextTime)
        }
        guard let planned else { return nil }
        // 上次成功以后又试过、没成：离那回至少隔 retryAfter
        if let tried = past.triedAt, tried > past.since { return max(planned, tried.addingTimeInterval(retryAfter)) }
        return planned
    }

    /// 现在该不该自动备份它
    static func due(_ past: Past, reachable: Bool, _ schedule: BackupAPI.Schedule, _ machine: Machine, calendar: Calendar) -> Bool {
        guard reachable, machine.onPower || !schedule.onlyOnPower, let at = next(past, schedule, calendar: calendar), machine.now >= at else { return false }
        guard schedule.mode == .idle else { return true }
        return machine.idle >= idleAfter || machine.now >= past.since.addingTimeInterval(idleAtMost)
    }

    /// 好久没备份成了（设置里标黄、通知）
    static func stale(_ past: Past, _ schedule: BackupAPI.Schedule, now: Date) -> Bool {
        schedule.mode != .manual && now >= past.since.addingTimeInterval(staleAfter)
    }

    /// 该清一回过期的旧版本了（从上次清算起；还没清过从添加的时候算）
    static func pruneDue(addedAt: Date, prunedAt: Date?, now: Date) -> Bool {
        now >= (prunedAt ?? addedAt).addingTimeInterval(pruneEvery)
    }

    /// 该做一回恢复演练了（从上回演练算；还没演练过从添加的时候算）
    static func drillDue(addedAt: Date, drilledAt: Date?, now: Date) -> Bool {
        now >= (drilledAt ?? addedAt).addingTimeInterval(drillEvery)
    }
}
