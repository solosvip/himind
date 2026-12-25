import Foundation
import Testing
@testable import Agent

// HEVC 画面的记号改成苹果认的那种（哔哩哔哩这条线第 06 张，HEVCTag）。
// 防：最清楚的那档只有 HEVC 的，下好了 himind 里放不了；找记号时把画面数据里碰巧一样的字节也改了，画面花掉。
@Suite struct HEVCTagTests {
    static func box(_ name: String, _ body: Data, long: Bool = false) -> Data {
        func bytes(_ value: Int, _ count: Int) -> Data { Data((0..<count).reversed().map { UInt8(truncatingIfNeeded: value >> ($0 * 8)) }) }
        return long ? bytes(1, 4) + Data(name.utf8) + bytes(body.count + 16, 8) + body : bytes(body.count + 8, 4) + Data(name.utf8) + body
    }

    /// 说明表：一条，记号是 tag
    static func table(_ tag: String) -> Data { box("stsd", Data([0, 0, 0, 0, 0, 0, 0, 1]) + box(tag, Data(repeating: 7, count: 30))) }

    /// 文件头里多放一张写着 tag 的说明表（假视频的外壳里没有这一样）
    static func marked(_ file: Data, _ tag: String) throws -> Data {
        let name = try #require(file.range(of: Data("moov".utf8)))
        let start = name.lowerBound - 4, size = file[start..<(start + 4)].reduce(0) { $0 << 8 | Int($1) }
        let body = Data(file[(start + 8)..<(start + size)])
        return Data(file[file.startIndex..<start]) + box("moov", body + box("skip", table(tag))) + Data(file[(start + size)...])
    }

    static func fixed(_ data: Data) throws -> Data {
        let file = TestTemp.root.appending(path: "himind-hevc-\(UUID()).mp4")
        defer { try? FileManager.default.removeItem(at: file) }
        try data.write(to: file)
        try HEVCTag.fix(file)
        return try Data(contentsOf: file)
    }

    @Test("文件头里的 hev1 改成 hvc1，别的一个字节不动；文件头在前在后都找得到，画面那块再大也行", arguments: [false, true])
    func fixes(headerFirst: Bool) throws {
        func file(_ tag: String) -> Data {
            // 画面数据里碰巧有一段和说明表一模一样的
            let header = Self.box("moov", Self.box("trak", Self.table(tag)) + Self.box("trak", Self.table("mp4a")))
            let picture = Self.box("mdat", Self.table("hev1"), long: true)
            return Self.box("ftyp", Data("isom".utf8)) + (headerFirst ? header + picture : picture + header)
        }
        #expect(try Self.fixed(file("hev1")) == file("hvc1"))
        #expect(try Self.fixed(file("hvc1")) == file("hvc1"))
        #expect(try Self.fixed(file("avc1")) == file("avc1"))
    }

    @Test("不是 mp4 的、断在半截的：原样留着，不出错") func odd() throws {
        for data in [Data(), Data("abc".utf8), Data("不是视频，只是一段字".utf8), Self.box("moov", Self.table("hev1")).dropLast(20)] {
            #expect(try Self.fixed(Data(data)) == Data(data))
        }
    }
}
