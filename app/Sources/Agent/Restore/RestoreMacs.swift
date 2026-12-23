import Foundation
import Shared

// 从备份还原挑哪一份（备份整理第 02 张）：那里可能放着几个资料库的备份（两台 Mac 各用各的，用同一个备份密码备份到同一个位置），
// 「查找备份」回每个资料库最近那一份是哪台 Mac 写的、什么时候、多少文件多大，用户挑哪个还原哪个；只有一个的照旧用最近那一份。
extension Backups {
    /// 各个资料库最近的那一份，最近备份的在前
    func libraries(_ source: RestoreSource, password: String) async throws -> [RestoreAPI.Mac] {
        Self.libraries(try await versions(source, password: password))
    }

    static func libraries(_ versions: [Restic.Snapshot]) -> [RestoreAPI.Mac] {
        var newest: [String: (snapshot: Restic.Snapshot, version: BackupAPI.Version)] = [:]
        for one in versions {
            guard let version = one.version else { continue }
            let library = library(of: one)
            if let known = newest[library], known.version.time >= version.time { continue }
            newest[library] = (one, version)
        }
        return newest.map { library, one in
            RestoreAPI.Mac(library: library, name: BackupMac.of(one.snapshot.tags)?.name, time: one.version.time, files: one.version.files,
                           bytes: one.version.bytes)
        }.sorted { $0.time > $1.time }
    }

    /// 还原用的那一份：挑了资料库的是它最近那一份，没挑（只有一个）是那里最近那一份；挑的那个已经没有了说不行
    func latest(_ source: RestoreSource, password: String, library: String? = nil) async throws -> BackupAPI.Version {
        let all = try await versions(source, password: password)
        let some = library.map { chosen in all.filter { Self.library(of: $0) == chosen } } ?? all
        guard let newest = some.compactMap(\.version).max(by: { $0.time < $1.time }) else {
            throw BackupRemote.Invalid(field: nil, message: "此处已没有所选 Mac 的备份，请重新查找")
        }
        return newest
    }

    /// 一份是哪个资料库的（资料库编号）；升级前没打编号的算一个，是空的
    static func library(of snapshot: Restic.Snapshot) -> String {
        (snapshot.tags ?? []).first { $0.hasPrefix(libraryTag) }.map { String($0.dropFirst(libraryTag.count)) } ?? ""
    }
}
