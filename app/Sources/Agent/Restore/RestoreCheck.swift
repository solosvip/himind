import Foundation

// 还原完逐个核对（第 1 段第 30 张工单；第 44 张改成边读边比）：restic ls 印一行交进来一行，当场看资料库里这个文件在不在、大小对不对。
// 只留下对不上的个数和前几个的名字：备份里有几百万个文件，内存里也只有这几样（以前把整份清单读进来再比，百万条时要好几 GB）。
// 数据库的快照不算（还原时另外换上）。restic 在读输出的线程上一行一行交进来，叫的人在 restic 退出后读结果；锁只为两边各在一个线程上。
final class RestoreCheck: @unchecked Sendable {
    /// 对不上的留几个名字给人看
    static let examples = 3

    private struct Node: Decodable {
        var type: String?
        var path: String?
        var size: Int64?
    }

    /// 资料库最外层的完整路径（不带结尾的 /）：拼路径用字符串接，不用 URL（百万个文件时 URL 拼一回比看文件还慢）
    private let root: String
    private let decoder = JSONDecoder()
    private let lock = NSLock()
    private var wrong = 0
    private var named: [String] = []

    init(root: URL) {
        var path = root.path
        while path.count > 1, path.hasSuffix("/") { path.removeLast() }
        self.root = path
    }

    /// restic ls --json 的一行：是文件、不是数据库的快照，资料库里没有或者大小不对就记一个
    func add(_ line: String) {
        lock.withLock {
            guard let node = try? decoder.decode(Node.self, from: Data(line.utf8)), node.type == "file", let path = node.path,
                  !path.hasPrefix("/" + Library.backupSnapshot + "/")
            else { return }
            // lstat 看在不在、多大（和 attributesOfItem 一样不跟着替身走）；没有的文件 attributesOfItem 要造一个出错对象，慢七倍
            var info = stat()
            let size: Int64? = lstat(root + path, &info) == 0 ? Int64(info.st_size) : nil
            guard size == nil || (node.size != nil && size != node.size) else { return }
            wrong += 1
            if named.count < Self.examples { named.append(String(path.dropFirst())) }
        }
    }

    /// 一共几个对不上
    var count: Int { lock.withLock { wrong } }

    /// 前几个对不上的（照 restic 列出来的顺序，从资料库最外层算起）
    var examples: [String] { lock.withLock { named } }

    /// 给人看的一句；都对得上是 nil
    var message: String? {
        lock.withLock {
            wrong == 0 ? nil : "不一致的文件：\(named.joined(separator: "、"))\(wrong > named.count ? " 等 \(wrong) 个" : "")"
        }
    }
}
