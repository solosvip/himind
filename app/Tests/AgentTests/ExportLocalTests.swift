import Foundation
import Shared
import Testing
@testable import Agent

// 导出电脑上的文件（电脑上的文件第 05 张）：导原件给文件本身；导 MD、网页时原件和 内容.md 放在一起，链接不断。
@Suite struct ExportLocalTests {
    @Test("电脑上的文件导出：导原件给文件本身、重名不盖掉；MD、网页的文件夹里带着原件；原件丢了说得出来")
    func originals() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let data = Data("# 导出用的笔记\n".utf8)
        let added = try await LocalFilesTests.added(agent, "笔记.md", data)
        let out = TestTemp.root.appending(path: "himind-export-local-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: out) }
        let export = { (format: ExportAPI.Format) async throws -> ExportAPI.State in
            _ = try await agent.agent.exporter.start(ExportAPI.Request(ids: [added.id], format: format, folder: out.path))
            await agent.agent.exporter.idle()
            return await agent.agent.exporter.state()
        }

        for name in ["笔记.md", "笔记 2.md"] {
            let path = try #require(try await export(.media).saved.last)
            #expect(URL(filePath: path).lastPathComponent == name)
            #expect(try Data(contentsOf: URL(filePath: path)) == data)
        }
        for format in [ExportAPI.Format.markdown, .html] {
            let state = try await export(format)
            let folder = URL(filePath: try #require(state.saved.last), directoryHint: .isDirectory)
            #expect(try Data(contentsOf: folder.appending(path: "笔记.md")) == data, "\(format)")
            #expect(state.missing == 0, "\(format)")
        }

        let folder = try #require(try agent.rows("SELECT folder FROM items WHERE id = \(added.id)").first?[0].text)
        try FileManager.default.removeItem(at: agent.library.appending(path: folder).appending(path: "笔记.md"))
        #expect(try await export(.media).failures == ["本机文件已丢失"])
        #expect(try await export(.markdown).missing == 1)
    }
}
