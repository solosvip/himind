import Foundation
import Shared

// 恢复演练（第 1 段第 30 张工单；规格用户故事 85，施工地图「restic 和 rclone 怎么装进 himind」）：看备份真的还原得出来。
// 每个目的地每月一回，接在成功的备份后面（BackupSchedule.drillDue）；设置里也能点「恢复演练」（Backups.startDrill）。两步：
// ① restic check --read-data-subset 抽查一部分备份数据（下下来解密、核对），看备份本身坏没坏；
// ② 从最近一份里随机挑最多 drillFiles 个文件还原到 缓存/恢复演练/（对完就删），和本机的逐个字节对。
//    要多少读多少（第 44 张）：先从核心库随机抽两倍条数的收藏（ItemSampler，一回只读一行），只叫 restic 列这几个文件夹（ls --recursive 加文件夹），
//    从里面挑；不读整份备份的文件清单（百万条时几百万行）。收藏以外的文件（设置、头像这些）不抽。
//    数据库的快照、太大的（drillMaxBytes）、备份以后本机改过的（改的时间晚于那一份、或者大小不一样）不挑：对不上也不怪备份。
// 结果记进核心库（BackupRecords 的 drill）：设置里那一行照它标黄，没通过的通知一回（Backups+Schedule 的 newWarnings）。
// 后台要退出时（被取消）不记结果，下回再演练。
extension Backups {
    /// 演练一个目的地，记下结果
    func drill(_ destination: BackupRecords.Destination, password: String) async {
        let result = await rehearse(destination, password: password)
        if Task.isCancelled { return }
        do {
            _ = try await library.recordBackupDrill(id: destination.id, ok: result.message == nil, files: result.files, message: result.message)
            AgentLog.write("「\(destination.name)」恢复演练：\(result.message ?? "通过，还原了 \(result.files) 个文件来对")")
        } catch {
            AgentLog.write("恢复演练的结果没记下来（\(destination.name)）：\(error)")
        }
    }

    /// 做一回：回还原了几个文件来对，没通过时 message 说为什么
    private func rehearse(_ destination: BackupRecords.Destination, password: String) async -> (files: Int, message: String?) {
        if destination.kind == .folder, !Self.reachable(destination.location) {
            return (0, "找不到 \(destination.location)：外接硬盘未连接")
        }
        let target: Restic.Target
        switch await self.target(of: destination) {
        case .failure(let invalid): return (0, invalid.message)
        case .success(let (found, place)):
            target = found
            if let place {
                switch await reach(target, place, password: password) {
                case .found: break
                case .empty: return (0, "此位置找不到备份，可能已被删除或移走")
                case .failed(let invalid): return (0, invalid.message)
                }
            }
        }
        do {
            var checked = try await restic.run(["check", "--read-data-subset=\(BackupAPI.drillSubset)"], target: target, password: password)
            if checked.code == Restic.Code.locked {
                // 上次没退干净留下的锁：只放掉已经没人用的，再来一次（和备份一样）
                _ = try await restic.run(["unlock"], target: target, password: password)
                checked = try await restic.run(["check", "--read-data-subset=\(BackupAPI.drillSubset)"], target: target, password: password)
            }
            if Task.isCancelled { return (0, nil) }
            guard checked.code == 0 else { return (0, Self.checkFailed(checked)) }

            await claim(destination, target, password: password)
            let folders = try await library.drillFolders(count: BackupAPI.drillFiles * 2)
            if folders.isEmpty { return (0, nil) }  // 还没有收藏：没东西可对
            let listed = try await restic.run(Self.listArguments(folders, own: try await ownFilter()), target: target, password: password, keep: true)
            if Task.isCancelled { return (0, nil) }
            guard listed.code == 0, let newest = Self.listing(listed.output) else {
                return (0, "无法读取最近一个版本的文件列表：\(listed.said.isEmpty ? "restic 退出码 \(listed.code)" : listed.said)")
            }
            let picked = Self.pick(newest.files, taken: newest.time, root: library.root)
            if picked.isEmpty { return (0, nil) }

            let folder = library.backupDrillFolder.appending(path: UUID().uuidString, directoryHint: .isDirectory)
            defer { try? FileManager.default.removeItem(at: folder) }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let includes = picked.flatMap { ["--include", Restorer.pattern($0)] }
            let restored = try await restic.run(["restore", newest.id, "--target", folder.path] + includes, target: target, password: password)
            if Task.isCancelled { return (0, nil) }
            guard restored.code == 0 else { return (0, "未能还原抽查的文件：\(restored.said.isEmpty ? "restic 退出码 \(restored.code)" : restored.said)") }
            let wrong = picked.filter { path in
                !FileManager.default.contentsEqual(atPath: folder.appending(path: path).path, andPath: library.root.appending(path: path).path)
            }
            guard wrong.isEmpty else {
                let names = wrong.prefix(3).joined(separator: "、") + (wrong.count > 3 ? " 等" : "")
                return (picked.count, "随机还原的 \(picked.count) 个文件中，有 \(wrong.count) 个与本机不一致：\(names)")
            }
            return (picked.count, nil)
        } catch {
            return (0, "\(error)")
        }
    }

