import Foundation
import Shared

// 比出备份和本机哪里不一样，把只剩备份里有的留住（备份整理第 03 张，docs/adr/0014）：每次备份成功后、清旧版本之前做一回。
// 从上回比到的那一份往后，一份一份 restic diff（只看不同的部分，没上回的从最早那份起）；归类在 BackupCompare，记在核心库 BackupDifferences。
// 最后有它的那一份另建一份留存版本：只有收藏里要留的那几个文件，打上 himind-kept 标签，清旧版本时带这个标签的不清；和原来的共用同一批数据。
// 没比成只记日志、下回从原来那份再比；这中间不清旧版本（Backups.perform），不会有没留住就清掉的。
// 这台不认得的留存版本（换 Mac 还原、移除又加回这个位置、上回建到一半）：先认下里面这台没有的那些，再往后比。
extension Backups {
    static let keptTag = "himind-kept"
    /// 要留的在这个数以内，一个一个写给 restic；再多就整个「收藏」留（restic 一个个对路径太慢，几万个要几分钟）
    static let maxKeptPaths = 1000
    /// 一次向核心库问几个文件夹：分批问，中间收件照常
    private static let batch = 300

    struct Failed: Error, CustomStringConvertible {
        let description: String
        init(_ doing: String, _ finished: Restic.Finished) { description = "\(doing)：\(finished.said.isEmpty ? "restic 退出码 \(finished.code)" : finished.said)" }
        init(_ text: String) { description = text }
    }

    /// 比成了：带上比之前列的那份旧版本，接着从备份删除时不用再叫 restic 列一回（备份在服务器上时每回都要走网络，待定第 82 张）。
    /// 比的时候清了建到一半的留存版本、建了新的留存版本（列表变了），不带，删除时自己再列
    struct Compared {
        var snapshots: [Restic.Snapshot]?
    }

    /// 没比成是 nil
    func compare(_ destination: BackupRecords.Destination, password: String, _ backup: Restic.Finished) async -> Compared? {
        guard case .success(let (target, _)) = await self.target(of: destination) else { return nil }
        do {
            return Compared(snapshots: try await difference(destination, target, password: password, backup))
        } catch {
            AgentLog.write("「\(destination.name)」和本机哪里不一样没比成，下回备份完再比：\(error)")
            return nil
        }
    }

