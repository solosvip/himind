import Foundation
import Testing
@testable import Agent

// 正文转 Markdown 不能慢在现编正则上（待定第 196 张）：正则字面量每执行一次就重新编一遍，原来对每个元素、每一行都跑，
// 586 条评论的网页点开一次要转两遍、每遍 2 秒。改成先看一眼有没有可能匹配上；这里守两头：该认的还认得出，长页不再按元素数现编。
@Suite struct HTMLToMarkdownShortcutTests {
    private func convert(_ body: String) throws -> (text: String, images: [String]) {
        var images: [String] = []
        let result = try HTMLToMarkdown.convert(#"<div xmlns="http://www.w3.org/1999/xhtml">"# + body + "</div>") { url in
            images.append(url)
            return "图片/\(images.count).webp"
        }
        return (result.lines.joined(separator: "\n"), images)
    }

    @Test("样式里写的加粗还认得：bold、bolder、600～900；别的字重、别的样式不加粗")
    func boldByStyle() throws {
        let result = try convert("""
            <p><span style="font-weight: bold">甲</span>，<span style="font-weight:700">乙</span>，<span style="color: red; font-weight : bolder">丙</span>，\
            <span style="font-weight: 400">丁</span>，<span style="color: red">戊</span></p>
            """)
        #expect(result.text == "**甲**，**乙**，**丙**，丁，戊")
    }

    @Test("行首像编号、标题、列表的照样转义；数字打头但不是编号的不动")
    func lineStarts() throws {
        let result = try convert("<p>1. 一</p><p>12) 二</p><p>１. 全角</p><p># 三</p><p>- 四</p><p>2026 年</p><p>3.14 左右</p><p>第 1. 句</p>")
        #expect(result.text == "1\\. 一\n\n12\\) 二\n\n１\\. 全角\n\n\\# 三\n\n\\- 四\n\n2026 年\n\n3.14 左右\n\n第 1. 句")
    }

    @Test("样式里的背景图还认得：带双引号、单引号、不带引号，大写的 URL 也认；rgb() 这类不算图")
    func styleImages() throws {
        let result = try convert("""
            <section style="background-image: url(&quot;https://a.example/1.png&quot;)"></section>\
            <section style="background: URL('https://a.example/2.png')"></section>\
            <section style="background: url( https://a.example/3.png )"></section>\
            <section style="color: rgb(1, 2, 3)">字</section>
            """)
        #expect(result.images == ["https://a.example/1.png", "https://a.example/2.png", "https://a.example/3.png"])
        #expect(result.text.hasSuffix("字"))
    }

    @Test("转一页很长的正文，花的处理器时间比「每两个元素现编一次正则」还少")
    func longPageDoesNotCompilePerElement() throws {
        // 现编一次正则要多久：在同一个线程里现量，机器忙时两个数一起变大，不会误报
        let tries = 200
        var hits = 0
        let one = Self.processor {
            for _ in 0..<tries where "".firstMatch(of: /font-weight\s*:\s*(bold|bolder|[6-9]00)/) != nil { hits += 1 }
        } / Double(tries)
        let elements = 4000
        let body = String(repeating: "<div><span>字</span></div>", count: elements / 2)
        var lines = 0
        let spent = try Self.processor { lines = try convert(body).text.count }
        #expect(hits == 0 && lines > 0)
        // 现在的正则库要是记住了编好的，上面量出来会很小：给个下限
        let limit = max(one * Double(elements) / 2, 0.3)
        #expect(spent < limit, "转 \(elements) 个元素用了 \(spent) 秒，上限 \(limit) 秒（现编一次正则 \(one) 秒）")
    }

    /// 这段活在当前线程上用的处理器时间（秒）
    private static func processor(_ work: () throws -> Void) rethrows -> Double {
        let start = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
        try work()
        return Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - start) / 1e9
    }
}
