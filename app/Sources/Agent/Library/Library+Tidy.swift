import Foundation
import Shared

// 「整理备份」（备份整理第 05 张）：资料库这边的账和挪文件，restic 的事在 Backups+Tidy。
extension Library {
    /// 取回来的先放这里，核对过再挪进资料库（同一个硬盘，挪的那一下要么有要么没有，不会只有半个）
    nonisolated var tidyStaging: URL { folder(.cache).appending(path: "从备份恢复", directoryHint: .isDirectory) }

    func tidyList(_ kind: TidyAPI.Kind) throws -> [TidyAPI.Item] {
        try database.tidy.list(kind, backedUp: try database.backups.all().compactMap(\.lastOkAt).max())
    }

    func tidyCounts() throws -> TidyAPI.Counts { try database.tidy.counts() }

    func tidyPending() throws -> [TidyRecords.Pending] { try database.tidy.pending() }

    /// 记下决定：有一条选不了就一条也不记。整条恢复放不回去的（又收藏过、没留下记录、本机有同名文件夹）当场写明，不白取一回
    func tidyDecide(_ decisions: [(kind: TidyAPI.Kind, folder: String, choice: TidyAPI.Choice?)]) throws {
        try database.together {
            let awaited = decisions.contains { $0.choice == .delete } ? try database.tidy.awaited() : []
            for one in decisions {
                if let why = try database.tidy.refuses(one.kind, folder: one.folder, one.choice, awaited: awaited) { throw Rejection.badRequest(why) }
                try database.tidy.decide(one.kind, folder: one.folder, one.choice, due: now().addingTimeInterval(TidyAPI.regret))
            }
            for one in decisions where one.choice == .restore {
                guard let id = try database.tidy.wholePending(one.folder), let spot = try database.tidy.spot(id), let why = try wholeRefusal(spot) else { continue }
                try database.tidy.fail(id, why)
            }
        }
        // 开着的详情跟着换：「从备份恢复」那几处改写正在恢复（备份整理第 10 张）
        changes.record(try database.tidy.items(folders: decisions.map(\.folder)), content: false)
    }

    func tidyFail(_ failures: [Int64: String]) throws {
        try database.together {
            for (id, reason) in failures { try database.tidy.fail(id, reason) }
        }
        changes.record(try database.tidy.items(differences: Array(failures.keys)), content: false)
    }

    /// 取回来、核对过的几处放进资料库：原来有一份的整个换掉，改成存好的，内容.md 改回本地路径，排进语义搜索。回放好了几处；放不了的记下为什么。
    /// 彻底删除的整条收藏（file 是取回来的整个文件夹）：文件夹挪回原处、核心库照另存的那份写回，列表信息和要搜的字照原始数据补
    func takeBack(_ taken: [(id: Int64, file: URL)]) async throws -> Int {
        // 要整个读的先在外面读好（Library+TidyRead）
        let reads = try await readStaged(taken)
        return try putTaken(taken, reads: reads)
    }