    /// 回比之前列的那份；比的时候改过旧版本列表的回 nil
    private func difference(_ destination: BackupRecords.Destination, _ target: Restic.Target, password: String,
                            _ backup: Restic.Finished) async throws -> [Restic.Snapshot]? {
        // 升级前的几份还没打上资料库编号：这回看不到它们，记下「比到这一份」就永远不会再看，里面只剩备份里有的会被清掉
        guard try await library.backupDestinations().first(where: { $0.id == destination.id })?.unclaimed == false else { throw Failed("升级前的备份还没认领") }
        let all = try await snapshots(target, password: password)
        let leftovers = all.filter(\.isLeftover).map(\.id)
        var changed = !leftovers.isEmpty
        if !leftovers.isEmpty {
            let finished = try await restic.run(["forget"] + leftovers, target: target, password: password)
            guard finished.code == 0 else { throw Failed("上回建到一半的留存版本没清掉", finished) }
        }
        let ordinary = all.filter(\.isOrdinary)
        guard let made = backup.summary?.snapshotId, let last = ordinary.lastIndex(where: { $0.id.hasPrefix(made) }) else { throw Failed("找不到刚备份的那一份") }
        let current = ordinary[last]
        let upTo = try await library.comparedUpTo(destination.id)
        let known = try await library.keptVersions(destination.id)
        var kept: [(time: String, owned: Bool)] = []

        var lost = BackupCompare.Lost()
        let start = upTo.flatMap { time in ordinary.firstIndex { $0.time == time } } ?? 0
        if start < last {
            for index in start..<last {
                lost = try await changes(lost, ordinary[index], ordinary[index + 1], target, password: password)
            }
        }
        var strangers = BackupCompare.Lost()
        let unknown = all.filter { $0.isKept && !known.contains($0.time) }
        for snapshot in unknown { strangers = try await changes(strangers, snapshot, current, target, password: password) }
        lost.adopt(strangers)

        // 放资料库的硬盘拔了（备份整理第 08 张）：这时看哪个文件都「不在」，一归类全成了本机异常，还给它们建留存版本。
        // 已经打开的核心库不一定跟着报错，所以单看一眼；不往后走，插回来下回备份完从原来那份接着比
        guard FileManager.default.fileExists(atPath: library.folder(.database).path) else { throw Failed("资料库读不到（放资料库的硬盘没接上？），这回不比") }
        let judged = try await judge(lost, first: upTo == nil, damage: upTo != nil, unreadable: unreadable(backup))
        let found = try await onlyDamaged(judged, ordinary, target, password: password)
        var bytes: [String: Int64] = [:]
        for (time, some) in Dictionary(grouping: found, by: \.from) {
            let already = unknown.first { $0.time == time }
            var sizes: [String: Int64] = [:]
            if let already { sizes = try await self.sizes(already.id, some, target, password: password) }
            let missing = some.filter { sizes[$0.path] == nil }
            if !missing.isEmpty {
                guard let source = ordinary.first(where: { $0.time == time }) else { throw Failed("找不到要留住的那一份（\(time)）") }
                let id = try await keep(source, missing.map(\.path), target, password: password)
                changed = true
                sizes.merge(try await self.sizes(id, missing, target, password: password)) { old, _ in old }
                if let gone = missing.first(where: { sizes[$0.path] == nil }) { throw Failed("留存版本里没有要留的文件（\(gone.path)）") }
            }
            bytes.merge(sizes) { old, _ in old }
            kept.append((time, true))
        }
        for snapshot in unknown where !kept.contains(where: { $0.time == snapshot.time }) { kept.append((snapshot.time, false)) }
        let root = library.root
        let healed = try await library.differenceAnomalies()
            .filter { $0.kind == .missing && FileManager.default.fileExists(atPath: root.appending(path: $0.path).path) }.map(\.id)
        try await library.recordCompared(destination: destination.id, snapshot: current, found: found, bytes: bytes, healed: healed, kept: kept)
        return changed ? nil : all
    }

    /// 这个资料库在那里的全部（普通的、留存的），旧的在前
    func snapshots(_ target: Restic.Target, password: String) async throws -> [Restic.Snapshot] {
        let listed = try await restic.run(["snapshots"] + (try await ownFilter()), target: target, password: password, keep: true)
        guard listed.code == 0, let all = Restic.snapshots(listed.output) else { throw Failed("没列出历史版本", listed) }
        return all.sorted { ($0.date, $0.id) < ($1.date, $1.id) }
    }

    private func changes(_ before: BackupCompare.Lost, _ from: Restic.Snapshot, _ to: Restic.Snapshot, _ target: Restic.Target, password: String) async throws -> BackupCompare.Lost {
        try Task.checkCancellation()
        let box = Gathered(before)
        let finished = try await restic.run(["diff", from.id, to.id], target: target, password: password, each: { line in
            if let change = BackupCompare.Change.parse(line) { box.update { $0.apply(change, from: from) } }
        })
        guard finished.code == 0 else { throw Failed("没比成", finished) }
        return box.value
    }

