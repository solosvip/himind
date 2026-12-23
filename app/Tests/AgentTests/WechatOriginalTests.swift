import Foundation
import Shared
import Testing
@testable import Agent

// 公众号文章的原版（公众号这条线第 03 张）：存的时候另写一份 原版.html。2026-12-03 和用户定：整页留下、只剥外层——插件交来剥掉外层的整页，
// 后台照它写，只清掉能动的东西：不留脚本和事件、外部框、表单；样式表只认微信放样式的网站（远程加载），图照下载设置写 图片/ 里的或原地址，和 内容.md 一样。
// 防：原版里夹带的脚本跑起来、引着别人网站的东西；微信的样式、卡片的隐藏层、data-… 被当垃圾清掉，原版走样；
// 原版里的图和下载状态对不上；写出来的网页被浏览器读歪（<br></br> 读成两次换行、<style> 里的 > 写成 &gt; 样式失效）。
@Suite struct WechatOriginalTests {
    typealias W = FakeWechat
    typealias T = FakeTweets
    static let folder = WechatCollectTests.folder
    static let wechat = ["https://res.wx.qq.com"]

    /// 像 内容.md 那样按出现顺序给图编号，同一个地址一个号
    final class Names: @unchecked Sendable {
        var urls: [String] = []
        func name(_ url: String) -> String {
            if let at = urls.firstIndex(of: url) { return "图片/\(at + 1).webp" }
            urls.append(url)
            return "图片/\(urls.count).webp"
        }
    }

