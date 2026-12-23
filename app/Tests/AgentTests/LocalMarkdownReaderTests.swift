import Foundation
import Testing
@testable import Agent

/// MD 的读法。文件全是检查里现造的
@Suite struct LocalMarkdownReaderTests {
    private let reader = MarkdownFileReader()

    private func read(_ data: Data) async throws -> LocalFileReading {
        let file = TestTemp.root.appending(path: "himind-md-\(UUID().uuidString).md")
        try data.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        return try await reader.read(file)
    }

    @Test("原文一字不改：属性区、旁边的图、代码块都照收") func verbatim() async throws {
        let text = "---\ntags: [a]\n---\n\n# 标题\n\n![图](images/a.png) ![[b.png]]\n\n```\n  缩进照旧\n```\n"
        let reading = try await read(Data(text.utf8))
        #expect(reading.sections == [.init(text: text)])
        #expect(reading.trouble == nil)
        #expect(reading.pages == nil)
    }

    @Test("GBK 存的（Windows 上常见）不乱码") func gbk() async throws {
        // 「中文笔记」的 GBK 字节
        let reading = try await read(Data([0xD6, 0xD0, 0xCE, 0xC4, 0xB1, 0xCA, 0xBC, 0xC7]))
        #expect(reading.sections == [.init(text: "中文笔记")])
    }

    @Test("开头的 BOM 不当成字") func byteOrderMark() async throws {
        let reading = try await read(Data([0xEF, 0xBB, 0xBF] + Array("# 题".utf8)))
        #expect(reading.sections == [.init(text: "# 题")])
    }

    @Test("空文件：照收，说文件中没有文字") func empty() async throws {
        let reading = try await read(Data())
        #expect(reading.sections.isEmpty)
        #expect(reading.trouble == "文件中没有文字。")
    }

    @Test("认不出是文字的：照收，说读不出") func binary() async throws {
        let reading = try await read(Data([0x00, 0x01, 0x02, 0x03, 0x00, 0x00, 0xFF, 0x00]))
        #expect(reading.sections.isEmpty)
        #expect(reading.trouble == "无法识别文件中的文字，其内容无法搜索。")
    }

    @Test("长得离谱的只取前面两百万字，说一声") func tooLong() async throws {
        let reading = try await read(Data(String(repeating: "一行字\n", count: 600_000).utf8))
        let text = try #require(reading.sections.first).text
        #expect(text.count <= 2_000_000 && text.count > 1_990_000)
        #expect(text.hasSuffix("一行字"))
        #expect(reading.trouble == "文件过长，仅收录前约 200 万字，其余内容无法搜索。可通过「用默认程序打开」查看原文件全文。")
    }
}
