import Foundation
import Testing
@testable import Agent

@Suite struct LocalTextReaderTests {
    private func read(_ source: String) async throws -> LocalFileReading {
        try await read(Data(source.utf8))
    }

    private func read(_ data: Data) async throws -> LocalFileReading {
        let file = TestTemp.root.appending(path: "himind-text-\(UUID().uuidString).txt")
        try data.write(to: file)
        return try await TextFileReader().read(file)
    }

    @Test("原文里像排版记号的字按原样显示；缩进和多余的空行去掉") func literal() async throws {
        let source = "# 不是标题\r\n- 不是列表\r\n1. 不是编号\r\n\r\n\r\n\r\n    缩进的话 **不加粗** ==不高亮== %%不是注释%% &amp; 结尾 ^abc"
        let expected = "\\# 不是标题\n\\- 不是列表\n1\\. 不是编号\n\n缩进的话 \\*\\*不加粗\\*\\* \\=\\=不高亮\\=\\= \\%\\%不是注释\\%\\% \\&amp; 结尾 \\^abc"
        #expect(try await read(source).sections == [.init(text: expected)])
    }

    @Test("太长的只取前面，说清楚") func long() async throws {
        let reading = try await read(String(repeating: String(repeating: "长", count: 1000) + "\n", count: 2100))
        #expect(try #require(reading.sections.first?.text).count <= LocalText.maxCharacters)
        #expect(reading.trouble == LocalText.tooLong)
    }

    @Test("根本不是文字的：照收，说读不出") func notText() async throws {
        let reading = try await read(Data([0x89, 0x50, 0x4E, 0x47, 0, 0, 0, 13, 0x49, 0x48, 0x44, 0x52, 0, 0, 1, 0]))
        #expect(reading.sections.isEmpty)
        #expect(reading.trouble == LocalText.unreadable)
    }

    @Test("空文件、只有空白的：照收，说清楚") func empty() async throws {
        #expect(try await read("").trouble == "文件中没有文字。")
        #expect(try await read(" \n\n\t\n").trouble == "文件中没有文字。")
    }
}
