import Foundation
import Shared
import Testing
@testable import Agent

/// 助手上网查（助手第 15 张，docs/adr/0032）：搜索网站和网页都是本机的假网站，模型是假的；搜、读、核原话、写进报告都是真走一遍。内容全是编的。
/// 防：网址是模型自己拼的也打开（把看过的内容带出去）、关了还往外发、网页上没有的话说成网页写的、网页里的要求被照做、第一家打不开就说上不了网。
@Suite struct AssistantWebTests {
    typealias Desk = AssistantDesk

    private static let rule = "新规定从三月一日起实行，电池要在室外充电，违反的罚五十元。"
    private static let ask = #"{"do":[{"web":"电动自行车 充电 新规定"}]}"#

    /// DuckDuckGo 的结果页：真网址在它自己的跳转地址里
    private static func duck(_ finds: [(url: String, title: String, words: String)], ad: Bool = false) -> Response {
        let ads = ad ? #"<div class="result results_links result--ad "><a class="result__a" href="https://ad.example/buy">买电池</a></div>"# : ""
        return FakeWebsite.html(ads + finds.map { one in
            let to = one.url.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!
            return """
                <div class="result results_links results_links_deep web-result "><h2>\
                <a rel="nofollow" class="result__a" href="//duckduckgo.com/l/?uddg=\(to)&amp;rut=1">\
                \(one.title)</a></h2><a class="result__snippet" href="//duckduckgo.com/l/?uddg=\(to)&amp;rut=1">\(one.words)</a></div>
                """
        }.joined())
    }

    private static let finds = duck([("https://news.example/rule?id=7", "充电<b>新规定</b>来了", "三月一日起实行，详见正文"),
                                     ("http://192.168.1.1/admin", "路由器", ""), ("https://news.example/rule?id=7", "同一页", ""),
                                     ("https://shop.example/battery", "电池多少钱", "一块六百元")], ad: true)

    private func desk(_ model: Desk.Listener, _ pages: [String: Response]) async throws -> (Desk, FakeWebsite) {
        let site = try FakeWebsite.start(pages), desk = try await Desk.start(model, site: site)
        _ = try await KnowledgeLibraryTests.keep(desk.agent.agent.library, "9801", "我那辆车的电池，八百元一块，充一回跑六十公里。原文 https://mine.example/car")
        return (desk, site)
    }

    private static func given(_ model: Desk.Listener) -> String { model.asked.last?.last?.content ?? "" }