    /// 归类：核心库分批问，本机有没有这个文件在这边看（不占着资料库）
    private func judge(_ lost: BackupCompare.Lost, first: Bool, damage: Bool, unreadable: Set<String>) async throws -> [BackupCompare.Found] {
        let root = library.root
        // 看不到的（没权限读的文件夹）算丢了、这回没读出来的算坏了，就算比的时候又好了也照记（备份整理第 08 张想过放宽，又改回来）：
        // 记下才留住最后有它的那一份；不记的话硬盘坏道、权限一直不对时，以后每一份都没有它，最后那份到期被清掉，备份里就再也没有了。
        // 宁可多报几条，放开权限以后丢了的那种下回比完自己消掉（healed）。
        let exists: (BackupCompare.Place) -> Bool = { FileManager.default.fileExists(atPath: root.appending(path: $0.folder).appending(path: $0.file).path) }
        // 一个原版重新抓取一回会换下来几百样，字只读一回
        var texts: [String: [Data]] = [:]
        let uses: (BackupCompare.Place) -> Bool = { place in
            let read = texts[place.folder] ?? Library.pageTexts(folder: root.appending(path: place.folder))
            texts[place.folder] = read
            let name = Data((place.file.split(separator: "/").last ?? "").utf8)
            return read.contains { $0.range(of: name) != nil }
        }
        // 头一回比不看「内容变了」：升级以前的 himind 动过哪些文件没有记录，分不清是坏了还是换了
        let changed = damage ? lost.changed : [:]
        let folders = Array(Set((Array(lost.gone.keys) + Array(changed.keys)).compactMap { BackupCompare.Place($0)?.folder })).sorted()
        var facts: [String: BackupCompare.Facts] = [:]
        for start in stride(from: 0, to: folders.count, by: Self.batch) {
            try Task.checkCancellation()
            facts.merge(try await library.differenceFacts(Array(folders[start..<min(start + Self.batch, folders.count)]))) { old, _ in old }
        }
        var found: [String: BackupCompare.Found] = [:]
        let add = { (one: BackupCompare.Found) in
            // 整条收藏的几个文件合成一处；最后有它的是最晚的那一份
            let key = one.kind == .purged ? one.path + "/" : one.path
            if let known = found[key], (Restic.time(known.from) ?? .distantPast) >= (Restic.time(one.from) ?? .distantPast) { return }
            found[key] = one
        }
        for (path, from) in lost.gone {
            let known = facts[BackupCompare.Place(path)?.folder ?? ""] ?? .init()
            if let one = BackupCompare.judge(gone: path, from: from, known, first: first, exists: exists, unreadable: unreadable, uses: uses) { add(one) }
        }
        for (path, from) in changed {
            let known = facts[BackupCompare.Place(path)?.folder ?? ""] ?? .init()
            if let one = BackupCompare.judge(changed: path, from: from, known) { add(one) }
        }
        return Array(found.values)
    }

    /// 这次备份没读出来的文件，照备份里的写法
    private func unreadable(_ backup: Restic.Finished) -> Set<String> {
        let root = library.realRoot.path
        let base = root.hasSuffix("/") ? String(root.dropLast()) : root
        return Set(backup.unreadable.map { $0.hasPrefix(base + "/") ? String($0.dropFirst(base.count)) : $0 })
    }

    /// 从 source 另建一份留存版本，回它的编号
    private func keep(_ source: Restic.Snapshot, _ paths: [String], _ target: Restic.Target, password: String) async throws -> String {
        let patterns = paths.count <= Self.maxKeptPaths ? paths.map { Self.escaped($0) } : ["/" + Library.Area.items.rawValue]
        // 写成文件交给它：文件名里带音标的字（が、é）放进命令行会被系统换一种写法，就对不上了
        let list = library.folder(.cache).appending(path: "留存-\(UUID().uuidString).txt")
        try Data(patterns.map { $0.replacingOccurrences(of: "$", with: "$$") + "\n" }.joined().utf8).write(to: list)
        defer { try? FileManager.default.removeItem(at: list) }
        let rewritten = try await restic.run(["rewrite", "--include-file", list.path, source.id], target: target, password: password, keep: true)
        let saved = "saved new snapshot "
        guard rewritten.code == 0, let made = rewritten.output.first(where: { $0.hasPrefix(saved) })?.dropFirst(saved.count) else { throw Failed("没建成留存版本", rewritten) }
        let tags = "\(Self.himindTag),\(try await ownTag()),\(Self.keptTag)"
        let tagged = try await restic.run(["tag", "--set", tags, String(made)], target: target, password: password, keep: true)
        struct Renamed: Decodable { var newSnapshotId: String? }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard tagged.code == 0, let id = tagged.output.lazy.compactMap({ try? decoder.decode(Renamed.self, from: Data($0.utf8)).newSnapshotId }).first else {
            throw Failed("留存版本没打上标签", tagged)
        }
        return id
    }

