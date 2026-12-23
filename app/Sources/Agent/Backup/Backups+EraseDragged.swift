import Foundation

// 从备份删除拖进来的文件（备份整理待定第 210 张）：两台电脑同一天拖进同名的两个文件，在备份里是同一个路径，只按名字删会把另一台的也删掉。
// 所以先认出哪几份里的是这一个：照收藏文件夹里 .原始数据.json 记的唯一编号。一趟列出各份里它的原始数据，
// 样子一样的（路径、大小、修改时间）读一份就够。对不上的、里面没有原始数据的不碰；有一份读不出来的，这一条这回整个不删，不猜。
extension Backups {
    struct DraggedCopies: Sendable {
        /// 收藏在备份里的路径（/收藏/…）→ 里面是它的那几份（编号）
        var mine: [String: Set<String>] = [:]
        /// 认不准的收藏文件夹
        var unknown: Set<String> = []
    }

    /// dragged：收藏文件夹 → 这个文件的唯一编号
    func draggedCopies(_ dragged: [String: String], in snapshots: [Restic.Snapshot], _ target: Restic.Target, password: String) async throws -> DraggedCopies {
        var copies = DraggedCopies(mine: Dictionary(uniqueKeysWithValues: dragged.keys.map { ("/" + $0, Set<String>()) }))
        guard !dragged.isEmpty else { return copies }
        struct Match: Decodable { var path: String, size: Int64?, mtime: String? }
        struct Found: Decodable { var matches: [Match]?, snapshot: String }
        struct Look: Hashable { var folder: String, size: Int64?, mtime: String? }
        // 原始数据的路径 → 收藏文件夹。备份里是哪种写法不一定，String 比较认得出是同一个
        let wanted = Dictionary(uniqueKeysWithValues: dragged.keys.map { ("/" + $0 + "/" + Library.rawDataFile, $0) })
        let listed = try await restic.run(["find"] + wanted.keys.sorted().map(Self.findPattern), target: target, password: password, keep: true)
        let found = listed.output.lazy.compactMap { try? JSONDecoder().decode([Found].self, from: Data($0.utf8)) }.first
        guard listed.code == 0, let found else { throw Failed("未能确认备份中的同名文件：\(listed.said)") }
        let order = Dictionary(uniqueKeysWithValues: snapshots.enumerated().map { ($0.element.id, $0.offset) })
        var looks: [Look: (path: String, snapshots: [String])] = [:]
        for one in found where order[one.snapshot] != nil {
            for match in one.matches ?? [] {
                guard let folder = wanted[match.path] else { continue }
                looks[Look(folder: folder, size: match.size, mtime: match.mtime), default: (match.path, [])].snapshots.append(one.snapshot)
            }
        }
        // 几种样子在同一份里的，一回取出来
        let reads = Dictionary(grouping: looks) { look in look.value.snapshots.max { order[$0, default: 0] < order[$1, default: 0] } ?? "" }
        let staging = library.folder(.cache).appending(path: "认原件-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: staging) }
        for (snapshot, some) in reads {
            try Task.checkCancellation()
            try await take(some.map { $0.value.path }, from: snapshot, to: staging, target, password: password)
            struct Identity: Decodable { var id: String }
            for (look, at) in some {
                let data = try? Data(contentsOf: staging.appending(path: at.path))
                guard let id = data.flatMap({ try? JSONDecoder().decode(Identity.self, from: $0) })?.id else {
                    copies.unknown.insert(look.folder)
                    continue
                }
                if id == dragged[look.folder] { copies.mine["/" + look.folder, default: []].formUnion(at.snapshots) }
            }
            try? FileManager.default.removeItem(at: staging)
        }
        return copies
    }

    /// 取这几个文件到暂存处；没取成的，读的时候自然读不到
    private func take(_ paths: [String], from snapshot: String, to staging: URL, _ target: Restic.Target, password: String) async throws {
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        let list = library.folder(.cache).appending(path: "认原件-\(UUID().uuidString).txt")
        try Self.patterns(paths).write(to: list, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: list) }
        _ = try await restic.run(["restore", snapshot, "--target", staging.path, "--include-file", list.path], target: target, password: password)
    }

    /// 放进 restic find 命令行的写法：特殊的字照字面算；带音标的字（が、é）会被系统换一种写法、和备份里的对不上，用 * 顶替，列出来再按整条路径挑
    static func findPattern(_ path: String) -> String {
        path.map { character in
            let one = String(character)
            let changes = !one.decomposedStringWithCanonicalMapping.utf8.elementsEqual(one.precomposedStringWithCanonicalMapping.utf8)
            return changes ? "*" : escaped(one)
        }.joined()
    }
}
