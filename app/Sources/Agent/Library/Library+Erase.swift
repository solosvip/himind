import Foundation
import Shared

// 从备份删除（备份整理第 06 张）：资料库这边的账，restic 的事在 Backups+Erase。
extension Library {
    /// 到了期限的在哪几个备份位置里
    func eraseDue() throws -> Set<String> {
        guard try database.erase.any(at: now()) else { return [] }
        return Set(try database.backups.all().map(\.id).filter { try !database.erase.targets($0, at: now()).isEmpty })
    }

    func eraseBlocked() throws -> String? { try database.erase.blocked() }

    /// 这回从这个位置删哪些。本机那个文件夹里还有东西的（用户自己放进去的），不能整个文件夹删
    func eraseWork(_ destination: String) throws -> EraseRecords.Work {
        var work = try database.erase.work(destination, at: now())
        work.whole = work.whole.filter { folder in
            let inside = (try? FileManager.default.contentsOfDirectory(atPath: root.path + folder)) ?? []
            return inside.allSatisfy { $0 == ".DS_Store" }
        }
        return work
    }

    func eraseBegan(_ ids: [Int64], destination: String) throws {
        try database.together { try database.erase.begin(ids, destination: destination) }
    }

    func erased(_ ids: [Int64], destination: String, bytes: Int64?) throws {
        try database.together { try database.erase.done(ids, destination: destination, .init(at: now(), files: ids.count, bytes: bytes)) }
    }

    func eraseNow(_ folders: [String]) throws {
        try database.together { for folder in folders { try database.erase.now(folder, at: now()) } }
    }
}
