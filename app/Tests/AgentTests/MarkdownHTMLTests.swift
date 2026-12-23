import Foundation
import Testing
@testable import Agent

// 「另存为 HTML」把 内容.md 排成网页（MarkdownHTML，媒体下载第 04 张）：内容.md 里会出现的写法各排一遍。
@Suite struct MarkdownHTMLTests {
    @Test("开头的属性单独拿出来（带引号的去掉引号），不排进正文")
    func properties() {
        let document = MarkdownHTML.render("---\n来源: X\n作者: \"小明（@ming）: 说\\\"好\\\"\"\n---\n\n正文")
        #expect(document.properties.map(\.name) == ["来源", "作者"])
        #expect(document.properties.last?.value == "小明（@ming）: 说\"好\"")
        #expect(document.body == "<p>正文</p>\n")
    }

    @Test("段落里的换行照留；标题、分隔线、代码；字里的尖括号转义，不当成网页的标签")
    func blocks() {
        let body = MarkdownHTML.render("第一行\n第二行 <script>\n\n# 长文标题\n## 评论\n---\n```\nlet a = 1 < 2\n```").body
        #expect(body == "<p>第一行<br>\n第二行 &lt;script&gt;</p>\n<h1>长文标题</h1>\n<h2>评论</h2>\n<hr>\n<pre><code>let a = 1 &lt; 2</code></pre>\n")
    }