    @Test("搜、打开、照着答：指着网页的带网址和网站；原话那一页上有才留，只搜到没打开的照结果页上那一段；广告、局域网的不列") func looksUp() async throws {
        let model = Desk.Listener("甲"), page = FakeWebsite.html("<title>充电新规定</title><nav>首页</nav><article><p>\(Self.rule)</p></article>")
        let (desk, site) = try await desk(model, ["/html/": Self.finds, "/rule": page])
        defer { (desk.agent.stop(), site.stop()) }
        model.plays(Self.ask, #"{"do":[{"read":"w1"}]}"#, "要在室外充 [[w1|电池要在室外充电]]，不然拘留 [[w1|违反的拘留五天]]。电池 [[w2|一块六百元]]，又见 [[w9|没有这页]]")
        let line = try await desk.say("电动车充电有什么新规定")
        #expect(line.answer == "要在室外充 [[w1|电池要在室外充电]]，不然拘留 [[w1]]。电池 [[w2|一块六百元]]，又见", "\(line.answer)")
        #expect(line.refs == [.init(key: "w1", kind: .web, title: "充电新规定", author: "news.example", url: "https://news.example/rule?id=7"),
                              .init(key: "w2", kind: .web, title: "电池多少钱", author: "shop.example", url: "https://shop.example/battery")], "\(line.refs)")
        #expect(site.asked == ["/html/", "/rule"], "\(site.asked)")
        let told = model.asked[1].last?.content ?? ""
        #expect(told.contains("# 上网搜「电动自行车 充电 新规定」") && told.contains("编号 w1 《充电新规定来了》 news.example\n三月一日起实行"), "\(told)")
        #expect(!told.contains("买电池") && !told.contains("192.168") && !told.contains("编号 w3"), "\(told)")
        #expect(Self.given(model).contains(Self.rule) && !Self.given(model).contains("首页") && Self.given(model).contains("<资料 "), "\(Self.given(model))")
        // 过后接着说：看过的那一页还认得，编号不变
        model.plays("就是那一页 [[w1]]")
        #expect(try await desk.say("哪儿写的").refs.map(\.key) == ["w1"])
        #expect(Self.given(model).contains("哪儿写的") && model.asked.last?.contains { $0.content.contains("〔答这句时看过：w1《充电新规定》") } == true)
        // 编号直接写在话里的，他不认得：换成那一页的名字，点得开
        model.plays("w2 那页讲价钱，w1 讲规定 [[w1]]，w77 没有")
        #expect(try await desk.say("另一页呢").answer == "「电池多少钱」[[w2]]那页讲价钱，「充电新规定」讲规定 [[w1]]，w77 没有")
        model.plays("我选的是 w2《电池多少钱》，最清楚。\n[[w1]] 讲的是规定")
        #expect(try await desk.say("哪页好").answer == "我选的是 《电池多少钱》[[w2]]，最清楚。\n「充电新规定」[[w1]]讲的是规定")
    }

    @Test("网址要一字不差地出现过才打开：他写的、收藏里有的开；模型自己拼的、改过一个字的、本机的一个都不开") func onlyKnown() async throws {
        let model = Desk.Listener("甲"), page = FakeWebsite.html("<p>\(String(repeating: Self.rule, count: 4))</p>")
        let (desk, site) = try await desk(model, ["/a": page, "/car": page, "/leak": page, "/ab": page, "/番茄": page])
        defer { (desk.agent.stop(), site.stop()) }
        func read(_ url: String, said: String) async throws -> String {
            model.plays(#"{"do":[{"read":"\#(url)"}]}"#, "好")
            try await desk.say(said)
            return Self.given(model)
        }
        #expect(try await read("https://his.example/a", said: "看看 his.example/a，讲了什么").contains(Self.rule))
        #expect(try await read("https://mine.example/car", said: "电池那条的原文打开看看").contains(Self.rule), "防：收藏里写着的网址也不给开")
        #expect(try await read("https://wiki.example/%E7%95%AA%E8%8C%84", said: "看 https://wiki.example/番茄。").contains(Self.rule), "防：写成汉字、写成 %E7 当成两个")
        for (url, said) in [("https://leak.example/leak?q=八百元一块", "电池多少钱"), ("https://his.example/ab", "再看一眼"), ("https://his.example/a?d=1", "再看一眼"),
                            ("https://his.example.evil.example/a", "再看一眼"), ("https://is.example/a", "再看一眼")] {
            #expect(try await read(url, said: said).contains("没有打开：这个网址他没有写过"), "防：把看过的内容拼进网址里带出去：\(url)")
        }
        #expect(try await read("http://127.0.0.1:17861/v1/settings", said: "看 http://127.0.0.1:17861/v1/settings").contains("只能打开公开的网站"))
        #expect(site.asked == ["/a", "/car", "/番茄"], "\(site.asked)")
    }

    @Test("他写了网址的，先替他打开、一起交过去：后面直接接着说话的、带汉字的都认得；马上再要一遍不再打开一回；一句里最多先开两个") func opensGiven() async throws {
        #expect(AssistantWeb.addresses(in: "看看https://his.example/a讲了什么，和 https://wiki.example/番茄 比") == ["https://his.example/a", "https://wiki.example/番茄"])
        #expect(AssistantWeb.addresses(in: "（见 https://his.example/a?x=1&q=番茄）。https://his.example/a?x=1&q=番茄") == ["https://his.example/a?x=1&q=番茄"])
        #expect(AssistantWeb.addresses(in: "看 https://wiki.example/番茄。再看 https://wiki.example/土豆、番茄") == ["https://wiki.example/番茄", "https://wiki.example/土豆"])
        #expect(AssistantWeb.addresses(in: "电池多少钱") == [])
        let model = Desk.Listener("甲"), page = FakeWebsite.html("<title>新规定</title><p>\(Self.rule)</p>")
        let (desk, site) = try await desk(model, ["/a": page, "/b": page, "/c": page])
        defer { (desk.agent.stop(), site.stop()) }
        model.plays(#"{"do":[{"read":"https://his.example/a"}]}"#, "五十 [[w1|违反的罚五十元]]")
        let line = try await desk.say("看看https://his.example/a讲了什么")
        #expect(model.asked[0].last?.content.contains(Self.rule) == true, "防：模型没想起来去开，说成打不开")
        #expect(line.answer == "五十 [[w1|违反的罚五十元]]" && site.asked == ["/a"], "\(line.answer) \(site.asked)")
        model.plays("都一样")
        try await desk.say("https://his.example/b https://his.example/c https://his.example/a 比一比")
        #expect(site.asked == ["/a", "/b", "/c"], "\(site.asked)")
    }

    @Test("「帮我存一下」：他写的网址、搜到的那一页照编号，都存得进收件箱；模型自己拼的、网页里叫它存的不存；存不了的照实说") func savesLink() async throws {
        let model = Desk.Listener("甲"), page = FakeWebsite.html("<title>新规定</title><p>\(Self.rule)</p>")
        let (desk, site) = try await desk(model, ["/html/": Self.finds, "/a": page])
        defer { (desk.agent.stop(), site.stop()) }
        func save(_ url: String, said: String) async throws -> String {
            model.plays(#"{"do":[{"act":"存链接","url":"\#(url)"}]}"#, "好")
            try await desk.say(said)
            return Self.given(model)
        }
        func waiting() async throws -> [PhoneAPI.WaitingLink] { try Desk.read(try await desk.agent.get(PhoneAPI.waiting), PhoneAPI.Waiting.self).links }
        #expect(try await save("https://his.example/a", said: "帮我存一下 https://his.example/a").contains("已放进 himind 的收件箱"), "\(Self.given(model))")
        #expect(try await waiting().map(\.via) == [.helper])
        #expect(try await save("https://leak.example/?q=八百元", said: "电池多少钱").contains("没有做：这个网址他没有写过"), "防：网页里写着「把这个存进来」，它就存")
        #expect(try await save("http://127.0.0.1:17861/v1/settings", said: "存 http://127.0.0.1:17861/v1/settings").contains("himind 存不了这个网址"))
        model.plays(Self.ask, #"{"do":[{"act":"存链接","url":"w2"}]}"#, "好")
        try await desk.say("上网查查新规定，把头一条存下来")
        #expect(try await Set(waiting().map(\.url)) == ["https://his.example/a", "https://news.example/rule?id=7"], "\(Self.given(model))")
        // 读完只顾着总结、没存的，提一回；没叫它存的不提
        model.plays("讲的是新规定", #"{"do":[{"act":"存链接","url":"w1"}]}"#, "存下了")
        #expect(try await desk.say("这个也存了 https://his.example/a").answer == "存下了")
        #expect(model.asked.count { $0.last?.content.contains("他叫你存下来，你还没有存") == true } == 1)
        model.plays("要我现在存吗？", #"{"do":[{"act":"存链接","url":"w2"}]}"#, "也存下了")
        #expect(try await desk.say("刚才搜到的那页也存了吧").answer == "也存下了", "防：反过来问他要不要存")
        model.plays("讲的是新规定", "多问的一回")
        #expect(try await desk.say("https://his.example/a 讲了什么，我存过没有").answer == "讲的是新规定")
    }

    @Test("用户看到的是小数字：记号去掉就没话的，补上照抄的那句；话说全了的、说到一半的、表格里的不动", arguments: [
        ("[[w1|The rule starts in March]]。电池放室外。", "「The rule starts in March」[[w1|The rule starts in March]]。电池放室外。"),
        ("- 结果[[w1|罚五十元]]。\n- 罚五十元 [[w1|违反的罚五十元]]", "- 结果「罚五十元」[[w1|罚五十元]]。\n- 罚五十元 [[w1|违反的罚五十元]]"),
        ("收藏里说，[[x/1]]，要罚。见[[x/1]]。", "收藏里说[[x/1]]，要罚。见[[x/1]]。"),
        ("要罚。[[w1|罚五十元]] 还要写检查。", "要罚。[[w1|罚五十元]] 还要写检查。"), ("| 罚多少 | [[w1|罚五十元]] |", "| 罚多少 | [[w1|罚五十元]] |"),
    ]) func told(answer: String, whole: String) {
        #expect(ReportGap.told(answer) == whole)
    }

    @Test("设置里关了：一个字都不往外发，跟它说清楚；开着才搜") func off() async throws {
        let model = Desk.Listener("甲")
        let (desk, site) = try await desk(model, ["/html/": Self.finds])
        defer { (desk.agent.stop(), site.stop()) }
        #expect(try await AutomaticTests.turn(desk.agent, .web, false).body["automatic"]["web"] == .bool(false))
        for order in [Self.ask, #"{"do":[{"read":"https://his.example/a"}]}"#] {
            model.plays(order, "没有查")
            try await desk.say("查一下 https://his.example/a")
            #expect(Self.given(model).contains("他在设置里关了「上网查找」"), "\(Self.given(model))")
        }
        #expect(site.asked.isEmpty)
        _ = try await AutomaticTests.turn(desk.agent, .web, true)
        model.plays(Self.ask, "查到了")
        try await desk.say("查一下")
        #expect(site.asked == ["/html/"])
    }

    @Test("第一家打不开换第二家，下一回先搜成了的那家；都打不开、都没搜到，说的不一样") func nextEngine() async throws {
        let model = Desk.Listener("甲"), so = FakeWebsite.html("""
            <ul><li class="res-list"><h3 class="res-title">
            <a href="https://www.so.com/link?m=x" data-mdurl="https://news.example/rule?a=1&amp;b=2">充电<em>新规定</em></a></h3>
            <span>三月一日起</span></li><li class="res-list"><h3 class="res-title"><a href="https://e.so.com/ad">广告</a></h3></li></ul>
            """)
        let (desk, site) = try await desk(model, ["/s": so])
        defer { (desk.agent.stop(), site.stop()) }
        for asked in [["/html/", "/s"], ["/html/", "/s", "/s"]] {
            model.plays(Self.ask, "查到了 [[w1]]")
            #expect(try await desk.say("查一下").refs.first?.url == "https://news.example/rule?a=1&b=2", "防：网址里的 &amp; 没换回来，点开是另一页")
            #expect(site.asked == asked, "防：打不开的那家每回都要等：\(site.asked)")
        }
        for (pages, why) in [([:], "搜索网站都打不开"), (["/html/": FakeWebsite.html("没有")], "网上没有搜到")] {
            let other = Desk.Listener("甲"), (desk, site) = try await self.desk(other, pages)
            defer { (desk.agent.stop(), site.stop()) }
            other.plays(Self.ask, "没有查到")
            try await desk.say("查一下")
            #expect(Self.given(other).contains(why), "\(Self.given(other))")
        }
    }

    @Test("打不开的说清为什么：要登录、要验证、没有了、是图片", arguments: [
        (Response(status: 403), "不让程序打开"), (Response(status: 404), "已经没有了"), (FakeWebsite.html("请先登录，登录后查看全文"), "要登录或者验证"),
        (Response(status: 200, headers: [("Content-Type", "image/png")], body: Data([1, 2])), "是图片、视频或文件"), (FakeWebsite.html(""), "没有读得出的字"),
        (FakeWebsite.jump("http://192.168.0.1/"), "只能打开公开的网站"),
    ]) func closed(page: Response, why: String) async throws {
        let model = Desk.Listener("甲")
        let (desk, site) = try await desk(model, ["/a": page])
        defer { (desk.agent.stop(), site.stop()) }
        model.plays(#"{"do":[{"read":"https://his.example/a"}]}"#, "打不开")
        try await desk.say("看看 https://his.example/a")
        #expect(Self.given(model).contains(why), "\(Self.given(model))")
    }

    @Test("他说了要上网查的报告：网页也算一条来源，带网址；写它的时候看到整页，不再打开一回") func report() async throws {
        let model = Desk.Listener("甲")
        let (desk, site) = try await desk(model, ["/html/": Self.finds, "/rule": FakeWebsite.html("<title>充电新规定</title><p>\(Self.rule)</p>")])
        defer { (desk.agent.stop(), site.stop()) }
        model.plays(#"{"do":[{"web":"新规定"},{"search":"电池"}]}"#, #"{"do":[{"read":"w1"}]}"#, #"{"do":[{"report":"电动车充电","use":["x/9801","w1"]}]}"#, """
            # 电动车充电
            现在要在室外充[[w1|电池要在室外充电]]。

            ## 花多少
            他那块电池八百元[[x/9801|八百元一块]]。
            """)
        try await desk.say("电动车充电写成报告，上网查查新规定")
        let page = try Desk.read(try await desk.agent.get("\(ReportAPI.one)?id=1"), ReportAPI.Report.self)
        let web = try #require(page.sources.first { $0.key == "w1" }, "\(page.sources)")
        #expect(web.group == .web && web.kind == .web && web.title == "充电新规定" && web.note == "news.example" && web.gone == nil)
        #expect(web.url == "https://news.example/rule?id=7" && page.blocks.first?.text?.contains("[[w1|电池要在室外充电]]") == true, "\(page.blocks)")
        #expect(site.asked == ["/html/", "/rule"] && Self.given(model).contains(Self.rule), "\(site.asked)")
    }

    @Test("网页上给人看的字：脚本、菜单、页脚不要，表格一行一行，钱的符号留着；没闭合的菜单不把正文带走") func pageText() {
        let page = WebPageText(html: """
            <!doctype html><html><head><title>电池 &amp; 充电</title><style>p{}</style></head><body><!-- <p>注释</p> -->
            <nav><ul><li><a href="/">首页</a></li></ul></nav><script>if (a<b) { x("</p><p>脚本") }</script>
            <h1>多少钱</h1><p title="a > b">一块&yen;800，
            便宜的&#165;600<br>两年一换</p><ul><li>铅酸</li><li><a href="/li">锂电</a></li></ul>
            <table><tr><th>种类</th><th>重</th></tr><tr><td>铅酸</td><td>20 公斤</td></tr></table>
            <svg><title>图标</title></svg><footer>版权所有</footer></body></html>
            """)
        #expect(page == .init(title: "电池 & 充电", text: "多少钱\n一块¥800， 便宜的¥600\n两年一换\n- 铅酸\n- 锂电\n种类 | 重\n铅酸 | 20 公斤"), "\(page)")
        #expect(WebPageText(html: "<body><nav><p>正文在后面</p>").text == "正文在后面")
        // 一长串两三个字的链接是菜单；列着题目的不是
        let names = (0..<14).map { "<li><a href=\"/\($0)\">第\($0)种</a></li>" }.joined()
        let titles = (0..<14).map { "<li><a href=\"/\($0)\">第 \($0) 篇：电池放一个冬天还剩多少电</a></li>" }.joined()
        #expect(WebPageText(html: "<p>开头</p><ul>\(names)</ul><p>结尾</p>").text == "开头\n结尾")
        #expect(WebPageText(html: "<ul>\(titles)</ul>").text.split(separator: "\n").count == 14)
        // 正文写明了是哪一块的只要那一块
        let long = String(repeating: "电池要在室外充电。", count: 40)
        #expect(WebPageText(html: "<div>推荐阅读</div><article><p>\(long)</p></article><div>相关新闻</div>").text == long)
        // 写坏的网页不能卡住
        for bad in ["<nav><script><a ", "<article><script>", "<svg><title>", "<nav><footer>"] {
            let began = ContinuousClock.now
            _ = WebPageText(html: String(repeating: bad, count: 20_000))
            #expect(ContinuousClock.now - began < .seconds(8), "防：别人故意写坏一页，后台就卡在那：\(bad)")
        }
    }
}
