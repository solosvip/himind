import Foundation
import Testing
@testable import Agent

// 把 Chrome 的整页打包拆成 原版.html 加一个文件夹（网页这条线第 03 张，docs/adr/0019）。
// 防：样式接不上，整页变成光秃秃的字；脚本、表单、外部的框混进来；himind 自己的小圆钮留在网页里；框越撑越高；还没滚到的图、字体没去补。
@Suite struct PagePackTests {
    typealias Part = FakeMHTML.Part
    static let screen = PageStyle.Screen(width: 1440, height: 900)

    private func pack(_ html: String, _ more: [Part] = []) throws -> PagePack {
        try PagePack(FakeMHTML.pack([Part("text/html", FakeWeb.url, html)] + more), screen: Self.screen)
    }

    private func sheet(_ css: String, shows: @escaping ([ClosedRange<UInt32>]) -> Bool = { _ in true }) -> String {
        PageStyle(screen: Self.screen, swap: { address, use in use == .font ? "字体(\(address))" : "换(\(address))" }, shows: shows).sheet(css)
    }

    @Test("样式、图换成本机那一份，名字照内容起；链接写全，本页的锚点留着；存的那一刻的屏幕高记在 <html> 上")
    func swaps() throws {
        let page = try pack("""
            <!DOCTYPE html><html lang="zh"><head><meta charset="utf-8"><title>编的</title><base href="/deep/">\
            <link rel="stylesheet" type="text/css" href="cid:css-1@mhtml.blink"><link rel="preload" href="/x.js"></head>\
            <body><img src="https://img.example.com/a.png" srcset="https://img.example.com/a.png 1x" loading="lazy">\
            <a href="more" target="_blank">更多</a><a href="\(FakeWeb.url)#why">为什么</a><a href="javascript:alert(1)">坏的</a></body></html>
            """, [Part("text/css", "", id: "css-1@mhtml.blink", "body{background:url(\"https://img.example.com/a.png\")}"),
                  Part("image/png", "https://img.example.com/a.png", FakeMHTML.pixel)])
        let picture = try #require(page.files.first { $0.value == FakeMHTML.pixel }?.key)
        let css = try #require(page.files.first { $0.key.hasSuffix(".css") })
        #expect(page.files.count == 2 && page.files.keys.allSatisfy(PagePack.isName), "\(page.files.keys)")
        #expect(String(decoding: css.value, as: UTF8.self).contains(picture), "样式里的图和样式在同一个文件夹里，直接写名字")
        #expect(page.html.contains("<link rel=\"stylesheet\" href=\"原版/\(css.key)\"") && page.html.contains("<img src=\"原版/\(picture)\""), "\(page.html)")
        #expect(page.html.contains("href=\"https://blog.example.com/deep/more\"") && page.html.contains("href=\"#why\""), "\(page.html)")
        #expect(page.html.contains("<html \(PagePack.mark)=\"900\" lang=\"zh\">") && page.location == FakeWeb.url)
        #expect(!["srcset", "loading", "target=", "javascript:", "preload", "<base"].contains { page.html.contains($0) }, "\(page.html)")
        #expect(page.missing.isEmpty)
    }

