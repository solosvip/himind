import Foundation
import Shared

// 从备份还原时备份在哪（第 1 段第 30 张工单）：窗口里填的（外接硬盘或文件夹、服务器、对象存储），换成交给 restic 的样子；
// 打开那份备份找最近的一份，密码不对、那里没有 himind 的备份、连不上各说各的（BackupRemote.Invalid：说得出是哪一项填错了就带上那一项）。
// 账号的规矩和添加备份目的地一样（BackupRemote）。
struct RestoreSource: Sendable {
    var record: RestoreRecord.Source
    var target: Restic.Target
    /// 服务器、对象存储在哪（文件夹的是 nil）
    var place: BackupRemote.Place?
    var account: BackupRemote.Account
}

extension Backups {
    /// 正文里的备份在哪：文件夹选到「himind备份」本身或者它外面那一层都认；服务器、对象存储照添加时那几项
    func restoreSource(_ fields: [String: JSONValue]) throws(BackupRemote.Invalid) -> RestoreSource {
        guard fields["kind"]?.string == BackupAPI.Kind.folder.rawValue else {
            let (place, account) = try BackupRemote.read(fields)
            let config: String
            do { config = try BackupRemote.config(place) } catch { throw .init(field: nil, message: "\(error)") }
            return RestoreSource(record: .init(kind: place.kind, location: BackupRemote.location(place), config: config),
                                 target: remoteTarget(place, account), place: place, account: account)
        }
        guard case .string(let path)? = fields["path"], path.hasPrefix("/") else { throw .init(field: "path", message: "请选择备份所在的文件夹") }
        let chosen = URL(filePath: path, directoryHint: .isDirectory)
        let inside = chosen.appending(path: BackupAPI.folderName, directoryHint: .isDirectory)
        let repository: URL
        if Self.isRepository(chosen) {
            repository = chosen
        } else if Self.isRepository(inside) {
            repository = inside
        } else {
            throw .init(field: "path", message: "此处没有 himind 的备份。请选择外接硬盘中的「\(BackupAPI.folderName)」文件夹，或它的上一层文件夹")
        }
        let location = Library.realPath(repository).path
        return RestoreSource(record: .init(kind: .folder, location: location), target: Restic.Target(repository: location),
                             place: nil, account: .init())
    }

    /// 记下的还原来源（后台重开以后接着还原）：服务器、对象存储的账号从钥匙串 Restorer.account 那一条拿
    func restoreSource(_ source: RestoreRecord.Source) throws -> RestoreSource {
        guard source.kind != .folder else {
            return RestoreSource(record: source, target: Restic.Target(repository: source.location), place: nil, account: .init())
        }
        guard let place = BackupRemote.place(kind: source.kind, config: source.config) else {
            throw Rejection.badRequest("无法读取已记录的备份位置，请重新点「从备份还原」")
        }
        let account = try secrets.key(for: Restorer.account).map { try BackupRemote.decode(BackupRemote.Account.self, $0) } ?? .init()
        return RestoreSource(record: source, target: remoteTarget(place, account), place: place, account: account)
    }

    /// 那里的几份（还原挑哪一份见 RestoreMacs）；打不开说为什么（BackupRemote.Invalid）
    func versions(_ source: RestoreSource, password: String) async throws -> [Restic.Snapshot] {
        let fail = { (field: String?, message: String) in BackupRemote.Invalid(field: field, message: message) }
        let finished = try await restic.runPastStaleLock(["snapshots"] + Self.everyLibrary, target: source.target, password: password,
                                                         keep: true, quick: source.place == nil ? nil : Self.patience, onlyReading: true)
        if let place = source.place {
            if let retried = finished.retried { throw BackupRemote.explain(retried, place) }
            if finished.timedOut { throw BackupRemote.tooSlow(place, seconds: Int(Self.patience)) }
        }
        switch finished.code {
        case 0: break
        case Restic.Code.wrongPassword: throw fail(RestoreAPI.backupPassword, "备份密码错误，请输入创建此备份时设置的密码")
        case Restic.Code.noRepository: throw fail(source.place == nil ? "path" : "folder", "此处没有 himind 的备份")
        default:
            if let place = source.place { throw BackupRemote.explain(finished.complaints.joined(separator: "\n"), place) }
            throw fail(nil, "读取失败：\(finished.said.isEmpty ? "restic 退出码 \(finished.code)" : finished.said)")
        }
        guard let versions = Restic.snapshots(finished.output) else { throw fail(nil, "读取失败：无法识别备份程序的输出") }
        let ordinary = versions.filter { $0.isOrdinary && $0.version != nil }
        guard !ordinary.isEmpty else { throw fail(nil, "此处有一份备份，但其中尚无内容") }
        return ordinary
    }
}
