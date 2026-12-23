import Foundation
import Shared

// 自动备份（第 1 段第 29 张工单）：每分钟看一回（BackupSchedule 的规矩），到时候的目的地交给 Backups 备份（和「立即备份」同一条路，一次只做一回）；
// 好久没备份成的目的地发一回系统通知（设置里那一行标黄，照同一条规矩算）。这台电脑多久没人动、插没插电由 machine 回，检查里换成假的；
// 时间用资料库的时钟（检查里也是假的），备份记下的时间和这里算的对得上。
actor BackupScheduler {
    private let backups: Backups
    private let notifier: any BackupNotifier
    private let every: Duration
    private var loop: Task<Void, Never>?

    init(backups: Backups, notifier: any BackupNotifier, every: Duration = .seconds(60)) {
        self.backups = backups
        self.notifier = notifier
        self.every = every
    }

    /// 开始每隔 every 看一回（后台一开起来就开始）
    func resume() {
        guard loop == nil else { return }
        let every = every
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.tick()
                try? await Task.sleep(for: every)
            }
        }
    }

    func stop() {
        loop?.cancel()
        loop = nil
    }

    /// 看一回：到时候的开始备份；好久没备份成、还没通知过的通知一回。回这回开始备份了哪几个（检查用）
    @discardableResult
    func tick() async -> [String] {
        // 「整理备份」里定了恢复、还没做完的先接着做（备份整理第 05 张）；做完它自己会备份一回
        _ = try? await backups.continueTidy()
        let started = (try? await backups.automatic()) ?? []
        for warning in (try? await backups.newWarnings()) ?? [] {
            await notifier.notify(title: "himind 备份", body: warning)
        }
        return started
    }
}
