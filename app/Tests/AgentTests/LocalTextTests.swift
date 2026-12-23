import Foundation
import Testing
@testable import Agent

private let gb18030 = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)))

/// 文字类文件（MD、纯文本）共用的：认编码、太长只取前面
@Suite struct LocalTextTests {
    private func read(_ data: Data) throws -> (text: String, shortened: Bool)? {
        let file = TestTemp.root.appending(path: "himind-decode-\(UUID().uuidString).txt")
        try data.write(to: file)
        return try LocalText.read(file)
    }

    private func text(_ data: Data) throws -> String? { try read(data)?.text }

    @Test("UTF-8，带不带 BOM 都认") func utf8() throws {
        #expect(try text(Data("第一行\n第二行".utf8)) == "第一行\n第二行")
        #expect(try text(Data([0xEF, 0xBB, 0xBF]) + Data("带记号的".utf8)) == "带记号的")
    }

    @Test("GBK 的不乱码") func gbk() throws {
        #expect(try text(try #require("中文内容，龘靐齉".data(using: gb18030))) == "中文内容，龘靐齉")
    }

    @Test("UTF-16：带 BOM 的两种顺序，和不带 BOM 的") func utf16() throws {
        let little = try #require("Hello 中文\n第二行".data(using: .utf16LittleEndian))
        let big = try #require("Hello 中文\n第二行".data(using: .utf16BigEndian))
        #expect(try text(Data([0xFF, 0xFE]) + little) == "Hello 中文\n第二行")
        #expect(try text(Data([0xFE, 0xFF]) + big) == "Hello 中文\n第二行")
        #expect(try text(little) == "Hello 中文\n第二行")
        #expect(try text(big) == "Hello 中文\n第二行")
    }

    @Test("全是中文、只有换行带零字节的 UTF-16（不带 BOM）也认得出：「一」的低位字节就是零") func chineseUTF16() throws {
        let source = String(repeating: "这一行全是汉字没有英文\n", count: 40)
        #expect(try text(try #require(source.data(using: .utf16LittleEndian))) == source)
    }

    @Test("混进个把零字节的照原来的编码读，不当成 UTF-16") func strayZero() throws {
        var data = Data(String(repeating: "2026-01-01 一行日志\n", count: 100).utf8)
        data.insert(0, at: 24)
        #expect(try text(data)?.hasPrefix("2026-01-01 一行日志\n") == true)
    }

    @Test("根本不是文字（改了后缀的图）：认不出") func notText() throws {
        let png: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 13, 0x49, 0x48, 0x44, 0x52, 0, 0, 1, 0]
        #expect(try text(Data(png)) == nil)
    }

    @Test("几个 G 的不整个读进来：只读前面，截在换行上，中文不劈成半个") func head() throws {
        let data = try #require(String(repeating: "这是很长很长的一行字，重复很多很多遍。\n", count: 250_000).data(using: gb18030))
        #expect(data.count > LocalText.maxBytes)
        let found = try #require(try read(data))
        #expect(found.shortened)
        #expect(found.text.hasSuffix("重复很多很多遍。\n"))
    }

    @Test("一个换行都没有的大文件：末尾的半个字丢掉") func headWithoutNewline() throws {
        let found = try #require(try read(Data(String(repeating: "汉", count: 3_000_000).utf8)))
        #expect(found.shortened)
        #expect(found.text.utf8.count == LocalText.maxBytes / 3 * 3)
        #expect(found.text.last == "汉")
    }

    @Test("超过两百万字的只留前面：有换行的断在换行上") func limited() {
        #expect(LocalText.limited("短的") == ("短的", false))
        let lines = LocalText.limited(String(repeating: "九个字加换行一二三\n", count: 250_000))
        #expect(lines.cut)
        #expect(lines.text.count <= LocalText.maxCharacters)
        #expect(lines.text.hasSuffix("一二三"))
        let solid = LocalText.limited(String(repeating: "汉", count: LocalText.maxCharacters + 5))
        #expect(solid.text.count == LocalText.maxCharacters)
    }
}
