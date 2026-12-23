import Foundation
import Testing
@testable import Agent

// 插件交来的文章正文（浏览器序列化出来的 XHTML）转成标准 Markdown（公众号这条线第 02 张，docs/adr/0011）：
// 公众号编辑器写出来的各种结构各转一遍。防：内容.md 丢段、丢图（懒加载、背景图、SVG 里的图）、排版符号把正文变成标题或列表，
// 给 AI 读的字和原文对不上。
@Suite struct HTMLToMarkdownTests {
    /// 按出现顺序给图编号，同一张图只编一个号
    final class Numbering {
        var urls: [String] = []
        func path(_ url: String) -> String {
            if let index = urls.firstIndex(of: url) { return "图片/\(index + 1).webp" }
            urls.append(url)
            return "图片/\(urls.count).webp"
        }
    }

    func convert(_ body: String) throws -> (text: String, plain: String, images: [String]) {
        let numbering = Numbering()
        let result = try HTMLToMarkdown.convert(#"<div xmlns="http://www.w3.org/1999/xhtml" id="js_content">"# + body + "</div>", image: numbering.path)
        return (result.lines.joined(separator: "\n"), result.plain, numbering.urls)
    }

    @Test("段落、小标题：一段一段空一行；编辑器套的层层 section、span 不留痕迹；连着的空白并成一个")
    func paragraphs() throws {
        let result = try convert("""
            <section style="font-size: 15px;"><p style="text-align: center;"><span style="color: red;">第一段</span>，接着
              写。</p>
            <h1>大标题</h1><h3>小标题</h3><section><span>没有 p 的一段</span></section><p>  </p><p>最后&nbsp;一段</p></section>
            """)
        #expect(result.text == "第一段，接着 写。\n\n## 大标题\n\n#### 小标题\n\n没有 p 的一段\n\n最后 一段")
        #expect(result.plain == "第一段，接着 写。\n大标题\n小标题\n没有 p 的一段\n最后 一段")
    }

    @Test("标签之间单独的空格留着：两个英文词分在两段字里不粘在一起（系统的 XML 工具会吞掉这种空格）")
    func spacesBetweenTags() throws {
        let result = try convert("<p><b>Hello</b> <i>world</i> <span>again</span>\n<span>和中文</span></p>")
        #expect(result.text == "**Hello** *world* again 和中文")
        #expect(result.plain == "Hello world again 和中文")
    }

    @Test("换行留在同一段里；加粗（标签的、样式写的）、斜体、删除线、行内代码、链接照 Markdown 写")
    func inline() throws {
        let result = try convert("""
            <p>第一行<br/>第二行</p>\
            <p>有<strong>加粗</strong>、<span style="font-weight: bold;">样式加粗</span>、<em>斜体</em>、<del>删掉</del>、<code>a*b</code>和\
            <a href="https://example.com/a?b=1&amp;c=(2)">一个 <b>链接</b></a>。</p>\
            <p><strong><span style="font-weight:700">套了两层</span></strong><a href="javascript:void(0)">不是链接</a></p>
            """)
        #expect(result.text == """
            第一行
            第二行

            有**加粗**、**样式加粗**、*斜体*、~~删掉~~、`a*b`和[一个 **链接**](https://example.com/a?b=1&c=%282%29)。

            **套了两层**不是链接
            """)
    }

    @Test("加粗挨着中文标点时把标点挪到外面（不然 Markdown 不认）；编辑器拆开的两段挨着的加粗并成一段；斜体、删除线一样")
    func emphasisEdges() throws {
        let result = try convert("""
            <p><strong>重点：</strong>正文，<strong>“引号里的”</strong>文字。</p>            <p><strong>前半</strong><strong>后半</strong>，<span style="font-weight: bold;">样式</span><strong>标签</strong>。</p>            <p><em>斜一</em><em>斜二</em>和<del>删一</del><del>删二</del>。<strong>！</strong></p>            <p><strong><a href="https://example.com/x">加粗的链接</a></strong>后面。</p>
            """)
        #expect(result.text == """
            **重点**：正文，“**引号里的**”文字。

            **前半后半**，**样式标签**。

            *斜一斜二*和~~删一删二~~。！

            **[加粗的链接](https://example.com/x)**后面。
            """)
    }

    @Test("包在链接里的图写成带链接的图；懒加载的图 src 还是占位图时用 data-src；有序列表照 start 起编号；「3~5」不会变成删除线")
    func details() throws {
        let result = try convert("""
            <p><a href="https://mp.weixin.qq.com/s/older"><img src="https://mmbiz.qpic.cn/linked.jpg"/></a></p>            <p><img src="data:image/svg+xml,placeholder" data-src="https://mmbiz.qpic.cn/lazy.jpg"/></p>            <ol start="3"><li>第三</li><li>第四</li></ol><p>3~5 元，7~10 天</p>
            """)
        #expect(result.text == """
            [![](图片/1.webp)](https://mp.weixin.qq.com/s/older)

            ![](图片/2.webp)

            3. 第三
            4. 第四

            3\\~5 元，7\\~10 天
            """)
        #expect(result.images == ["https://mmbiz.qpic.cn/linked.jpg", "https://mmbiz.qpic.cn/lazy.jpg"])
    }

    @Test("图片：懒加载换好的、当背景的、SVG 里的都按出现顺序写成一行图；同一张图写两次只编一个号；不是网址的不要")
    func images() throws {
        let result = try convert("""
            <p>图前<img src="https://mmbiz.qpic.cn/a.jpg" data-ratio="0.5"/>图后</p>\
            <section style="background-image: url(&quot;https://mmbiz.qpic.cn/bg.png&quot;); background-size: cover;"><p>压在背景上的字</p></section>\
            <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 10"><g><image xmlns:xlink="http://www.w3.org/1999/xlink" xlink:href="https://mmbiz.qpic.cn/svg.png"/></g>\
            <foreignObject><section><p>SVG 里的字</p></section></foreignObject></svg>\
            <p><img src="https://mmbiz.qpic.cn/a.jpg"/><img src="data:image/png;base64,AAAA"/></p>
            """)
        #expect(result.images == ["https://mmbiz.qpic.cn/a.jpg", "https://mmbiz.qpic.cn/bg.png", "https://mmbiz.qpic.cn/svg.png"])
        #expect(result.text == """
            图前

            ![](图片/1.webp)

            图后

            ![](图片/2.webp)

            压在背景上的字

            ![](图片/3.webp)

            SVG 里的字

            ![](图片/1.webp)
            """)
        #expect(result.plain == "图前\n图后\n压在背景上的字\nSVG 里的字")
    }

    @Test("列表（套着的也是）、引用、分隔线、代码块")
    func blocks() throws {
        let result = try convert("""
            <ul><li>甲</li><li>乙<ol><li>乙一</li><li>乙二</li></ol></li></ul>\
            <blockquote><p>引用第一段</p><p>引用第二段</p></blockquote><hr/>\
            <pre><code>let a = 1</code><code>  let b = 2</code></pre><p>后面</p>
            """)
        #expect(result.text == """
            - 甲
            - 乙
              1. 乙一
              2. 乙二

            > 引用第一段
            >
            > 引用第二段

            ---

            ```
            let a = 1
              let b = 2
            ```

            后面
            """)
    }

    @Test("表格：两列以上照 GFM 写，格子里的竖线转义；只有一列的是拿表格排版，照段落写")
    func tables() throws {
        let result = try convert("""
            <table><tbody><tr><th>名字</th><th>说明</th></tr><tr><td>甲</td><td>a|b<br/>换行</td></tr><tr><td>乙</td></tr></tbody></table>\
            <table><tr><td><p>一列的第一段</p></td></tr><tr><td>一列的第二段</td></tr></table>
            """)
        #expect(result.text == """
            | 名字 | 说明 |
            | --- | --- |
            | 甲 | a\\|b 换行 |
            | 乙 |  |

            一列的第一段

            一列的第二段
            """)
    }

    @Test("正文里像 Markdown 记号的字转义，不会变成标题、列表、加粗")
    func escapes() throws {
        let result = try convert("<p># 不是标题</p><p>1. 不是列表</p><p>- 也不是</p><p>> 不是引用</p><p>2*3*4 和 [方括号] 和 a_b 和 _斜_</p>")
        #expect(result.text == "\\# 不是标题\n\n1\\. 不是列表\n\n\\- 也不是\n\n\\> 不是引用\n\n2\\*3\\*4 和 \\[方括号\\] 和 a_b 和 \\_斜\\_")
        #expect(result.plain == "# 不是标题\n1. 不是列表\n- 也不是\n> 不是引用\n2*3*4 和 [方括号] 和 a_b 和 _斜_")
    }

    @Test("脚本、样式、视频框这些不进 Markdown")
    func skipped() throws {
        let result = try convert("<p>留着</p><script>alert(1)</script><style>p{}</style><iframe src=\"https://v.qq.com/x\"></iframe><mp-common-profile data-id=\"1\"></mp-common-profile>")
        #expect(result.text == "留着")
    }

    @Test("微信自己的小部件整块不进来：视频播放器里藏着的按钮字（已关注、重播、分享、赞）、封面不写进 内容.md，也不进搜索的字（公众号这条线第 14 张）")
    func widgets() throws {
        let result = try convert("""
            <p>前面</p><span class="video_iframe rich_pages" data-himind-width="677"><div class="js_mpvedio"><span>已关注</span>\
            <div class="mid_opr"><span>重播</span><span>分享</span><span>赞</span></div><img src="https://mmbiz.qpic.cn/poster.jpg"/></div></span>\
            <p>中间<mp-common-videosnap data-himind-width="320"><span>视频号</span></mp-common-videosnap>接着写</p><p>后面</p>
            """)
        #expect(result.text == "前面\n\n中间接着写\n\n后面")
        #expect(result.plain == "前面\n中间接着写\n后面")
        #expect(result.images.isEmpty, "防：播放器的封面编进 内容.md 的图，重新排版照它核对时多出一张原文正文里没有的图")
    }

    @Test("读不懂的、带文档类型声明的拒收") func unreadable() {
        #expect(throws: XHTML.Unreadable.self) { try convert("<p>没关上") }
        #expect(throws: XHTML.Unreadable.self) {
            _ = try HTMLToMarkdown.convert(#"<!DOCTYPE x [<!ENTITY a "b">]><div>&a;</div>"#, image: { $0 })
        }
    }
}