    /// 拖进来的原件内容变了的，只留真坏了的。本机的修改时间和那一份里的不一样是用户自己改过的；内容和记着的校验值一样是原来那一份
    /// 换回来了（上一份备份里是坏的，和这一份比当然「变了」）。两种都不报
    private func onlyDamaged(_ found: [BackupCompare.Found], _ snapshots: [Restic.Snapshot], _ target: Restic.Target,
                               password: String) async throws -> [BackupCompare.Found] {
        let root = library.root
        var edited: Set<String> = []
        for (time, some) in Dictionary(grouping: found.filter(\.needsSameTime), by: \.from) {
            guard let snapshot = snapshots.first(where: { $0.time == time }) else { throw Failed("找不到要比的那一份（\(time)）") }
            let wanted = Set(some.map(\.path))
            let box = Gathered([String: Date]())
            try await list(snapshot.id, target, password: password) { path, node in
                if wanted.contains(path), let then = node.mtime.flatMap(Restic.time) { box.update { $0[path] = then } }
            }
            for (path, then) in box.value {
                let now = (try? FileManager.default.attributesOfItem(atPath: root.appending(path: String(path.dropFirst())).path))?[.modificationDate] as? Date
                if let now, !BackupCompare.sameTime(now, then) { edited.insert(path) }
            }
        }
        for one in found where one.needsSameTime {
            let file = root.appending(path: String(one.path.dropFirst()))
            if let known = one.sha256, (try? FileDownload.hash(file)) == known { edited.insert(one.path) }
        }
        return found.filter { !($0.needsSameTime && edited.contains($0.path)) }
    }

    /// 这一份里这几处各多大；里面没有的不在结果里
    private func sizes(_ snapshot: String, _ some: [BackupCompare.Found], _ target: Restic.Target, password: String) async throws -> [String: Int64] {
        let wanted = Set(some.map(\.path))
        let box = Gathered([String: Int64]())
        try await list(snapshot, target, password: password) { path, node in
            guard let place = BackupCompare.Place(path) else { return }
            for key in [path, "/" + place.folder] where wanted.contains(key) { box.update { $0[key, default: 0] += node.size ?? 0 } }
        }
        return box.value
    }

    /// 那一份里的一个文件
    private struct Node: Decodable, Sendable {
        var type: String?
        var path: String?
        var size: Int64?
        var mtime: String?
    }

    /// 一个一个过那一份里的全部文件
    private func list(_ snapshot: String, _ target: Restic.Target, password: String, each: @escaping @Sendable (String, Node) -> Void) async throws {
        let listed = try await restic.run(["ls", snapshot], target: target, password: password, each: { line in
            if let node = try? JSONDecoder().decode(Node.self, from: Data(line.utf8)), node.type == "file", let path = node.path { each(path, node) }
        })
        guard listed.code == 0 else { throw Failed("没列出留存版本里的文件", listed) }
    }

    /// 里面的已经没人要了的留存版本（又下回来了、决定删掉了）：清旧版本时一起清。listed 是刚列过、之后没改过的那份（从备份删除核对时列的），不再列一回
    func forgetUnwantedKept(_ destination: BackupRecords.Destination, _ target: Restic.Target, password: String,
                            listed: [Restic.Snapshot]? = nil) async throws {
        let unwanted = try await library.unwantedKeptVersions(destination.id)
        guard !unwanted.isEmpty else { return }
        let all: [Restic.Snapshot]
        if let listed { all = listed } else { all = try await snapshots(target, password: password) }
        let ids = all.filter { $0.isKept && unwanted.contains($0.time) }.map(\.id)
        if !ids.isEmpty {
            let finished = try await restic.run(["forget"] + ids, target: target, password: password)
            guard finished.code == 0 else { throw Failed("没人要的留存版本没清掉", finished) }
        }
        try await library.forgetKeptVersions(unwanted, destination: destination.id)
    }

    /// restic 的写法：里面的 * ? [ ] \ 照字面算
    static func escaped(_ path: String) -> String {
        path.reduce(into: "") { result, character in
            if "*?[]\\".contains(character) { result.append("\\") }
            result.append(character)
        }
    }

    /// 边读 restic 边攒的（在读输出的线程上一行一行改）
    private final class Gathered<Value: Sendable>: @unchecked Sendable {
        private let lock = NSLock()
        private var held: Value
        init(_ value: Value) { held = value }
        var value: Value { lock.withLock { held } }
        func update(_ change: (inout Value) -> Void) { lock.withLock { change(&held) } }
    }
}
