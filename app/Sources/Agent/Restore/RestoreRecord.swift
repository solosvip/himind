import Foundation
import Shared

// 还原做到哪了（第 1 段第 30 张工单）：记在资料库的 数据库/还原.json（数据库/ 本来就不备份）。后台重开、断电以后照它接着。
// 第一步拿回来的数据库先放 数据库/.还原暂存/.备份快照/；后台重开、打开资料库之前（swapIfPending）把它换上，原来的挪进 数据库/还原前/。
// 备份密码进钥匙串（和设备份密码同一处）；服务器、对象存储的账号进钥匙串的 restore 那一条，还原完删掉。这里只记在哪、到哪了。
struct RestoreRecord: Codable, Sendable, Equatable {
    static let fileName = "还原.json"
    static let staging = ".还原暂存"
    static let before = "还原前"

    /// 备份在哪：文件夹是那份备份的完整路径；服务器、对象存储照添加时记的 config
    struct Source: Codable, Sendable, Equatable {
        var kind: BackupAPI.Kind
        var location: String
        var config: String?
    }

    /// 下到哪一条了（从新到旧：保存时间、编号都比它小的还没下）
    struct Cursor: Codable, Sendable, Equatable {
        var savedAt: String
        var id: Int64
    }

    var phase: RestoreAPI.Restore.Phase
    var source: Source
    var snapshot: String
    var snapshotTime: Date
    var cursor: Cursor?
    var done = 0
    var total = 0
    var paused = false
    var message: String?
    var mismatched: Int?
    /// 拿回数据库以后，把用来还原的那个地方对上恢复出来的备份目的地（服务器、对象存储的账号存到它名下）做过没有
    var linked = false

    /// 正在还原（拿回数据库到核对完，暂停着也算）：这期间不备份（会把还没下完的资料库当成新的一份传上去，清旧版本还会锁住那份备份）
    static func restoring(_ root: URL) -> Bool {
        guard let phase = read(root)?.phase else { return false }
        return [.database, .restart, .files, .verify].contains(phase)
    }

    static func url(_ root: URL) -> URL {
        root.appending(path: Library.Area.database.rawValue).appending(path: fileName)
    }

    static func read(_ root: URL) -> RestoreRecord? {
        guard let data = try? Data(contentsOf: url(root)) else { return nil }
        return try? coder.decoder.decode(RestoreRecord.self, from: data)
    }

    func write(_ root: URL) throws {
        try Self.coder.encoder.encode(self).write(to: Self.url(root), options: .atomic)
    }

    private static let coder: (encoder: JSONEncoder, decoder: JSONDecoder) = {
        let encoder = JSONEncoder(), decoder = JSONDecoder()
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return (encoder, decoder)
    }()

    /// 后台打开资料库之前：拿回来的数据库在暂存里等着换上，就换（原来的挪进 还原前/，同名的 -wal、-shm 一起）。
    /// 换的时候出错：挪开的放回去，记成没成（说为什么），后台照常打开原来的资料库，不因为这个起不来
    static func swapIfPending(_ root: URL) {
        guard var record = read(root), record.phase == .restart else { return }
        let manager = FileManager.default
        let databases = root.appending(path: Library.Area.database.rawValue, directoryHint: .isDirectory)
        let staged = databases.appending(path: staging, directoryHint: .isDirectory)
        // restic 照备份里的样子放：暂存/.备份快照/核心库.sqlite
        let snapshot = staged.appending(path: Library.backupSnapshot, directoryHint: .isDirectory)
        let fresh = (try? manager.contentsOfDirectory(at: snapshot, includingPropertiesForKeys: nil).filter { $0.pathExtension == "sqlite" }) ?? []
        let aside = databases.appending(path: before, directoryHint: .isDirectory)
        var moved: [(from: URL, to: URL)] = []
        do {
            guard !fresh.isEmpty else { throw Missing() }
            try? manager.removeItem(at: aside)
            try manager.createDirectory(at: aside, withIntermediateDirectories: true)
            for file in fresh {
                for suffix in ["", "-wal", "-shm"] {
                    let old = databases.appending(path: file.lastPathComponent + suffix)
                    guard manager.fileExists(atPath: old.path) else { continue }
                    let to = aside.appending(path: old.lastPathComponent)
                    try manager.moveItem(at: old, to: to)
                    moved.append((old, to))
                }
                let to = databases.appending(path: file.lastPathComponent)
                try manager.moveItem(at: file, to: to)
                moved.append((file, to))
            }
            try? manager.removeItem(at: staged)
            record.phase = .files
            AgentLog.write("从备份还原：换上了拿回来的数据库")
        } catch {
            for step in moved.reversed() { try? manager.moveItem(at: step.to, to: step.from) }
            try? manager.removeItem(at: staged)
            record.phase = .failed
            record.message = error is Missing ? "已还原的数据库丢失，请重新点「从备份还原」" : "未能启用还原的数据库：\(error.localizedDescription)"
            AgentLog.write("从备份还原：\(record.message ?? "")")
        }
        do { try record.write(root) } catch { AgentLog.write("从备份还原：进度没记下：\(error)") }
    }

    private struct Missing: Error {}
}
