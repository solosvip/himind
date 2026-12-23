import Compression
import Foundation

/// 只读的压缩包（docx 就是一个 zip）：按名字取一份，全在内存里解开，不往盘上写，包里的名字跳不到任何地方去。
/// 文件是外来的：每处读之前先看够不够长，解开多大有上限，写的大小和实际对不上就算坏了。
struct ZipArchive {
    enum Failure: Error { case broken, locked, tooBig }

    private struct Entry {
        let method: Int
        let locked: Bool
        let compressed: Int
        let size: Int
        let offset: Int
    }

    private let data: Data
    private var entries: [String: Entry] = [:]

    init(_ data: Data) throws {
        self.data = data
        // 结尾那条记录在最后六万多个字节里（后面可能还跟着一段说明）
        guard data.count >= 22, let end = stride(from: data.count - 22, through: max(0, data.count - 22 - 0xFFFF), by: -1)
            .first(where: { (try? number($0, 4)) == 0x0605_4B50 }) else { throw Failure.broken }
        var count = try number(end + 10, 2), at = try number(end + 16, 4)
        // 大到记不下的（Zip64），数目和位置另记在一条记录里
        if count == 0xFFFF || at == 0xFFFF_FFFF {
            guard try number(end - 20, 4) == 0x0706_4B50 else { throw Failure.broken }
            let record = try number(end - 12, 8)
            guard try number(record, 4) == 0x0606_4B50 else { throw Failure.broken }
            count = try number(record + 32, 8)
            at = try number(record + 48, 8)
        }
        for _ in 0..<count {
            guard try number(at, 4) == 0x0201_4B50 else { throw Failure.broken }
            let nameLength = try number(at + 28, 2), extraLength = try number(at + 30, 2), commentLength = try number(at + 32, 2)
            var compressed = try number(at + 20, 4), size = try number(at + 24, 4), offset = try number(at + 42, 4)
            let name = String(decoding: try bytes(at + 46, nameLength), as: UTF8.self)
            var extra = at + 46 + nameLength
            let extraEnd = extra + extraLength
            while extra + 4 <= extraEnd {
                if try number(extra, 2) == 1 {
                    var field = extra + 4
                    if size == 0xFFFF_FFFF { size = try number(field, 8); field += 8 }
                    if compressed == 0xFFFF_FFFF { compressed = try number(field, 8); field += 8 }
                    if offset == 0xFFFF_FFFF { offset = try number(field, 8) }
                }
                extra += try 4 + number(extra + 2, 2)
            }
            let locked = try number(at + 8, 2) & 1 != 0
            let method = try number(at + 10, 2)
            if entries[name] == nil { entries[name] = Entry(method: method, locked: locked, compressed: compressed, size: size, offset: offset) }
            at += 46 + nameLength + extraLength + commentLength
        }
    }

    /// 取一份；包里没有是 nil。limit：解开最多多大
    func part(_ name: String, limit: Int) throws -> Data? {
        guard let entry = entries[name] else { return nil }
        guard !entry.locked else { throw Failure.locked }
        guard entry.size <= limit else { throw Failure.tooBig }
        guard try number(entry.offset, 4) == 0x0403_4B50 else { throw Failure.broken }
        let start = try entry.offset + 30 + number(entry.offset + 26, 2) + number(entry.offset + 28, 2)
        let packed = try bytes(start, entry.compressed)
        switch entry.method {
        case 0:
            guard packed.count == entry.size else { throw Failure.broken }
            return packed
        case 8: return try Self.inflate(packed, size: entry.size)
        default: throw Failure.broken
        }
    }

    private static func inflate(_ packed: Data, size: Int) throws -> Data {
        guard size > 0 else { return Data() }
        guard !packed.isEmpty else { throw Failure.broken }
        // 多留一个字节：实际解出来比写的长，就装满了这一个字节
        var out = Data(count: size + 1)
        let made = out.withUnsafeMutableBytes { to in
            packed.withUnsafeBytes { from in
                compression_decode_buffer(to.bindMemory(to: UInt8.self).baseAddress!, size + 1,
                                          from.bindMemory(to: UInt8.self).baseAddress!, packed.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard made == size else { throw Failure.broken }
        return out.prefix(size)
    }

    private func bytes(_ offset: Int, _ length: Int) throws -> Data {
        guard offset >= 0, length >= 0, offset <= data.count, length <= data.count - offset else { throw Failure.broken }
        let start = data.startIndex + offset
        return data.subdata(in: start..<start + length)
    }

    /// 小端的几个字节
    private func number(_ offset: Int, _ length: Int) throws -> Int {
        let value = try bytes(offset, length).reversed().reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
        guard let number = Int(exactly: value) else { throw Failure.broken }
        return number
    }
}