    /// 放这一步中间不让出资料库
    func putTaken(_ taken: [(id: Int64, file: URL)], reads: [Int64: TidyRead]) throws -> Int {
        var done = 0, items: Set<Int64> = [], revived = false, failed: [Int64] = []
        for (id, file) in taken {
            guard let spot = try database.tidy.spot(id) else { continue }
            let folder = root.appending(path: spot.folder, directoryHint: .isDirectory)
            do {
                switch spot.place {
                case .none(let why):
                    try database.tidy.fail(id, why)
                    failed.append(id)
                    continue
                case .newer:
                    try database.tidy.forget(id)
                    continue
                case .file(let item):
                    let target = folder.appending(path: spot.file)
                    // 重新抓取过，又有了：新的那份留着
                    if FileManager.default.fileExists(atPath: target.path) {
                        try database.tidy.forget(id)
                        continue
                    }
                    try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try Self.place(file, at: target, moving: true)
                    try database.tidy.forget(id)
                    items.insert(item)
                case .original(let item):
                    let target = folder.appending(path: spot.file)
                    // 读过以后本机这份又变了：这一回不动，下一回重来
                    guard let read = reads[id], read.local == Stamp(target) else { continue }
                    // 本机这份还在：修改时间一样、内容不一样是坏了，换回备份里那一份；别的留本机的
                    if read.local != nil {
                        if !read.sameTime {
                            // 记下以后又改过。改过、又读不出的盖不得，也不能当办完了
                            if read.readable {
                                try database.tidy.forget(id)
                            } else {
                                try database.tidy.fail(id, "本机这份无法读取，与备份中的不是同一版本，请先移走")
                                failed.append(id)
                            }
                            continue
                        }
                        if read.equal {
                            try rememberOriginal(read.hash, item: item)
                            try database.tidy.forget(id)
                            continue
                        }
                    }
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    try Self.place(file, at: target, moving: true)
                    try rememberOriginal(read.hash, item: item)
                    try database.tidy.forget(id)
                    // 坏的时候做过小图的话，下回照换回来的重做
                    try? FileManager.default.removeItem(at: thumbnailFolder(item: item))
                    items.insert(item)
                case .media(let item, let names, let kind):
                    let media = folder.appending(path: kind.folder, directoryHint: .isDirectory)
                    try FileManager.default.createDirectory(at: media, withIntermediateDirectories: true)
                    // 别的名字先拷好，最后一个挪过去
                    for name in names.dropLast() { try Self.place(file, at: media.appending(path: name), moving: false) }
                    if let last = names.last { try Self.place(file, at: media.appending(path: last), moving: true) }
                    try database.tidy.took(spot, item: item, names: names, at: now())
                    items.insert(item)
                case .whole(let record, let at):
                    guard let item = try putBack(id, spot, record: record, at: at, from: file, read: reads[id]) else { continue }
                    items.insert(item)
                    revived = true
                }
                done += 1
            } catch {
                AgentLog.write("从备份恢复没放好（\(spot.folder)/\(spot.file)）：\(error)")
                try database.tidy.fail(id, "未能写入本机：\(error.localizedDescription)")
                failed.append(id)
            }
        }
        if revived {
            do {
                try Self.backfillPreviews(database, root: root, timeZone: timeZone, sources: sources)
                try Self.backfillSearch(database, root: root, timeZone: timeZone, sources: sources)
            } catch {
                AgentLog.write("整条恢复的收藏，列表信息、要搜的字没补成，下次开后台再补：\(error)")
            }
        }
        let changed = items.sorted()
        for item in changed { relinkContents(item: item) }
        if !changed.isEmpty { changes.record(changed) }
        // 没放成的：开着的详情改写没成的原因（备份整理第 10 张）
        changes.record(try database.tidy.items(differences: failed), content: false)
        queueSemantic(changed)
        return done
    }

    /// 整条恢复放不回去的原因（没留下记录、又收藏过、本机有同名文件夹且里面有东西）；放得回去、不是整条的是 nil
    func wholeRefusal(_ spot: TidyRecords.Spot, same: [Int64: Bool] = [:]) throws -> String? {
        switch spot.place {
        case .none(let why): return why
        case .whole(let record, _):
            if try database.purged.recollected(record) || addedAgain(record, same: same) { return "此收藏已重新收藏，资料库中已有" }
            // 拖进来的文件换个名字放回去（putBack）
            if try database.purged.original(record) != nil { return nil }
            // 别的来源：彻底删除时没删掉的、用户自己放了东西的，不拿备份里的盖掉
            let inside = (try? FileManager.default.contentsOfDirectory(atPath: root.appending(path: spot.folder).path)) ?? []
            return inside.contains { $0 != ".DS_Store" } ? "本机已有同名文件夹，请先移走" : nil
        case .media, .file, .original, .newer: return nil
        }
    }

