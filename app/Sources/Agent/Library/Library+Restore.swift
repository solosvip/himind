import Foundation

// 从备份还原（第 1 段第 30 张工单，Restorer）要问资料库的几样：空不空、要下哪些文件夹、一条收藏的文件夹在哪；
// 还原以后核对（备份整理第 09 张，RestoreSettle）：写着存好了的有哪些，缺的改成只记地址。
extension Library {
    func restoreItemCount() throws -> Int {
        try database.restoreQueue.itemCount()
    }

    /// 那份备份拍的时候已经有的收藏一共几条
    func restoreTotal(notAfter: Date) throws -> Int {
        try database.restoreQueue.total(notAfter: CoreDatabase.timestamp(notAfter))
    }

    func restoreBatch(after: (savedAt: String, id: Int64)?, notAfter: Date, limit: Int) throws -> [RestoreQueue.Folder] {
        try database.restoreQueue.batch(after: after, notAfter: CoreDatabase.timestamp(notAfter), limit: limit)
    }

    /// 一条收藏的文件夹（相对资料库）；没有这一条是 nil
    func folder(of item: Int64) throws -> String? {
        try database.folder(of: item)
    }

    /// 写着存好了的图片、视频，一批
    func restoreStored(after: Int64, limit: Int) throws -> [RestoreQueue.Stored] {
        try database.restoreQueue.stored(after: after, limit: limit)
    }

    /// 还原以后发现缺的：改成只记地址，内容.md 改写原地址。刚看完又有了的（这当中下好了）不动。回改了几个
    func unloadAbsent(_ files: [RestoreQueue.Stored]) throws -> Int {
        let root = root
        let gone = files.filter { RestoreSettle.absent($0, in: root) }
        guard !gone.isEmpty else { return 0 }
        try database.restoreQueue.unload(gone, at: now())
        for file in gone where file.kind != .video { try? FileManager.default.removeItem(at: thumbnailURL(item: file.item, name: file.name)) }
        let items = Array(Set(gone.map(\.item))).sorted()
        try database.backfill.queueOwnCovers(at: now())
        for item in items { relinkContents(item: item) }
        changes.record(items)
        removeMediaSemantic(gone.map { ($0.item, $0.place) })
        queueSemantic(items)
        return gone.count
    }
}
