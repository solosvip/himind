import Foundation
import Shared

// 改备份密码（第 1 段第 30 张工单的第三段；用户 2026-11-20 定：没连着的地方连上以后自动换）。
// 输旧密码、新密码：核对旧密码对了，钥匙串里马上换成新的，在后面一个个目的地叫 restic 换（key passwd：加一把新钥匙、删掉旧的，以前的备份都用新密码打开）。
// 没连着、没换成的目的地：钥匙串里另记着它的旧密码（oldAccount），设置里那一行写着还是旧密码；以后每次备份前先换，换成了删掉这一条，
// 没换成就用旧密码接着备份（备份不断）。换钥匙串之前先给每个目的地记下旧密码：半路退出也知道每个地方是哪个密码。
// 新密码只经 stdin 交给 restic（Restic.run 的 input），和旧密码一样不落进文件、不出现在命令行里。
extension Backups {
    /// 钥匙串里「这个目的地还是旧密码」那一条的账户名（里面是它的旧密码）
    static func oldAccount(_ id: String) -> String { "old-password/\(id)" }

    /// 这个目的地现在用哪个密码：还是旧密码的用它的旧密码，不然用钥匙串里的备份密码
    func password(for id: String) throws -> String? {
        try secrets.key(for: Self.oldAccount(id)) ?? secrets.key(for: Self.account)
    }

    /// 改备份密码：核对过就换钥匙串里的，在后面一个个目的地换，马上回（running 的 phase 是 password）
    func changePassword(old: String, new: String) async throws -> BackupAPI.Backup {
        guard !busy else {
            throw Rejection(status: 409, message: phase == .password ? "正在更换备份密码，请在更换完成后再试"
                : phase == .restore ? "正在从备份恢复，请在恢复完成后再更改密码" : "正在备份，请在备份完成后再更改密码")
        }
        if RestoreRecord.restoring(library.root) { throw Rejection(status: 409, message: "正在从备份还原，请在还原完成后再更改密码") }
        guard let current = try secrets.key(for: Self.account) else { throw Rejection.badRequest("请先设置备份密码") }
        guard old == current else { throw Rejection.badRequest("旧密码错误") }
        guard new.count >= BackupAPI.minPassword else { throw Rejection.badRequest("新密码至少需要 \(BackupAPI.minPassword) 个字符") }
        guard new.count <= BackupAPI.maxPassword else { throw Rejection.badRequest("新密码不能超过 \(BackupAPI.maxPassword) 个字符") }
        guard new != old else { throw Rejection.badRequest("新密码不能与旧密码相同") }
        let destinations = try await library.backupDestinations()
        do {
            for destination in destinations where try !secrets.hasKey(for: Self.oldAccount(destination.id)) {
                try secrets.setKey(current, for: Self.oldAccount(destination.id))
            }
            try secrets.setKey(new, for: Self.account)
        } catch {
            throw Rejection(status: 500, message: "未能将新密码储存到钥匙串：\(error)")
        }
        AgentLog.write("备份密码改了：接着一个个目的地换成新的（\(destinations.count) 个）")
        launch(BackupAPI.Running(phase: .password)) { [self] in
            for destination in destinations where !Task.isCancelled {
                await mark(BackupAPI.Running(phase: .password, destination: destination.id))
                _ = await switchPassword(destination)
            }
        }
        return try await state()
    }

    /// 把一个还是旧密码的目的地换成新密码：换成了（或者那里其实已经是新的）删掉记着的旧密码。回没换成的原因，换成了回 nil
    func switchPassword(_ destination: BackupRecords.Destination) async -> String? {
        guard let old = try? secrets.key(for: Self.oldAccount(destination.id)), let new = try? secrets.key(for: Self.account) else { return nil }
        let said = await rekey(destination, from: old, to: new)
        if said == nil {
            try? secrets.removeKey(for: Self.oldAccount(destination.id))
            AgentLog.write("「\(destination.name)」换成新的备份密码了")
        } else {
            AgentLog.write("「\(destination.name)」还是旧的备份密码：\(said ?? "")")
        }
        return said
    }

    private func rekey(_ destination: BackupRecords.Destination, from old: String, to new: String) async -> String? {
        if old == new { return nil }
        if destination.kind == .folder, !Self.reachable(destination.location) { return "外接硬盘未连接" }
        let target: Restic.Target
        switch await self.target(of: destination) {
        case .failure(let invalid): return invalid.message
        case .success(let (found, place)):
            target = found
            if let place {
                switch await reach(target, place, password: old) {
                case .found: break
                case .empty: return "此位置找不到备份"
                case .failed(let invalid):
                    // 旧密码打不开：可能上回已经换好了、还没来得及记下（半路退出），新密码打得开就算换好了
                    if case .found = await reach(target, place, password: new) { return nil }
                    return invalid.message
                }
            }
        }
        do {
            let arguments = ["key", "passwd", "--new-password-file", "/dev/stdin"]
            var finished = try await restic.run(arguments, target: target, password: old, input: new)
            if finished.code == Restic.Code.locked {
                _ = try await restic.run(["unlock"], target: target, password: old)
                finished = try await restic.run(arguments, target: target, password: old, input: new)
            }
            if finished.code == 0 { return nil }
            if finished.code == Restic.Code.wrongPassword {
                let opened = try await restic.run(["cat", "config"], target: target, password: new)
                return opened.code == 0 ? nil : "旧密码和新密码均无法打开此位置的备份"
            }
            return finished.said.isEmpty ? "restic 退出码 \(finished.code)" : finished.said
        } catch {
            return "\(error)"
        }
    }
}