    /// 拖进来的文件每收一回编号都是新的，照编号认不出是不是又收过：看内容。两边都记过校验值的当场认得出；
    /// 别的等取回来以后和一样大的那几份逐字节比（same，readStaged 在资料库外面比好的）
    func addedAgain(_ record: String, same: [Int64: Bool]) throws -> Bool {
        guard let saved = try database.purged.original(record) else { return false }
        return try database.localFiles.sameSize(saved.bytes).contains { row in
            if let mine = saved.sha256, let theirs = row.sha256 { return mine == theirs }
            return same[row.item] == true
        }
    }

    /// 本机这份就是备份里好的那一份了：记下它的校验值。下一回备份比出它「内容变了」（和坏的那份比）时认得出是换回来的
    private func rememberOriginal(_ hash: String?, item: Int64) throws {
        if let hash { try database.localFiles.setHash(hash, item: item) }
    }

    /// 整条收藏：取回来的文件夹挪回原处、核心库照另存的那份写回，两样一起成；回它的编号。放不回去的记下为什么、回 nil
    private func putBack(_ id: Int64, _ spot: TidyRecords.Spot, record: String, at: String, from staged: URL, read: TidyRead?) throws -> Int64? {
        let local = try database.purged.original(record) != nil, same = read?.same ?? [:]
        // 要比内容的得都比过了（读的时候还没收进来的不算）：没有就下一回重来
        if try uncompared(record).contains(where: { same[$0.item] == nil }) { return nil }
        // 旧 Mac 并过来的拖进来的文件，内容这台已经有了：算已经有了，不多出一条，也不用问
        if local, MergeRecords.isMerge(record), try alreadyHere(id, record: record, same: same, hash: read?.hash) {
            try database.tidy.forget(id)
            return nil
        }
        if let why = try wholeRefusal(spot, same: same) {
            try database.tidy.fail(id, why)
            return nil
        }
        var relative = spot.folder, record = record
        if local {
            if try occupied(relative) { relative = try freeLocalFolder(relative) }
            record = try database.purged.moved(record, to: relative)
        }
        let folder = root.appending(path: relative, directoryHint: .isDirectory)
        // 还在的只会是空的、只有 .DS_Store 的
        if FileManager.default.fileExists(atPath: folder.path) { try FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder.deletingLastPathComponent(), withIntermediateDirectories: true)
        let present = Self.media(in: staged)
        // 旧 Mac 多存的并入这台（备份整理第 11 张）：它的分类、原因这台没有的先建好（各自一回写，放不进下面这一回里）
        if MergeRecords.isMerge(record) { try prepareMerge(record) }
        let item: Int64
        do {
            // 最后才挪：挪不过去，核心库这一次写的全不算
            item = try database.together {
                let item = try database.purged.revive(record, at: at, present: present)
                try database.tidy.forget(id)
                try FileManager.default.moveItem(at: staged, to: folder)
                return item
            }
        } catch {
            // 挪过去了、核心库却没写成：挪回暂存处，不留一个核心库不认得的文件夹（不然下回就成了「本机已有同名文件夹」）
            if !FileManager.default.fileExists(atPath: staged.path) { try? FileManager.default.moveItem(at: folder, to: staged) }
            throw error
        }
        // 删之前就改成从原网站看的（删了图又彻底删除，中间没备份过）：备份里还有它，不放回来，不然留一个看不见的文件
        for name in try database.downloads.remoteFiles(item: item).keys {
            for kind in Contents.File.Kind.folders { try? FileManager.default.removeItem(at: folder.appending(path: kind).appending(path: name)) }
        }
        // 旧 Mac 并过来的带着拆解结果（.拆解.json）：照它认回知识库。认不回来不连累收藏放回去
        do { try knowledge.adopt(item, in: folder, at: now()) } catch { AgentLog.write("知识库：\(relative) 的拆解结果没认回来：\(error)") }
        return item
    }

    /// 一个收藏文件夹里有的图片、视频：「图片/1.webp」
    private nonisolated static func media(in folder: URL) -> Set<String> {
        Set(Contents.File.Kind.folders.flatMap { kind in
            ((try? FileManager.default.contentsOfDirectory(atPath: folder.appending(path: kind).path)) ?? []).map { kind + "/" + $0 }
        })
    }
}
