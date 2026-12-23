import Foundation

// 彻底删除拖进来的文件时的收尾（备份整理的另存记录要它的校验值）：文件夹挪进缓存、当场回话，后台算完再真删。

extension Library {
    static let discardingFolder = "删除中"

    /// 这几条里彻底删除时要算校验值的（拖进来的）：条 → 原件名。一个备份位置都没有时不另存那一份，用不着
    func originalsToHash(_ items: [Int64]) throws -> [Int64: String] {
        guard try !database.backups.all().isEmpty else { return [:] }
        return Dictionary(uniqueKeysWithValues: try items.compactMap { item in try database.localFiles.path(of: item).map { (item, $0.name) } })
    }

    /// 彻底删除的收尾：原件的校验值记进另存的那份（以后并入旧 Mac 认得出「这个文件这台删过」），算完才真删。
    /// 几个 G 要算好几秒，不让人等着：文件夹当场挪进缓存，后台算。回 false 是没挪动，调用的地方当场删
    func discardLater(_ folder: String, original name: String) -> Bool {
        let aside = self.folder(.cache).appending(path: Self.discardingFolder).appending(path: UUID().uuidString, directoryHint: .isDirectory)
        do {
            try FileManager.default.createDirectory(at: aside.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: root.appending(path: folder, directoryHint: .isDirectory), to: aside)
        } catch {
            return false
        }
        discarding = Task { [before = discarding] in
            await before?.value
            let hash = await Task.detached(priority: .utility) { try? FileDownload.hash(aside.appending(path: name)) }.value
            do {
                if let hash { try database.purged.setHash(hash, folder: folder) }
                try FileManager.default.removeItem(at: aside)
            } catch {
                AgentLog.write("彻底删除的 \(folder) 没收拾完：\(error)")
            }
        }
        return true
    }

    /// 等后台收拾完
    func finishDiscarding() async { await discarding?.value }

    /// 上回没收拾完就退出的，开起来时删掉
    static func clearDiscarded(root: URL) {
        try? FileManager.default.removeItem(at: root.appending(path: Area.cache.rawValue).appending(path: discardingFolder))
    }
}