    /// 抽查没过时给人看的一句
    static func checkFailed(_ finished: Restic.Finished) -> String {
        let broken = finished.summary?.numErrors ?? 0
        if broken > 0 || !finished.unreadable.isEmpty {
            return "抽查备份数据时发现 \(max(broken, 1)) 处损坏，此位置的备份可能无法完整还原，建议再添加一个备份位置"
        }
        if finished.code == Restic.Code.wrongPassword { return "备份密码与此位置的备份不匹配" }
        if finished.code == Restic.Code.noRepository { return "此位置找不到备份，可能已被删除或移走" }
        return "抽查失败：\(finished.said.isEmpty ? "restic 退出码 \(finished.code)" : finished.said)"
    }

    /// 一个文件在备份里的样子（path 从资料库最外层算起，不带开头的 /）
    struct Listed: Equatable, Sendable {
        var path: String
        var size: Int64
    }

    /// 只列抽到的这几个文件夹（连同里面的「图片」这些子文件夹）：最近一份、这个资料库的（own 是 ownFilter）。路径从备份的最外层算起
    static func listArguments(_ folders: [String], own: [String]) -> [String] {
        ["ls", "latest"] + own + ["--recursive"] + folders.map { "/" + $0 }
    }

    /// restic ls --json 的结果：最前面一行是那一份（编号、什么时候的），后面一行一个文件或文件夹；读不出来回 nil
    static func listing(_ lines: [String]) -> (id: String, time: Date, files: [Listed])? {
        struct Node: Decodable {
            var structType: String?
            var id: String?
            var time: String?
            var type: String?
            var path: String?
            var size: Int64?
        }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        var snapshot: (id: String, time: Date)?
        var files: [Listed] = []
        for line in lines {
            guard let node = try? decoder.decode(Node.self, from: Data(line.utf8)) else { continue }
            if node.structType == "snapshot", let id = node.id, let time = node.time.flatMap(Restic.time) {
                snapshot = (id, time)
            } else if node.type == "file", let path = node.path, path.hasPrefix("/") {
                files.append(Listed(path: String(path.dropFirst()), size: node.size ?? 0))
            }
        }
        return snapshot.map { ($0.id, $0.time, files) }
    }

    /// 挑来对的：数据库的快照、太大的、空的、本机没有的、备份以后本机改过的不挑；剩下的随机挑最多 count 个。
    /// 先打乱再一个个看，够了就停：几十万个文件时不用每个都去问本机的大小和时间
    static func pick(_ files: [Listed], taken: Date, root: URL, count: Int = BackupAPI.drillFiles,
                     using random: inout some RandomNumberGenerator) -> [String] {
        let usable = files.shuffled(using: &random).lazy.filter { file in
            guard !file.path.hasPrefix(Library.backupSnapshot + "/"), file.size > 0, file.size <= BackupAPI.drillMaxBytes,
                  let local = try? FileManager.default.attributesOfItem(atPath: root.appending(path: file.path).path),
                  (local[.size] as? NSNumber)?.int64Value == file.size,
                  let changed = local[.modificationDate] as? Date
            else { return false }
            return changed <= taken
        }
        return Array(usable.prefix(count).map(\.path))
    }

    static func pick(_ files: [Listed], taken: Date, root: URL, count: Int = BackupAPI.drillFiles) -> [String] {
        var random = SystemRandomNumberGenerator()
        return pick(files, taken: taken, root: root, count: count, using: &random)
    }
}
