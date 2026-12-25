import Foundation

// HEVC 的画面在 mp4 里有两种记号：hvc1 和 hev1。苹果的播放器只认 hvc1，哔哩哔哩给的写着 hev1——文件好好的，就是打不开
// （2026-12-24 拿真文件试过：标着 hev1 的取不到画面，只把记号改成 hvc1 就取得到）。解码要的参数本来就在文件头里，画面一个字节都不用动。
enum HEVCTag {
    private static let wrong = Data("hev1".utf8), right = Data("hvc1".utf8)

    /// 就地改文件头（moov）里写着 hev1 的那几处；不是 HEVC 的、本来就写对了的不动
    static func fix(_ file: URL) throws {
        let handle = try FileHandle(forUpdating: file)
        defer { try? handle.close() }
        guard let (start, header) = try moov(handle) else { return }
        // 画面的说明表 stsd：名字后面 4 字节版本、4 字节有几条、4 字节这一条多长，再往后 4 个字母就是记号
        var from = header.startIndex
        while let found = header.range(of: Data("stsd".utf8), in: from..<header.endIndex) {
            from = found.upperBound
            let tag = found.upperBound + 12
            guard tag + 4 <= header.endIndex, header[tag..<(tag + 4)] == wrong else { continue }
            try handle.seek(toOffset: start + UInt64(tag - header.startIndex))
            try handle.write(contentsOf: right)
        }
    }

    /// 文件头在第几个字节、里面是什么：一格一格跳过去找，不读画面那一大块
    private static func moov(_ handle: FileHandle) throws -> (start: UInt64, header: Data)? {
        let end = try handle.seekToEnd()
        var at: UInt64 = 0
        while at + 8 <= end {
            try handle.seek(toOffset: at)
            let head = [UInt8](try handle.read(upToCount: 16) ?? Data())
            guard head.count >= 8 else { return nil }
            var size = number(head[0..<4])
            if size == 1, head.count == 16 { size = number(head[8..<16]) }
            if size == 0 { size = end - at }
            guard size >= 8, size <= end - at else { return nil }
            if head[4..<8].elementsEqual("moov".utf8) {
                try handle.seek(toOffset: at)
                return (at, try handle.read(upToCount: Int(size)) ?? Data())
            }
            at += size
        }
        return nil
    }

    private static func number(_ bytes: ArraySlice<UInt8>) -> UInt64 { bytes.reduce(0) { $0 << 8 | UInt64($1) } }
}
