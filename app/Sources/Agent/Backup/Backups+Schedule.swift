import Foundation
import Shared

// 设置「备份」里的「什么时候备份」、好久没备份成的提醒、历史版本（第 1 段第 29 张工单）。
// 规矩存在核心库的设置里（BackupAPI.Schedule），怎么算到没到时候在 BackupSchedule；到时候的目的地经 start(only:) 备份，和「立即备份」同一条路、一次只做一回。
// 好久没备份成的，每个目的地一回只通知一次（记下通知的时间；备份成了以后再出事再通知）；正在补备份的先不通知，补也没成再通知（第 43 张）；
// 自动做的恢复演练没通过的也一样（第 30 张）。
extension Backups {
    /// 改什么时候自动备份：每隔几小时只能是 BackupAPI.Schedule.everyHours 里的，几点是 0～23
    func setSchedule(_ schedule: BackupAPI.Schedule) async throws -> BackupAPI.Backup {
        guard BackupAPI.Schedule.everyHours.contains(schedule.hours) else {
            throw Rejection.badRequest("备份间隔只能为 \(BackupAPI.Schedule.everyHours.map(String.init).joined(separator: "、")) 小时")
        }
        guard (0...23).contains(schedule.hour) else { throw Rejection.badRequest("每天的备份时间应为 0～23 点") }
        try await library.setBackupSchedule(schedule)
        return try await state()
    }

    /// 自动备份看一回：设了密码、到时候的目的地（BackupSchedule.due）开始备份；正在备份就等下一回。回开始备份了哪几个
    func automatic() async throws -> [String] {
        guard !busy, !RestoreRecord.restoring(library.root), try secrets.hasKey(for: Self.account) else { return [] }
        let schedule = try await library.backupSchedule()
        let machine = machine()
        let calendar = calendar()
        let due = try await library.backupDestinations().filter { destination in
            BackupSchedule.due(destination.past, reachable: Self.reachable(destination), schedule, machine, calendar: calendar)
        }
        guard !due.isEmpty else { return [] }
        _ = try await start(only: Set(due.map(\.id)))
        return due.map(\.id)
    }

    /// 好久没备份成、恢复演练没通过、本机有文件丢了或坏了，还没通知过的，记下这回通知了，回给人看的几句（BackupScheduler 发系统通知）
    func newWarnings() async throws -> [String] {
        // 还原期间不说好久没备份成（还原完马上就接着备份）
        if RestoreRecord.restoring(library.root) { return [] }
        let schedule = try await library.backupSchedule()
        let now = library.now()
        var said: [String] = []
        for destination in try await library.backupDestinations() where BackupSchedule.stale(destination.past, schedule, now: now) {
            if let warned = destination.warnedAt, warned >= destination.past.since { continue }
            // 正在补的先不说：隔几天打开电脑，补备份刚开始时上次成功还是几天前，一会儿就成了（第 43 张工单）。补也没成，下一回看的时候再说
            if backingUp.contains(destination.id) { continue }
            try await library.recordBackupWarned(id: destination.id)
            said.append(Self.warning(destination, reachable: Self.reachable(destination)))
        }
        for destination in try await library.backupDestinations() {
            guard let drill = destination.drill, !drill.ok else { continue }
            if let warned = destination.drillWarnedAt, warned >= drill.at { continue }
            try await library.recordBackupDrillWarned(id: destination.id)
            said.append("「\(destination.name)」恢复演练未通过\(drill.message.map { "：\($0)" } ?? "")")
        }
        // 备份整理第 08 张：比差异时发现的，趁备份里还有、提醒去恢复；同一批只说一回，又有新的再说
        let broken = try await library.tellAnomalies()
        if broken > 0 { said.append("\(broken) 条收藏的文件丢失或损坏，并非在 himind 中删除，可在设置「备份」中整理备份、从备份恢复") }
        return said
    }

    /// 「「T7」已经 3 天没备份成了：外接硬盘没连上」
    static func warning(_ destination: BackupRecords.Destination, reachable: Bool) -> String {
        let days = Int(BackupSchedule.staleAfter / 86_400)
        let why = !reachable ? "外接硬盘未连接，连接后将自动备份" : (destination.lastResult == .failed ? (destination.lastMessage ?? "") : "")
        return "「\(destination.name)」已 \(days) 天未成功备份\(why.isEmpty ? "" : "：\(why)")"
    }

    /// 外接硬盘的连着没有；服务器、对象存储不先去问，算连着
    static func reachable(_ destination: BackupRecords.Destination) -> Bool {
        destination.kind != .folder || reachable(destination.location)
    }

    /// 下次大约什么时候自动备份（连着的目的地里最早的；没有连着的、只手动的没有）
    func nextAt(_ destinations: [BackupRecords.Destination], _ schedule: BackupAPI.Schedule) -> Date? {
        let calendar = calendar()
        return destinations.filter(Self.reachable).compactMap { BackupSchedule.next($0.past, schedule, calendar: calendar) }.min()
    }

    /// 一个目的地里有哪几份（历史版本），新的在前；连不上说为什么
    func history(id: String) async throws -> BackupAPI.History {
        guard let password = try self.password(for: id) else { throw Rejection.badRequest("请先设置备份密码") }
        guard let destination = try await library.backupDestinations().first(where: { $0.id == id }) else { throw Rejection(status: 404, message: "此备份位置不存在") }
        if destination.kind == .folder, !Self.reachable(destination.location) {
            throw Rejection.badRequest("找不到 \(destination.location)：外接硬盘未连接，请连接后再查看")
        }
        let target: Restic.Target, place: BackupRemote.Place?
        switch await self.target(of: destination) {
        case .failure(let invalid): throw Rejection.badRequest(invalid.message)
        case .success(let found): (target, place) = found
        }
        let finished = try await restic.run(["snapshots"] + Self.everyLibrary, target: target, password: password, keep: true,
                                            quick: place == nil ? nil : Self.patience)
        if let place {
            if let retried = finished.retried { throw Rejection.badRequest(BackupRemote.explain(retried, place).message) }
            if finished.timedOut { throw Rejection.badRequest(BackupRemote.tooSlow(place, seconds: Int(Self.patience)).message) }
        }
        guard finished.code == 0, let versions = Restic.snapshots(finished.output) else {
            throw Rejection.badRequest(finished.said.isEmpty ? "restic 退出码 \(finished.code)" : finished.said)  // 网页在前面加「读取失败：」
        }
        let tag = try await ownTag()
        let mine = versions.filter { $0.isOrdinary && Self.isOwn($0, tag: tag, unclaimed: destination.unclaimed) }.compactMap(\.version)
        return BackupAPI.History(versions: mine.sorted { $0.time > $1.time })
    }
}

extension BackupRecords.Destination {
    /// 给 BackupSchedule 算的来历
    var past: BackupSchedule.Past { .init(addedAt: addedAt, okAt: lastOkAt, triedAt: triedAt) }
}
