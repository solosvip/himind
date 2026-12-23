import Foundation

// 两个文件内容一样不一样（备份整理待定第 211 张）：系统自带的 contentsEqual 比两个 2 GB 的文件要 48 秒，自己按块读着比不到 1 秒。
enum FileContents {
    private static let chunk = 8 << 20

    /// 大小不一样、哪个打不开、读到一半出错都算不一样
    static func equal(_ a: URL, _ b: URL) -> Bool {
        let size = { (file: URL) in (try? FileManager.default.attributesOfItem(atPath: file.path))?[.size] as? Int64 }
        guard let bytes = size(a), bytes == size(b), let one = try? FileHandle(forReadingFrom: a) else { return false }
        defer { try? one.close() }
        guard let other = try? FileHandle(forReadingFrom: b) else { return false }
        defer { try? other.close() }
        while true {
            // 读出来的一块用完就放掉，不然几个 G 全堆在内存里
            let verdict: Bool? = autoreleasepool {
                guard let x = try? read(one), let y = try? read(other), x == y else { return false }
                return x.isEmpty ? true : nil
            }
            if let verdict { return verdict }
        }
    }

    /// 读满一块（到头了就短一些）
    private static func read(_ handle: FileHandle) throws -> Data {
        var data = Data()
        while data.count < chunk, let more = try handle.read(upToCount: chunk - data.count), !more.isEmpty { data.append(more) }
        return data
    }
}
