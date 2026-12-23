import Foundation

// 从备份删除（备份整理第 06 张，docs/adr/0014）：算哪几份里要去掉哪些文件。这里只管算，不碰 restic、不碰核心库，好单独检查。
// 认的是文件名，所以算清从哪一份到哪一份：
// - 到它最后在的那一份为止。更晚的那几份里同名的是别的图（重新抓取会重排编号），不碰；
// - 同一个名字还有别的一处没要删（以前这个名字是另一张图）：有那张图的那一份、更早的，不碰。
enum BackupErase {
    /// 要从一个备份位置里删掉的一处
    struct Target: Sendable, Equatable {
        var id: Int64
        var folder: String
        var file: String
        var bytes: Int64?
        /// 它最后在哪一份（那一份的时间，照 restic 写的原样）
        var time: String

        /// 彻底删除的整条收藏（备份整理第 07 张）：整个文件夹
        var whole: Bool { file.isEmpty }
        var path: String { whole ? "/" + folder : "/" + folder + "/" + file }
        /// 它在的文件夹：/收藏/来源/作者/这一条/图片；整条收藏是这一条的文件夹
        var parent: String { whole ? path : "/" + folder + "/" + file.prefix { $0 != "/" } }
    }

    /// 一步：这几份里去掉这几处
    struct Step: Sendable {
        var snapshots: [Restic.Snapshot]
        var paths: [String]
    }

    /// 去掉一处的范围：比 after 晚、到 upTo 为止的那几份
    private struct Span {
        var path: String
        var after = Date.distantPast
        var upTo: Date
    }

    /// spared：没要删的几处，名字 → 最后在哪几份；whole：里面的全要删的文件夹（写一行就够，快得多）；
    /// only：只在这几份里去掉的那几处，路径 → 那几份的编号（拖进来的文件：别的几份里同名的是另一个文件）
    static func steps(_ targets: [Target], spared: [String: [String]], whole: Set<String>, only: [String: Set<String>] = [:],
                      snapshots: [Restic.Snapshot]) -> [Step] {
        // 几十万处只有几十个时间：一个时间只读一回。下面都用 date，不用 Restic.Snapshot.date（那个每问一次重读一遍）
        let times = Set(snapshots.map(\.time) + targets.map(\.time) + spared.values.joined())
        let dates = Dictionary(uniqueKeysWithValues: times.map { ($0, Restic.time($0) ?? .distantPast) })
        let date = { (time: String) in dates[time] ?? .distantPast }
        var spans: [Span] = [], folders: [String: Date] = [:]
        for target in targets {
            let upTo = date(target.time), parent = target.parent  // 十万处，在哪个文件夹只算一遍
            if whole.contains(parent) {
                folders[parent] = max(folders[parent] ?? .distantPast, upTo)
            } else {
                let after = (spared[target.path] ?? []).map(date).filter { $0 <= upTo }.max()
                spans.append(Span(path: target.path, after: after ?? .distantPast, upTo: upTo))
            }
        }
        spans += folders.map { Span(path: $0.key, upTo: $0.value) }
        // 两份之间没有哪一处的范围变了，要去掉的就一样，一起做
        let cuts = Set(spans.map(\.after) + spans.map(\.upTo)).sorted()
        let picked = only.keys.sorted()
        let groups = Dictionary(grouping: snapshots) { snapshot -> [Int] in
            let at = date(snapshot.time)
            return [cuts.firstIndex { $0 >= at } ?? cuts.count] + picked.indices.filter { only[picked[$0]]?.contains(snapshot.id) == true }
        }
        return groups.sorted { $0.key.lexicographicallyPrecedes($1.key) }.compactMap { _, some in
            guard let one = some.first else { return nil }
            let at = date(one.time)
            let paths = spans.filter { $0.after < at && at <= $0.upTo && only[$0.path]?.contains(one.id) != false }.map(\.path)
            return paths.isEmpty ? nil : Step(snapshots: some.sorted { date($0.time) < date($1.time) }, paths: paths.sorted())
        }
    }

    /// 上回改到一半、新的写好了旧的还没去掉的：新的那份。先去掉它们，照旧的重做（旧的是全的）
    static func half(_ snapshots: [Restic.Snapshot]) -> [Restic.Snapshot] {
        let known = Dictionary(snapshots.map { ($0.id, $0) }) { first, _ in first }
        return snapshots.filter { one in
            guard let original = one.original.flatMap({ known[$0] }) else { return false }
            return original.time == one.time && original.isKept == one.isKept
        }
    }
}
