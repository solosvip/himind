import Foundation
import Shared
import Testing
@testable import Agent

// 公众号小绿书（图片分享，公众号这条线第 08 张）：插件交来图（地址、宽高）和字，后台不写原版，内容.md 图在上、字在下，图照下载设置下。
// 防：小绿书存不进；多写一份原版；图丢了、编号和下载对不上；列表那一行的封面比例不对；没图的存成空的一条。
@Suite struct WechatPictureTests {
    typealias W = FakeWechat
    static let folder = "收藏/小绿书/@虚构公众号/2026-12-02 周末"

    @Test("收成一条：内容.md 图在上、字在下（不下载时写原地址）；不写原版")
    func contents() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let reply = try await agent.post("/v1/collect", W.collect(raw: W.pictures()))
        #expect(reply.status == 200 && reply.body["status"].string == "accepted", "\(reply.body)")
        #expect(try agent.contents(Self.folder) == """
            ---
            来源: 小绿书
            公众号: "虚构公众号"
            发布: 2026-12-02 10:00
            保存: 2026-11-10 09:00
            链接: https://mp.weixin.qq.com/s/FakeShortLink01
            ---

            # 周末

            ![](https://mmbiz.qpic.cn/fake/pic-1.jpg)

            ![](https://mmbiz.qpic.cn/fake/pic-2.jpg)

            周末去看海。
            第二行 & \\<好天气>。

            """)
        let original = agent.library.appending(path: Self.folder).appending(path: Library.originalFile)
        #expect(!FileManager.default.fileExists(atPath: original.path), "防：小绿书多写一份原版")
        #expect(try agent.rows("SELECT name FROM files ORDER BY name").map { $0[0].text } == ["1.webp", "2.webp"],
                "防：封面就是第一张图时多编一个号、多下一回")
    }

    @Test("列表那一行：封面照第一张图的宽高；标题不是第一行字时摘要从头")
    func listRow() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", W.collect(raw: W.pictures()))
        let page = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?source=wxnote&limit=10").data)
        let item = try #require(page.items.first)
        #expect(item.lead == "周末" && item.summary == "周末去看海。 第二行 & <好天气>。")
        #expect(item.media.first.map { [$0.width, $0.height] } == [1080, 1440], "防：小绿书的竖图照公众号封面的横比例排")
    }

    @Test("图：没写宽高的照 3:4；不是网址的去掉；最多 20 张；一张也没有、字是空的照样能存（字可以没有）")
    func pictures() throws {
        let raw: JSONValue = .array([W.picture("javascript:alert(1)", 10, 10), W.picture(W.pictureURLs[1], 0, 0)]
                                    + (0..<30).map { W.picture("https://mmbiz.qpic.cn/fake/\($0).jpg", 800, 600) })
        let pictures = try WechatPicture.list(raw)
        #expect(pictures.count == 19 && pictures[0] == WechatPicture(url: W.pictureURLs[1], width: 1080, height: 1440))
        #expect(pictures[1] == WechatPicture(url: "https://mmbiz.qpic.cn/fake/0.jpg", width: 800, height: 600))
        let page = WechatPicture.page([pictures[0]], text: "")
        #expect(try WechatPage(page).body.xmlString == #"<div id="js_content"><p><img src="https://mmbiz.qpic.cn/fake/pic-2.jpg"></img></p></div>"#
                || WechatPage(page).body.xmlString == #"<div id="js_content"><p><img src="https://mmbiz.qpic.cn/fake/pic-2.jpg"/></p></div>"#)
    }

    @Test("没图的小绿书拒收，说清楚")
    func rejects() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        for pictures in [[], [W.picture("data:image/png;base64,AAAA", 1, 1)]] {
            let reply = try await agent.post("/v1/collect", W.collect(raw: W.pictures(pictures)))
            #expect(reply.status == 400 && reply.body["error"].string == "小绿书缺图片，请刷新页面后重试", "\(reply.body)")
        }
        #expect(try agent.items().isEmpty)
    }
}
