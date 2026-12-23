import Foundation
import Shared
import Testing
@testable import Agent

// 公众号文章「另存为 HTML」（公众号这条线第 13 张）：插件交来的正文先转成 内容.md（HTMLToMarkdown），导出时再排成网页（MarkdownHTML）。
// 拿一篇用到转换会写的各种记号的假文章走一遍：存进来、导出，看导出页。
// 防：导出页里露出反斜杠（\#、1\.、3\~5）、*斜体*、~~删除线~~、表格的竖线，带链接的图点不开，开头没有公众号和署名。
@Suite struct ExportWechatTests {
    typealias W = FakeWechat

    /// 转换会写出转义、斜体、删除线、表格、带链接的图的一段正文
    static let body = """
        <p>价格 3~5 元，<em>斜体</em>，<del>删掉的</del>，# 不在开头，a_b 和 *星号*</p>\
        <p><strong><em>粗斜</em></strong>，<em>斜<strong>粗</strong>斜</em>，<strong>粗<em>斜</em></strong></p>\
        <p># 像标题</p><p>1. 像列表</p><p>- 像列表</p><p>&gt; 像引用</p>\
        <table><tr><th>名称</th><th>价格</th></tr><tr><td>苹果</td><td>3~5 元</td></tr>\
        <tr><td>竖|线</td><td><strong>贵</strong></td></tr></table>\
        <p><a href="https://example.com/a"><img src="https://mmbiz.qpic.cn/fake/body-2.jpg"/></a></p>
        """

    @Test("导出页：开头写公众号和署名；正文里不露出 Markdown 记号，斜体、删除线、表格、带链接的图都排出来")
    func exportsClean() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", W.collect(raw: W.article(page: W.page(body: Self.body))))
        await agent.downloaded()
        let row = try #require(try agent.rows("SELECT id, folder FROM items").first)
        let out = TestTemp.root.appending(path: "himind-export-test-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: out) }

        _ = try await agent.agent.exporter.start(ExportAPI.Request(ids: [try #require(row[0].integer)], format: .html, folder: out.path))
        await agent.agent.exporter.idle()
        let name = URL(filePath: try #require(row[1].text)).lastPathComponent
        let page = try String(contentsOf: out.appending(path: name).appending(path: "\(name).html"), encoding: .utf8)
        let article = try #require(page.range(of: "<article>").map { String(page[$0.lowerBound...]) })

        #expect(page.contains("<p class=\"who\">虚构公众号 · 张三</p>"))
        #expect(page.contains(">在 公众号 上看原文</a>"))
        #expect(article.contains("<em>斜体</em>") && article.contains("<del>删掉的</del>"))
        #expect(article.contains("<tr><th>名称</th><th>价格</th></tr>") && article.contains("<tr><td>竖|线</td><td><strong>贵</strong></td></tr>"))
        #expect(article.contains("<figure><a href=\"https://example.com/a\"><img src="))
        // 去掉标签剩下的字：转换写的转义都还原了，没有记号
        let text = article.replacing(/<[^>]*>/, with: "")
        #expect(text.contains("价格 3~5 元，斜体，删掉的，# 不在开头，a_b 和 *星号*"))
        #expect(article.contains("<strong><em>粗斜</em></strong>，<em>斜<strong>粗</strong>斜</em>，<strong>粗<em>斜</em></strong>"))
        #expect(text.contains("# 像标题") && text.contains("1. 像列表") && text.contains("- 像列表") && text.contains("&gt; 像引用"))
        for mark in ["\\", "~~", "**", "| ---", "](", "!["] {
            #expect(!text.contains(mark), "导出页的正文里露出了 \(mark)")
        }
    }
}
