import Foundation
import Shared

// 内容.md 在哪（第 1 段第 17 张工单，Shared 的 ContentPaths）：复制路径给 AI、详情里「给 AI」那一行都用这里算的路径。
extension Library {
    /// 这几条的 内容.md 的完整路径：按问的先后，重复的只给一次；没有这一条了、文件不在的不给
    func contentPaths(_ ids: [Int64]) throws -> [ContentPaths.Entry] {
        let folders = try database.folders(of: Array(Set(ids)))
        var seen = Set<Int64>()
        return ids.compactMap { id in
            guard seen.insert(id).inserted, let folder = folders[id] else { return nil }
            let path = contentPath(folder: folder)
            return FileManager.default.fileExists(atPath: path) ? ContentPaths.Entry(id: id, path: path) : nil
        }
    }

    /// 这个文件夹（相对资料库）里 内容.md 的完整路径
    func contentPath(folder: String) -> String {
        root.appending(path: folder, directoryHint: .isDirectory).appending(path: Self.contentsFile).path(percentEncoded: false)
    }
}
