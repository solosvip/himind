import Foundation

// 还原以后核对（备份整理第 09 张）：核心库写着存好了、硬盘上却没有的图片、视频（拍那份备份时就缺），改成只记地址，
// 窗口里从原网站看，不显示坏图；内容.md 跟着指向原地址。在备份里有、记着的差异里仍算「本机异常」，不算用户删的。
// 一批批问核心库要名字，看硬盘在资料库外面做（不占着它，收件、列表照常）；断了、重来一遍都不要紧：改过的不再是存好的。
struct RestoreSettle: Sendable {
    /// 一批看几个文件
    static let batch = 500

    let library: Library

    /// 回改了几个
    func run(batch: Int = Self.batch) async throws -> Int {
        var after: Int64 = 0, count = 0
        while true {
            try Task.checkCancellation()
            let stored = try await library.restoreStored(after: after, limit: batch)
            guard let last = stored.last else { return count }
            let root = library.root
            let absent = stored.filter { Self.absent($0, in: root) }
            if !absent.isEmpty { count += try await library.unloadAbsent(absent) }
            after = last.row
        }
    }

    /// 硬盘上确实没有：只认「没有这个文件」，读不了（没有权限、外接硬盘出错）的不算，不能因为一时读不到就当成没有
    static func absent(_ file: RestoreQueue.Stored, in root: URL) -> Bool {
        var info = stat()
        var path = root.path
        while path.count > 1, path.hasSuffix("/") { path.removeLast() }
        return lstat(path + "/" + file.folder + "/" + file.place, &info) != 0 && (errno == ENOENT || errno == ENOTDIR)
            && lstat(path + "/" + Library.Area.database.rawValue, &info) == 0
    }
}
