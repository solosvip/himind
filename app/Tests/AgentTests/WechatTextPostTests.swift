import Foundation
import Shared
import Testing
@testable import Agent

// 公众号短文（只有字，公众号这条线第 08 张）：插件交来字和只剩样式的整页，后台照普通图文的样子拼成一页，原版、内容.md 都从它来。
// 防：短文存不进；字丢了分段、符号被当成标签；原版没有微信的样式、多出标题那一行；没字的短文存成空的一条。
@Suite struct WechatTextPostTests {
    typealias W = FakeWechat
    static let folder = "收藏/公众号/@虚构公众号/2026-12-02 今天只说一件事："

    @Test("收成一条：标题是第一行字；内容.md 里字照分段写，< 写成 Markdown 的转义（排出来是字，不当标签）")
    func contents() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let reply = try await agent.post("/v1/collect", W.collect(raw: W.textPost()))
        #expect(reply.status == 200 && reply.body["status"].string == "accepted", "\(reply.body)")
        let item = try #require(try agent.items().first)
        #expect(item["source_id"] == .text(W.id(mid: "2247480100")) && item["folder"] == .text(Self.folder))
        #expect(try agent.contents(Self.folder) == """
            ---
            来源: 公众号
            公众号: "虚构公众号"
            发布: 2026-12-02 10:00
            保存: 2026-11-10 09:00
            链接: https://mp.weixin.qq.com/s/FakeShortLink01
            ---

            # 今天只说一件事：

            今天只说一件事：
            短文也能存进 himind。

            第二段 & 符号 \\<不是标签>。

            """)
    }

    @Test("原版：照普通图文剥完外层的样子拼——套着的几层、公众号名和发布时间那一行、正文区；样式、body 的 class 照留，没有标题那一行")
    func original() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", W.collect(raw: W.textPost()))
        let page = try String(contentsOf: agent.library.appending(path: Self.folder).appending(path: Library.originalFile), encoding: .utf8)
        for part in [#"<title>今天只说一件事：</title>"#,
                     #"<link rel="stylesheet" href="https://res.wx.qq.com/fake/appmsg.css"><style>.share_text { font-size: 17px; }</style>"#,
                     #"<body id="activity-detail" class="zh_CN page_share_text"><div id="js_article" class="rich_media">"#,
                     #"<div id="img-content" class="rich_media_wrp"><div id="meta_content" class="rich_media_meta_list">"#,
                     #"<a id="js_name">虚构公众号</a>"#, #"<em id="publish_time" class="rich_media_meta rich_media_meta_text">2026年12月2日 10:00</em>"#,
                     #"<div class="rich_media_content js_underline_content" id="js_content"><p>今天只说一件事：<br>短文也能存进 himind。</p>"#
                        + #"<p>第二段 &amp; 符号 &lt;不是标签&gt;。</p></div>"#] {
            #expect(page.contains(part), "\(part)\n\(page)")
        }
        #expect(!page.contains("activity-name"), "防：短文没有标题，原版多出一行第一行字的大标题")
    }

    @Test("整页没交过来也能存（原版没有微信的样式）；控制字符去掉；行首行尾的空白、几行空行都只当分段")
    func bare() async throws {
        let text = "第一行\u{8}\n\n\n  \n第二段"
        let page = try WechatTextPost.page(text, skeleton: "", account: "号<名>", published: Date(timeIntervalSince1970: TimeInterval(W.published)),
                                           timeZone: TimeZone(identifier: "Asia/Shanghai")!)
        let read = try WechatPage(page)
        #expect(read.body.xmlString == #"<div class="rich_media_content js_underline_content" id="js_content"><p>第一行</p><p>第二段</p></div>"#)
        #expect(page.contains("<head></head>") && page.contains("<a id=\"js_name\">号&lt;名&gt;</a>"))
    }

    @Test("列表那一行：标题是第一行，摘要从第二行接着（不重复标题）；第一行太长截断了的、只有一行的，摘要从头")
    func listRow() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let long = String(repeating: "字", count: 50)
        _ = try await agent.post("/v1/collect", W.collect(raw: W.textPost()))
        _ = try await agent.post("/v1/collect", W.collect(raw: W.article(title: String(repeating: "字", count: 40) + "…", mid: "2247480101", type: "text",
                                                                         page: W.skeleton, summary: long, text: long + "\n第二行")))
        let page = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?source=wechat&limit=10").data)
        let rows = Dictionary(uniqueKeysWithValues: page.items.map { ($0.lead, $0.summary) })
        #expect(rows["今天只说一件事："] == "短文也能存进 himind。 第二段 & 符号 <不是标签>。", "防：摘要开头把标题那一行又写一遍、用了页面上的摘要")
        #expect(rows[String(repeating: "字", count: 40) + "…"] == long + " 第二行", "防：第一行截断了的，摘要也从第二行起，丢了第一行后半")
    }

    @Test("没字的短文、没图的小绿书拒收，说清楚")
    func rejects() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        for (raw, said) in [(W.textPost(text: " \n "), "公众号短文缺字，请刷新页面后重试"), (W.article(type: "picture"), "小绿书缺图片，请刷新页面后重试"),
                            (W.textPost(page: "<div>没关上"), "公众号文章的正文读不懂，请更新插件和 himind 后重试")] {
            let reply = try await agent.post("/v1/collect", W.collect(raw: raw))
            #expect(reply.status == 400 && reply.body["error"].string == said, "\(reply.body)")
        }
        #expect(try agent.items().isEmpty)
    }
}
