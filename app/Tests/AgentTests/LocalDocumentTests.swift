import Foundation
import Shared
import Testing
@testable import Agent

// PDF、MD 拖进来进「文件」（电脑上的文件第 03 张）：认得下、内容.md 按页分开、列表和详情给得出、里面的字搜得到
@Suite(.serialized) struct LocalDocumentTests {
    static func added(_ agent: TestAgent, _ name: String, _ data: Data) async throws -> LocalFilesAPI.Added {
        let token = UUID().uuidString
        let folder = agent.agent.library.staging.appending(path: token)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: folder.appending(path: name))
        let body = try JSONEncoder().encode(LocalFilesAPI.Add(staged: token + "/" + name, bytes: Int64(data.count)))
        let reply = try await agent.send("POST", LocalFilesAPI.add, body: body, origin: nil)
        #expect(reply.status == 200, "\(reply.body)")
        return try JSONDecoder().decode(LocalFilesAPI.Added.self, from: reply.data)
    }

    private static func pdf(_ pages: [[String]], userPassword: String? = nil) throws -> Data {
        // 只给打开密码系统不加密，连所有者密码一起给
        let url = try TestPDF.make(pages, userPassword: userPassword, ownerPassword: userPassword.map { _ in "owner" })
        defer { try? FileManager.default.removeItem(at: url) }
        return try Data(contentsOf: url)
    }

    static func items(_ agent: TestAgent, _ more: String = "") async throws -> [WindowAPI.Item] {
        let reply = try await agent.get(WindowAPI.items + "?source=file" + more)
        return try WindowAPI.decoder.decode(WindowAPI.Page.self, from: reply.data).items
    }

    static func detail(_ agent: TestAgent, _ id: Int64) async throws -> MediaDetail.Document {
        let reply = try await agent.get(MediaDetail.path + "?id=\(id)")
        #expect(reply.status == 200, "\(reply.body)")
        return try WindowAPI.decoder.decode(MediaDetail.Document.self, from: reply.data)
    }

    static func content(_ agent: TestAgent, _ id: Int64) async throws -> (folder: String, text: String) {
        let reply = try await agent.get(ContentPaths.path + "?ids=\(id)")
        let paths = try WindowAPI.decoder.decode(ContentPaths.Paths.self, from: reply.data).paths
        let file = URL(filePath: try #require(paths.first).path)
        return (file.deletingLastPathComponent().path, try String(contentsOf: file, encoding: .utf8))
    }

    @Test("「文件」这一栏现在能收 PDF、MD、Word、TXT") func kinds() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let reply = try await agent.get(LocalFilesAPI.kinds)
        let kinds = try JSONDecoder().decode(LocalFilesAPI.Kinds.self, from: reply.data).kinds.filter { $0.source == "file" }
        #expect(kinds.map(\.label) == ["文件", "文件", "文件", "文件"])
        #expect(kinds.map(\.name) == ["PDF", "MD", "Word", "TXT"])
        #expect(kinds.flatMap(\.extensions) == ["pdf", "markdown", "md", "docx", "txt"])
    }

    #if os(macOS)
    // 只在 Mac 上：造 PDF、读 PDF 都靠系统的 PDF 框架
    @Test("PDF：进「收藏/文件/」，内容.md 按页分开，列表写页数，详情给能直接显示的地址，里面的字搜得到") func pdfDocument() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let data = try Self.pdf([["第一页讲机器学习。"], ["第二页讲别的事情。"]])
        let added = try await Self.added(agent, "讲义.pdf", data)
        #expect(added.source == "file")
        let (folder, text) = try await Self.content(agent, added.id)
        #expect(folder.hasSuffix("收藏/文件/2026-11-10 讲义"))
        #expect(text.contains("页数: 2"))
        #expect(text.contains("## 第 1 页\n\n第一页讲机器学习。\n\n## 第 2 页\n\n第二页讲别的事情。"))
        let item = try #require(try await Self.items(agent).first)
        #expect(item.lead == "讲义")
        #expect(item.file?.ext == "PDF" && item.file?.pages == 2)
        let detail = try await Self.detail(agent, added.id)
        #expect(detail == MediaDetail.Document(id: added.id, pdf: "himind://files/local/\(added.id)/original", pages: 2, trouble: nil))
        let file = try await agent.get("/v1/files/local/\(added.id)/original")
        #expect(file.status == 200 && file.data == data && file.headers["content-type"] == "application/pdf")
        #expect(try await Self.items(agent, "&q=%E6%9C%BA%E5%99%A8%E5%AD%A6%E4%B9%A0").map(\.id) == [added.id])
    }

    @Test("加了密码、整份是图的 PDF：照收，详情写明搜不到里面的字") func unreadablePDF() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let locked = try await Self.added(agent, "合同.pdf", try Self.pdf([["机密"]], userPassword: "open-sesame"))
        #expect(try await Self.detail(agent, locked.id).trouble == "文件已加密，其内容无法搜索。")
        let scanned = try await Self.added(agent, "扫描.pdf", try Self.pdf([[], []]))
        let detail = try await Self.detail(agent, scanned.id)
        #expect(detail.trouble == "文件中没有可识别的文字（可能是扫描件），其内容无法搜索。" && detail.pageCount == 2)
        #expect(try await Self.content(agent, scanned.id).text.contains("其内容无法搜索"))
    }

    @Test("列表那一行：PDF 不带正文第一句（不然详情里冒出「一句话概括」）") func pdfRowSummary() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await Self.added(agent, "讲义.pdf", try Self.pdf([["第一页。"]]))
        let item = try #require(try await Self.items(agent).first)
        #expect(item.file?.name == "讲义.pdf" && item.file?.summary == nil && item.summary == nil)
    }
    #endif

    @Test("MD：详情给原文（旁边的图留着原样，阅读页自己写成占位），里面的字搜得到") func markdownDocument() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let text = "# 读书笔记\n\n![图](配图/a.png)\n\n关键是复利思维。\n"
        let added = try await Self.added(agent, "笔记.md", Data(text.utf8))
        let item = try #require(try await Self.items(agent).first)
        #expect(item.file?.ext == "MD" && item.file?.pages == nil)
        #expect(try await Self.detail(agent, added.id) == MediaDetail.Document(id: added.id, markdown: text, trouble: nil))
        #expect(try await Self.items(agent, "&q=%E5%A4%8D%E5%88%A9").map(\.id) == [added.id])
    }

    @Test("详情的字段和样例一样（网页那边照同一份读，app/Tests/Samples/WindowMessages.json）") func samples() throws {
        let file = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../Samples/WindowMessages.json").standardizedFileURL
        let all = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        for name in ["localPdfDetail", "localMdDetail"] {
            let sample = try #require(all[name] as? [String: Any])
            let data = try JSONSerialization.data(withJSONObject: sample)
            let detail = try WindowAPI.decoder.decode(MediaDetail.Document.self, from: data)
            let back = try #require(try JSONSerialization.jsonObject(with: WindowAPI.encoder.encode(detail)) as? [String: Any])
            #expect(NSDictionary(dictionary: back) == NSDictionary(dictionary: sample), "\(name)")
        }
    }

    @Test("按文件名排：中文按拼音、数字按大小，和网页一个顺序；翻页的位置照这个顺序算") func byName() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        for name in ["b.md", "a.md", "笔记10.md", "笔记2.md", "安排.md", "报告.md", "Z.md"] {
            _ = try await Self.added(agent, name, Data(name.utf8))
        }
        func page(_ more: String) async throws -> WindowAPI.Page {
            let reply = try await agent.get(WindowAPI.items + "?source=file&order=name" + more)
            #expect(reply.status == 200, "\(reply.body)")
            return try WindowAPI.decoder.decode(WindowAPI.Page.self, from: reply.data)
        }
        func names(_ page: WindowAPI.Page) -> [String] { page.items.compactMap(\.file?.name) }
        let all = try await page("")
        #expect(names(all) == ["安排.md", "报告.md", "笔记2.md", "笔记10.md", "a.md", "b.md", "Z.md"])
        #expect(all.total == 7 && all.start == 0)
        let third = all.items[2].id
        let below = try await page("&limit=2&before=\(third)")
        #expect(names(below) == ["笔记10.md", "a.md"] && below.start == 3)
        let above = try await page("&limit=5&after=\(third)")
        #expect(names(above) == ["安排.md", "报告.md"] && above.start == 0)
        let middle = try await page("&limit=3&around=\(third)")
        #expect(names(middle) == ["报告.md", "笔记2.md", "笔记10.md"] && middle.start == 1)
    }

    @Test("列表那一行：MD 带正文第一句（跳过属性区、标题、列表、引用、代码、图，去掉写法记号）") func rowSummary() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let text = "---\ntags: [a]\n---\n\n# 标题\n\n> 引用的话\n\n- 清单\n\n```\ncode\n```\n\n![图](a.png)\n![[b.png]]\n\n"
            + "今天定了**三件事**：先做[目录](http://example.com)，再看 [[周报模板|模板]] 和 ==重点==，`x_y` 不动。\n\n第二段。\n"
        _ = try await Self.added(agent, "周会.md", Data(text.replacingOccurrences(of: "\n", with: "\r\n").utf8))
        let item = try #require(try await Self.items(agent).first)
        #expect(item.file?.name == "周会.md" && item.file?.summary == "今天定了三件事：先做目录，再看 模板 和 重点，x_y 不动。")
        #expect(item.summary == nil)
        #expect(LocalSummary.firstParagraph(String(repeating: "长", count: 200)) == String(repeating: "长", count: 120) + "…")
        #expect(LocalSummary.firstParagraph("# 只有标题\n\n- 和清单") == nil)
    }

    @Test("切段：PDF 的段记着第几页；MD 里内嵌的大段图片编码不进搜索和切段") func passages() {
        let pdf = LocalFileRecord(source: "file", id: "a", file: "书.pdf", bytes: 1,
                                  reading: LocalFileReading(sections: [.init(page: 1, text: "第一页的话在这里"), .init(page: 2, text: "第二页的话在这里")], pages: 2))
        let pages = LocalContents.render(pdf, saved: .now, timeZone: .gmt).passages
        #expect(pages.filter { $0.page != nil }.map(\.page) == [1, 2])
        let image = "data:image/png;base64," + String(repeating: "QUJD", count: 500)
        let md = LocalFileRecord(source: "file", id: "b", file: "图.md", bytes: 1,
                                 reading: LocalFileReading(sections: [.init(text: "开头一句话\n\n![x](\(image))\n\n结尾一句话")]))
        let contents = LocalContents.render(md, saved: .now, timeZone: .gmt)
        #expect(!contents.search.contains("QUJD") && contents.search.contains("开头一句话") && contents.search.contains("结尾一句话"))
        #expect(!contents.passages.contains { $0.text.contains("QUJD") })
        #expect(contents.text.contains(image), "内容.md 照原样，不动原文")
    }
}
