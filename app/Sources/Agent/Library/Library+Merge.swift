import Foundation
import Shared

// 旧 Mac 多存的收藏并入这台（备份整理第 11 张）：资料库这边的账（MergeRecords），restic 的事在 Backups+Merge；
// 取回来以后照「从备份恢复」那条路放好（Library+Tidy 的 takeBack），放之前先把它在旧 Mac 上的分类、原因这台没有的建好（prepareMerge）。
extension Library {
    /// 另一台那份数据库（只读打开）里多存的，新存的在前
    func mergeCandidates(_ file: URL, after: Date?) throws -> [MergeRecords.Candidate] {
        try database.merges.candidates(in: try SQLite(path: file.path, readOnly: true), after: after)
    }

    /// 记成整理备份里选了恢复的整条收藏，从 destination 的 time 那一份取；回记了几条
    func queueMerge(_ file: URL, after: Date?, from name: String, destination: String, time: String) throws -> Int {
        let old = try SQLite(path: file.path, readOnly: true)
        let found = try database.merges.candidates(in: old, after: after)
        return try database.together {
            try database.merges.queue(found, from: old, name: name, destination: destination, time: time, at: now()) { try freeLocalFolder($0) }
        }
    }

    /// 并入的那条放回去以前：它在旧 Mac 上的分类（在它的来源用的那一套里，照名字和上一层的名字认，上一层也没有的一起建）、收藏原因，这台没有的先建好。
    /// 名字这台用不了的（太长、有不能用的字）跳过，那一个就不放
    func prepareMerge(_ record: String) throws {
        let (categories, reasons, source) = MergeRecords.names(record)
        startCategories(for: source)
        let set = CategoryAPI.set(of: source)
        for one in categories {
            var all = try database.categories.all().filter { $0.source == set }
            let top = { (name: String) in all.first { $0.parent == nil && $0.name == name } }
            var parent: Int64?
            if !one.parent.isEmpty {
                guard let found = try top(one.parent) ?? (try? database.categories.create(one.parent, in: set, at: now())) else { continue }
                parent = found.id
                all = try database.categories.all().filter { $0.source == set }
            }
            guard !all.contains(where: { $0.parent == parent && $0.name == one.name }) else { continue }
            _ = try? database.categories.create(one.name, under: parent, in: set, at: now())
        }
        let known = Set(try database.reasons.all().map(\.name))
        for name in Set(reasons).subtracting(known) { _ = try? database.reasons.create(name) }
    }
}