    @Test("行内：粗体、链接、代码、裸着的网址（句末的标点不算进去）")
    func inline() {
        #expect(MarkdownHTML.inline("**粗** [链接](https://a.com/x) `代码` 看 https://b.com/y。")
            == "<strong>粗</strong> <a href=\"https://a.com/x\">链接</a> <code>代码</code> 看 <a href=\"https://b.com/y\">https://b.com/y</a>。")
    }

    @Test("链接只放网页地址、邮件和导出文件夹里的相对路径：javascript: 这类只留字（防：打开导出的网页一点就跑一段代码）")
    func unsafeLinks() {
        #expect(MarkdownHTML.inline("[点我](javascript:void0) [也点](JavaScript:x) [数据](data:text/html,x)") == "点我 也点 数据")
        #expect(MarkdownHTML.inline("[信](mailto:a@b.com) [图](图片/a:b.webp) [段](#下面)")
            == "<a href=\"mailto:a@b.com\">信</a> <a href=\"图片/a:b.webp\">图</a> <a href=\"#下面\">段</a>")
    }

    @Test("图片单独一块；视频封面紧跟着视频的并成一个带封面、能放的视频；动图自己循环放")
    func media() {
        let body = MarkdownHTML.render("![](图片/1.webp)\n![视频封面](图片/2.webp)\n![视频](视频/3.mp4)\n![动图](图片/4.mp4)").body
        #expect(body == """
        <figure><img src="图片/1.webp" alt="" loading="lazy"></figure>
        <figure><video src="视频/3.mp4" poster="图片/2.webp" controls preload="metadata"></video></figure>
        <figure><video src="图片/4.mp4" autoplay loop muted playsinline></video></figure>

        """)
    }

    @Test("引用能套（引用里的引用）；评论是列表，回复缩进在下面，一项里能有字、图、引用")
    func nested() {
        let quote = MarkdownHTML.render("> 引用 甲\n>\n> 甲说的\n> > 引用 乙\n> > 乙说的").body
        #expect(quote == "<blockquote>\n<p>引用 甲</p>\n<p>甲说的</p>\n<blockquote>\n<p>引用 乙<br>\n乙说的</p>\n</blockquote>\n</blockquote>\n")
        let comments = MarkdownHTML.render("- **甲** · 时间\n  评论的字\n  ![](图片/1.webp)\n  - **乙**\n    回复\n- **丙**").body
        #expect(comments == """
        <ul>
        <li><p><strong>甲</strong> · 时间<br>
        评论的字</p>
        <figure><img src="图片/1.webp" alt="" loading="lazy"></figure>
        <ul>
        <li><p><strong>乙</strong><br>
        回复</p>
        </li>
        </ul>
        </li>
        <li><p><strong>丙</strong></p>
        </li>
        </ul>

        """)
        #expect(MarkdownHTML.render("1. 一\n2. 二").body == "<ol>\n<li><p>一</p>\n</li>\n<li><p>二</p>\n</li>\n</ol>\n")
    }

    // 公众号的 内容.md 照标准 Markdown 写（HTMLToMarkdown，docs/adr/0011），下面几样 X 的用不到（公众号这条线第 13 张）

    @Test("反斜杠转义照字排出来：正文里的 #、1.、-、>、~、*、_、[ ] 不露出反斜杠，也不当成记号（防：导出页里满是 \\#、1\\.、3\\~5）")
    func escapes() {
        #expect(MarkdownHTML.inline("3\\~5 元 a\\_b \\*星\\* \\[方\\] \\` \\\\ \\<b\\> 不是\\字")
            == "3~5 元 a_b *星* [方] ` \\ &lt;b&gt; 不是\\字")
        #expect(MarkdownHTML.render("\\# 不是标题\n\n1\\. 不是列表\n\n\\- 不是列表\n\n\\> 不是引用").body
            == "<p># 不是标题</p>\n<p>1. 不是列表</p>\n<p>- 不是列表</p>\n<p>&gt; 不是引用</p>\n")
    }

    @Test("斜体、删除线（套在加粗里也认）；单个的星号、波浪号照字留着")
    func emphasis() {
        #expect(MarkdownHTML.inline("*斜体* 和 ~~删掉~~ 和 **粗*里斜*粗**")
            == "<em>斜体</em> 和 <del>删掉</del> 和 <strong>粗<em>里斜</em>粗</strong>")
        #expect(MarkdownHTML.inline("2 * 3 = 6，约 ~5 个") == "2 * 3 = 6，约 ~5 个")
        // 加粗、斜体互相套（转换写出来的样子）；记号里面的转义不算收尾
        #expect(MarkdownHTML.inline("***粗斜*** *斜**粗**斜* **粗*斜*** *斜**粗***")
            == "<strong><em>粗斜</em></strong> <em>斜<strong>粗</strong>斜</em> <strong>粗<em>斜</em></strong> <em>斜<strong>粗</strong></em>")
        #expect(MarkdownHTML.inline("**a\\*** ~~b\\~~~") == "<strong>a*</strong> <del>b~</del>")
    }

    @Test("带链接的图：单独一行的排成一块、点了去链接；夹在字里的也认（防：导出页里露出「[」和「](链接)」）")
    func linkedImages() {
        #expect(MarkdownHTML.render("[![](图片/1.webp)](https://example.com/a)").body
            == "<figure><a href=\"https://example.com/a\"><img src=\"图片/1.webp\" alt=\"\" loading=\"lazy\"></a></figure>\n")
        #expect(MarkdownHTML.inline("看[![图](图片/2.webp)](https://e.com/b)这张")
            == "看<a href=\"https://e.com/b\"><img src=\"图片/2.webp\" alt=\"图\" loading=\"lazy\"></a>这张")
    }

    @Test("表格（GFM）：第一行是表头、第二行是分隔；格子里能有加粗、转义的竖线；分隔那一行写了对齐也认")
    func tables() {
        let body = MarkdownHTML.render("| 名称 | 价格 |\n| --- | :---: |\n| 苹果 | 3\\~5 元 |\n| 竖\\|线 | **贵** |\n\n表格下面一段").body
        #expect(body == """
        <table>
        <thead>
        <tr><th>名称</th><th>价格</th></tr>
        </thead>
        <tbody>
        <tr><td>苹果</td><td>3~5 元</td></tr>
        <tr><td>竖|线</td><td><strong>贵</strong></td></tr>
        </tbody>
        </table>
        <p>表格下面一段</p>

        """)
        #expect(MarkdownHTML.render("| 只是 | 一行字").body == "<p>| 只是 | 一行字</p>\n")
    }
}
