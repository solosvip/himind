import Foundation
import Shared
import Testing
@testable import Agent

// Word、纯文本拖进来进「文件」（电脑上的文件第 04 张）：登记上了、内容.md 和详情照读出来的正文排、列表带后缀和正文第一句、里面的字搜得到。
// 怎么读 docx 和 txt 在 LocalWordReaderTests、LocalTextReaderTests；这里守接进收件那一路。拖、查的几样用 LocalDocumentTests 的
@Suite(.serialized) struct LocalWordImportTests {
    private typealias Files = LocalDocumentTests

    @Test("Word：进「收藏/文件/」，内容.md 和详情带着标题、列表，列表写 DOCX 和正文第一句，里面的字搜得到，原文件一字不动")
    func wordDocument() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        typealias D = TestDocx
        let body = D.p("周会纪要", style: "Heading1") + D.p("今天定了三件事。") + D.p("先做目录", num: 1)
        let styles = D.style("Heading1", "heading 1")
        let numbering = D.numbering([D.level(0, "bullet", "•")], [(1, 0, "")])
        let data = TestZip.make(D.items(body: body, styles: styles, numbering: numbering))
        let added = try await Files.added(agent, "纪要.docx", data)
        #expect(added.source == "file")
        let (folder, text) = try await Files.content(agent, added.id)
        #expect(folder.hasSuffix("收藏/文件/2026-11-10 纪要"))
        #expect(text.contains("## 周会纪要\n\n今天定了三件事。\n\n- 先做目录"))
        let item = try #require(try await Files.items(agent).first)
        #expect(item.lead == "纪要" && item.file?.ext == "DOCX" && item.file?.summary == "今天定了三件事。")
        let detail = try await Files.detail(agent, added.id)
        #expect(detail.kind == "md" && detail.text?.hasPrefix("## 周会纪要") == true && detail.view == nil && detail.trouble == nil)
        let file = try await agent.get("/v1/files/local/\(added.id)/original")
        #expect(file.status == 200 && file.data == data)
        #expect(try await Files.items(agent, "&q=%E5%85%88%E5%81%9A%E7%9B%AE%E5%BD%95").map(\.id) == [added.id])
    }

    @Test("GBK 的纯文本：收进来不乱码、搜得到；坏了的 Word 照收，详情写明读不了")
    func textAndBroken() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let gbk = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)))
        let data = try #require("# 不是标题\r\n读书笔记第二行".data(using: gbk))
        let added = try await Files.added(agent, "笔记.txt", data)
        let detail = try await Files.detail(agent, added.id)
        #expect(detail.text == "\\# 不是标题\n读书笔记第二行" && detail.trouble == nil)
        #expect(try await Files.items(agent).first?.file?.ext == "TXT")
        #expect(try await Files.items(agent, "&q=%E8%AF%BB%E4%B9%A6%E7%AC%94%E8%AE%B0").map(\.id) == [added.id])
        let broken = try await Files.added(agent, "坏的.docx", Data("这不是压缩包".utf8))
        #expect(try await Files.detail(agent, broken.id).trouble == "文件已损坏，其内容无法读取。")
    }
}