    @Test("脚本、事件、表单提交、自动刷新、外部的框、himind 自己的小圆钮都不留；规定写在最前面，一个程序都不许跑")
    func cleans() throws {
        let page = try pack("""
            <html><head><meta http-equiv="refresh" content="0;url=https://evil.example.com"><script>alert(1)</script></head>\
            <body onload="alert(2)"><p onclick="alert(3)">正文</p><noscript><img src="https://t.example.com/x"></noscript>\
            <form action="https://evil.example.com/post"><input formaction="https://evil.example.com"></form>\
            <iframe src="https://ads.example.com/"></iframe><object data="x.swf"><p>里面的</p></object><video src="https://v.example.com/a.mp4" autoplay></video>\
            <himind-dot><template shadowmode="open"><button>himind 的</button></template></himind-dot>\
            <svg><script>alert(4)</script><path d="M0 0"/></svg></body></html>
            """)
        #expect(!["alert", "refresh", "evil.example", "t.example", "ads.example", "v.example", "himind 的", "himind-dot", "里面的", "autoplay"]
            .contains { page.html.contains($0) }, "\(page.html)")
        #expect(page.html.contains("<p>正文</p>") && page.html.contains("<path d=\"M0 0\""))
        let policy = try #require(page.html.range(of: "Content-Security-Policy")), body = try #require(page.html.range(of: "<body"))
        #expect(policy.lowerBound < body.lowerBound && PagePack.policy.hasPrefix("default-src 'none'") && !PagePack.policy.contains("script-src"))
    }

    @Test("隔开的一层换成浏览器认的写法；页内的框里的网页也拆出来，它自己的图也接上")
    func nested() throws {
        let page = try pack("""
            <html><head></head><body><x-card><template shadowmode="open"><b>隔开的</b></template></x-card><template><i>模板里的</i></template>\
            <iframe src="cid:frame-1@mhtml.blink"></iframe></body></html>
            """, [Part("text/html", "https://inner.example.com/", id: "frame-1@mhtml.blink", "<html><head></head><body><img src=\"/b.png\">框里的</body></html>"),
                  Part("image/png", "https://inner.example.com/b.png", FakeMHTML.pixel)])
        #expect(page.html.contains("shadowrootmode=\"open\"") && page.html.contains("隔开的") && !page.html.contains("模板里的"))
        let inner = try #require(page.files.first { $0.key.hasSuffix(".html") })
        let text = String(decoding: inner.value, as: UTF8.self)
        #expect(page.html.contains("<iframe src=\"原版/\(inner.key)\"") && text.contains("框里的") && text.contains("Content-Security-Policy"))
        #expect(text.contains(".png\"") && !text.contains("原版/") && !text.contains(PagePack.mark), "框里的网页和图在同一个文件夹里：\(text)")
    }

    @Test("还没滚到的图认真地址、列进要补的；重复的只补一回；太多的不补")
    func missingPictures() throws {
        let page = try pack("""
            <html><head></head><body><img src="data:image/gif;base64,R0lGODlhAQAB" data-src="https://img.example.com/late.jpeg">\
            <img src="https://img.example.com/late.jpeg"><img src="https://img.example.com/noext?id=3"></body></html>
            """)
        #expect(page.missing.map(\.url) == ["https://img.example.com/late.jpeg", "https://img.example.com/noext?id=3"])
        #expect(page.missing.map(\.kind) == [.picture, .picture] && page.missing.map(\.name).allSatisfy(PagePack.isName))
        #expect(page.html.components(separatedBy: page.missing[0].name).count == 3, "两处都写着补下来以后的名字")
        let many = try pack("<html><body>" + (0..<500).map { "<img src=\"https://img.example.com/\($0).png\">" }.joined() + "</body></html>")
        #expect(many.missing.count == PagePack.mostPictures)
    }

    @Test("样式表开头写编码的那一句整个去掉，连分号（防：留下一个分号，后面第一条规则作废，GitHub 的颜色全没了）")
    func charset() {
        #expect(sheet("@charset \"utf-8\";[data-mode=\"light\"]{--bg:#fff}") == "[data-mode=\"light\"]{--bg:#fff}")
        #expect(sheet("@import url(\"a.css\") screen;b{c:d}").hasPrefix("@import url(\"换(a.css)\") screen;"))
    }

    @Test("跟屏幕高度走的尺寸照存的那一刻定死；选择器里写着 100vh 的类名不动；问屏幕多高的照那一刻答")
    func heights() {
        #expect(sheet(".h-\\[100vh\\]{height:100vh;min-height:calc(50dvh - 10px)}") == ".h-\\[100vh\\]{height:900px;min-height:calc(450px - 10px)}")
        #expect(sheet("a{width:50vw}") == "a{width:50vw}", "宽跟着框走是对的，不动")
        let short = sheet("@media (max-height: 600px){a{b:c}}"), tall = sheet("@media (min-height: 600px){a{b:c}}")
        #expect(!short.contains("max-height") && !tall.contains("min-height") && short != tall, "\(short) / \(tall)")
    }

    @Test("字体只留一种格式去补，这一页用不到的那些字的不要；样式里没显示出来的图不补")
    func fonts() throws {
        let face = "@font-face{font-family:A;src:url(a.woff) format(\"woff\"),url(a.woff2) format(\"woff2\");unicode-range:U+4E00-9FFF}"
        #expect(sheet(face).contains("字体(a.woff2)") && !sheet(face).contains("a.woff)"))
        #expect(!sheet(face, shows: { _ in false }).contains("字体("))
        let css = "@font-face{font-family:A;src:url(/f/a.woff2)}b{background:url(/hidden.png)}"
        let page = try pack("<html><head><link rel=\"stylesheet\" href=\"https://blog.example.com/s.css\"></head><body>字</body></html>",
                            [Part("text/css", "https://blog.example.com/s.css", css)])
        #expect(page.missing.map(\.url) == ["https://blog.example.com/f/a.woff2"] && page.missing.first?.kind == .font, "\(page.missing)")
    }

    @Test("老网站的 GBK 照它自己说的编码读，写出来都是 UTF-8")
    func oldEncoding() throws {
        let gbk = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)))
        let html = try #require("<html><head><meta charset=\"gb2312\"></head><body>老网站的字</body></html>".data(using: gbk))
        let page = try PagePack(FakeMHTML.pack([Part("text/html", FakeWeb.url, html)]), screen: Self.screen)
        #expect(page.html.contains("老网站的字") && page.html.contains("<meta charset=\"utf-8\">") && !page.html.contains("gb2312"))
    }

    @Test("不是整页打包的说读不懂；名字只认自己起的那种；没写后缀的矢量图照内容认")
    func names() {
        #expect(throws: MHTML.Unreadable.self) { try PagePack(Data("<html></html>".utf8), screen: Self.screen) }
        #expect(PagePack.isName("0123456789abcdef.css") && PagePack.isName("0123456789abcdef.img"))
        for bad in ["../0123456789abcdef.css", "0123456789abcdef.exe", "0123456789ABCDEF.css", ".待补.json", "0123456789abcdef", ""] {
            #expect(!PagePack.isName(bad), "\(bad)")
        }
        #expect(PagePack.type("0123456789abcdef.img", Data("<?xml?><svg/>".utf8)) == "image/svg+xml")
        #expect(PagePack.type("0123456789abcdef.woff2", Data()) == "font/woff2")
    }
}