    @Test("整页：head 只留微信的样式表和样式（字照原样）；元素、id、class、data-…、按钮、隐藏层都留着；脚本、外部框、表单、音频、事件、危险链接去掉；视频只留封面")
    func cleansPage() throws {
        let input = """
            <html xmlns="http://www.w3.org/1999/xhtml" class="wx"><head><meta charset="utf-8"/><title>页面自己的</title><script>alert(1)</script>\
            <link rel="stylesheet" href="https://res.wx.qq.com/a.css"/><link rel="stylesheet" href="https://evil.example/x.css"/>\
            <link rel="icon" href="https://res.wx.qq.com/i.ico"/><style>#js_content p &gt; span { color: red; } a::after { content: "&amp;"; }</style>\
            <style>p{}&lt;/style&gt;&lt;script&gt;alert(1)&lt;/script&gt;</style></head>\
            <body id="activity-detail" class="zh_CN" data-v-3ade="" onload="x()"><div id="img-content" class="rich_media_wrp">\
            <h1 id="activity-name" class="rich_media_title">标题</h1>\
            <div id="js_content" class="rich_media_content" style="visibility: hidden; font-size: 17px; opacity: 0;" onclick="x()">\
            <p>一<br/>二</p>\
            <img src="https://mmbiz.qpic.cn/a.jpg" data-src="https://mmbiz.qpic.cn/a.jpg" srcset="https://evil.example/x.jpg 2x" onerror="alert(1)" data-ratio="0.5"/>\
            <section style="background-image: url(&quot;https://mmbiz.qpic.cn/bg.png&quot;)">x</section>\
            <a href="https://example.com/more">链接</a> <a href="javascript:void(0)">坏链接</a>\
            <script>alert(1)</script><iframe src="https://v.qq.com/x"></iframe><audio src="https://evil.example/a.mp3"></audio>\
            <form action="https://evil.example/"><input name="a"/></form><template><p>普通模板</p></template>\
            <span class="video_iframe" data-himind-width="677" style="width: 677px !important;">\
            <video src="https://mpvideo.qpic.cn/v.mp4" poster="https://mmbiz.qpic.cn/poster.jpg" style="width: 677px;">\
            <source src="https://evil.example/v.mp4"/></video>\
            <button type="button" class="mid_play_box" formaction="https://evil.example/">播放</button><input type="checkbox" class="aria_hidden_abs"/></span>\
            <mp-common-videosnap data-himind-width="655"><template shadowrootmode="open"><style>.card &gt; span { color: red; }</style>\
            <div class="card" style="width: 655px;"><img src="https://wx.qlogo.cn/head.jpg"/><script>alert(1)</script><span>卡片</span>\
            <mp-inner><template shadowrootmode="closed"><b>套着的</b></template></mp-inner></div></template></mp-common-videosnap>\
            <pre>\n第一行</pre><p>x &lt; y &amp; z&#160;w <!-- 注释 --></p></div></div></body></html>
            """
        let names = Names()
        let html = CleanHTML.document(try XHTML.root(input), styleSites: Self.wechat, image: names.name) { "<!--原版自己的几行-->" }
        #expect(html == """
            <html class="wx"><head><!--原版自己的几行--><link rel="stylesheet" href="https://res.wx.qq.com/a.css">\
            <style>#js_content p > span { color: red; } a::after { content: "&"; }</style></head>\
            <body id="activity-detail" class="zh_CN" data-v-3ade=""><div id="img-content" class="rich_media_wrp">\
            <h1 id="activity-name" class="rich_media_title">标题</h1>\
            <div id="js_content" class="rich_media_content" style="font-size: 17px;">\
            <p>一<br>二</p><img src="图片/1.webp" data-src="https://mmbiz.qpic.cn/a.jpg" data-ratio="0.5">\
            <section style="background-image: url(图片/2.webp)">x</section>\
            <a href="https://example.com/more">链接</a> <a>坏链接</a>\
            <span class="video_iframe" data-himind-width="677" style="width: 677px !important;">\
            <video poster="图片/3.webp" style="width: 677px;"></video>\
            <button type="button" class="mid_play_box">播放</button><input type="checkbox" class="aria_hidden_abs"></span>\
            <mp-common-videosnap data-himind-width="655"><template shadowrootmode="open"><style>.card > span { color: red; }</style>\
            <div class="card" style="width: 655px;"><img src="图片/4.webp"><span>卡片</span>\
            <mp-inner><template shadowrootmode="closed"><b>套着的</b></template></mp-inner></div></template></mp-common-videosnap>\
            <pre>\n\n第一行</pre><p>x &lt; y &amp; z\u{a0}w </p></div></div></body></html>
            """, "\(html)")
        let images = ["https://mmbiz.qpic.cn/a.jpg", "https://mmbiz.qpic.cn/bg.png", "https://mmbiz.qpic.cn/poster.jpg", "https://wx.qlogo.cn/head.jpg"]
        #expect(names.urls == images,
                "防：图的编号和 内容.md 对不上（懒加载的取 data-src、背景图、视频封面、卡片隐藏层里的图都算）")
        #expect(throws: XHTML.Unreadable.self) { try XHTML.root("<!DOCTYPE x><div/>") }
    }

    @Test("清理不分大小写；样式里借引号跳出、指外部的 url 都拦住；页内的渐变、裁切留着；只写了懒加载地址的图也在；来源网址的设置去掉；认不得的隐藏层写法当普通模板去掉")
    func cleansTricks() throws {
        let input = """
            <div xmlns="http://www.w3.org/1999/xhtml"><SCRIPT>alert(1)</SCRIPT><IFRAME srcdoc="x"></IFRAME><TEMPLATE SHADOWROOTMODE="nope"><p>x</p></TEMPLATE>\
            <p STYLE="background: URL(https://evil.example/a.png); color: red" ONCLICK="x()">大写</p>\
            <img data-src="https://mmbiz.qpic.cn/only.jpg" referrerpolicy="unsafe-url"/>\
            <section style="background: url('data:image/png;base64,AA&quot;),url(https://evil.example/b.png),url(&quot;')">引号</section>\
            <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1 1"><defs><linearGradient id="g"/></defs>\
            <rect fill="url(#g)" style="clip-path: url(#c); mask: url(https://evil.example/m.svg#m)" filter="url(https://evil.example/f.svg#f)"/>\
            <SET attributeName="HREF" to="javascript:alert(1)"/></svg></div>
            """
        let names = Names()
        // 样式里写的网上地址一律当这篇文章的图（和 内容.md 一样，背景、遮罩都算），换成 图片/ 里的名字；别的属性里的只留页内的
        #expect(CleanHTML.document(try XHTML.root(input), styleSites: Self.wechat, image: names.name) { "" } == """
            <div><p STYLE="background: url(图片/1.webp); color: red">大写</p><img src="图片/2.webp" data-src="https://mmbiz.qpic.cn/only.jpg">\
            <section style="background: url(&quot;data:image/png;base64,AA%22),url(https://evil.example/b.png),url(%22&quot;)">引号</section>\
            <svg viewBox="0 0 1 1"><defs><linearGradient id="g"/></defs><rect fill="url(#g)" style="clip-path: url(#c); mask: url(图片/3.webp)" filter="none"/></svg></div>
            """, "防：大写的脚本、外部框漏过去；借引号把外部地址从小图里放出来；SVG 的渐变、裁切被当成外部的去掉")
        #expect(names.urls == ["https://evil.example/a.png", "https://mmbiz.qpic.cn/only.jpg", "https://evil.example/m.svg#m"])
    }

    @Test("原版自带的规定：不许跑程序；图只许从本地、这篇文章的图所在的网站和微信放样式的网站拿；样式表、字体只认微信放样式的网站（清理哪里漏了也连不到别处）")
    func policy() {
        #expect(WechatOriginal.policy(images: ["https://mmbiz.qpic.cn", "https://res.wx.qq.com"])
                == "default-src 'none'; img-src 'self' file: data: https://mmbiz.qpic.cn https://res.wx.qq.com; "
                + "style-src 'unsafe-inline' https://res.wx.qq.com; "
                + "font-src data: https://res.wx.qq.com; base-uri 'none'; form-action 'none'")
    }

    @Test("不在本地的图换回原地址：图片、背景图、SVG 里的图都换，地址里的 & 和括号照网页的写法写")
    func links() {
        let page = #"<img src="图片/1.webp"><section style="background-image: url(图片/2.webp)">x</section><image xlink:href="图片/1.webp"/><img src="图片/3.webp">"#
        let linked = CleanHTML.linking(page, remote: ["1.webp": "https://a.cn/1.jpg?x=1&y=2", "2.webp": "https://a.cn/b (1).png"])
        #expect(linked == #"<img src="https://a.cn/1.jpg?x=1&amp;y=2"><section style="background-image: url(https://a.cn/b%20%281%29.png)">x</section><image xlink:href="https://a.cn/1.jpg?x=1&amp;y=2"/><img src="图片/3.webp">"#)
    }

    @Test("存一篇：原版.html 就是插件交来的整页清过一遍，原版自己只加编码、规定、不带来源网址和标题；不下载时图写原地址；不套 himind 自己的外框")
    func writesOriginal() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", W.collect())
        let page = try original(agent, Self.folder)
        #expect(page == """
            <!DOCTYPE html>
            <html><head>
            <meta charset="utf-8">
            <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src 'self' file: data: https://mmbiz.qpic.cn https://res.wx.qq.com; \
            style-src 'unsafe-inline' https://res.wx.qq.com; font-src data: https://res.wx.qq.com; base-uri 'none'; form-action 'none'">
            <meta name="referrer" content="no-referrer">
            <title>虚构的公众号文章</title>
            <link rel="stylesheet" href="https://res.wx.qq.com/fake/appmsg.css"><style>.rich_media_title { font-size: 22px; }</style></head>\
            <body id="activity-detail" class="zh_CN"><div id="img-content" class="rich_media_wrp"><h1 class="rich_media_title" id="activity-name">虚构的公众号文章</h1>\
            <div id="meta_content" class="rich_media_meta_list"><span class="rich_media_meta rich_media_meta_text">张三</span></div>\
            <div id="js_content" class="rich_media_content"><section style="font-size: 15px;"><p>第一段讲<strong>重点</strong>。</p>\
            <p><img src="https://mmbiz.qpic.cn/fake/body-1.jpg" data-ratio="0.5"></p><h2>小标题</h2><p>第二段有<a href="https://example.com/more">链接</a>。</p>\
            </section></div></div></body></html>

            """, "防：在浏览器里打开原版时跑了夹带的程序、去连别的网站；看原版时向微信报自己从哪来，图被防盗链挡住；套了 himind 自己的外框走样\n\(page)")

        // 标题里的记号照字写
        _ = try await agent.post("/v1/collect", W.collect(raw: W.article(title: "第二篇 <b> & \"引号\"", mid: "2247480002")))
        let folder = try #require(try agent.items().first { $0["source_id"] == .text(W.id(mid: "2247480002")) }?["folder"]?.text)
        #expect(try original(agent, folder).contains("<title>第二篇 &lt;b&gt; &amp; \"引号\"</title>"))
    }

    @Test("文件的下载状态一变，原版跟 内容.md 一起照原始数据重写（手改、删掉的都写回来）；图怎么下等第 04 张开下载时再核对")
    func rewritten() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", W.collect())
        let file = agent.library.appending(path: Self.folder).appending(path: Library.originalFile)
        let written = try String(contentsOf: file, encoding: .utf8)
        try Data("手改的".utf8).write(to: file)
        await agent.agent.library.relinkContents(item: 1)
        #expect(try String(contentsOf: file, encoding: .utf8) == written, "防：下载状态变了，原版里的图还指着旧地方")
        try FileManager.default.removeItem(at: file)
        await agent.agent.library.relinkContents(item: 1)
        #expect(try String(contentsOf: file, encoding: .utf8) == written)
    }

    @Test("窗口经外框要原版：/v1/pages/<编号> 回原版.html 原样；没有这一条、推文（没有原版）、插件来要、写错的都要不到")
    func servesPage() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", W.collect())
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100")]))
        let reply = try await agent.get("/v1/pages/1")
        let saved = Data(try original(agent, Self.folder).utf8)
        #expect(reply.status == 200 && reply.data == saved, "防：框里看到的不是存下来的那份")
        #expect(reply.headers["content-type"] == "text/html; charset=utf-8" && reply.headers["cache-control"] == "no-store")
        #expect(try await agent.get("/v1/pages/2").status == 404, "防：推文没有原版，要到别的文件")
        #expect(try await agent.get("/v1/pages/9").status == 404)
        #expect(try await agent.get("/v1/pages/1", origin: TestAgent.pluginOrigin).status == 403, "防：网页、插件读得到资料库里的原版")
        #expect(try await agent.send("POST", "/v1/pages/1", origin: nil).status == 405)
        for path in ["/v1/pages/1?x=1", "/v1/pages/1/2", "/v1/pages/0", "/v1/pages/%2e%2e"] { #expect(try await agent.get(path).status == 404, "\(path)") }
    }

    private func original(_ agent: TestAgent, _ folder: String) throws -> String {
        try String(contentsOf: agent.library.appending(path: folder).appending(path: Library.originalFile), encoding: .utf8)
    }
}
