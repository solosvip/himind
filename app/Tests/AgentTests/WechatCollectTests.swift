import Foundation
import Shared
import Testing
@testable import Agent

// 公众号文章从插件交给后台（公众号这条线第 02 张）：收成一条、作者是公众号（署名另记）、内容.md、按文章编号去重、
// 废纸篓里的再存放回来、搜得到、列表那一行要的标题、摘要、封面。
// 防：公众号文章存不进、存成两份、作者记成署名的人、内容.md 缺开头那几样或正文、列表那一行没摘要没封面。
@Suite struct WechatCollectTests {
    typealias W = FakeWechat
    static let folder = "收藏/公众号/@虚构公众号/2026-12-02 虚构的公众号文章"

    @Test("收成一条：来源公众号，作者是公众号（编号用公众号编号解出来的数字），署名另记；头像照固定资源记下要下")
    func collects() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let reply = try await agent.post("/v1/collect", W.collect())
        #expect(reply.status == 200 && reply.body["status"].string == "accepted")
        let item = try #require(try agent.items().first)
        #expect(item["source"] == .text("wechat") && item["source_id"] == .text(W.id()))
        #expect(item["author_id"] == .text(W.account) && item["author_handle"] == .text("虚构公众号"))
        #expect(item["url"] == .text(W.shortLink) && item["folder"] == .text(Self.folder))
        #expect(try agent.rows("SELECT source, author_id, url FROM avatars")
            == [[.text("wechat"), .text(W.account), .text("https://mmbiz.qpic.cn/fake/avatar.png")]])

        let raw = try agent.rawData(Self.folder)
        #expect(raw["source"] == .string("wechat") && raw["id"] == .string(W.id()) && raw["page_url"] == .string(W.shortLink))
        #expect(raw["article"] == W.article())
    }

    @Test("内容.md：开头标题、公众号、署名、发布时间、原文链接、原创标记、付费文章只存了试读部分；正文转成标准 Markdown；图先记原地址；封面不在正文里不写进来")
    func contents() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", W.collect())
        #expect(try agent.contents(Self.folder) == """
            ---
            来源: 公众号
            公众号: "虚构公众号"
            署名: "张三"
            发布: 2026-12-02 10:00
            保存: 2026-11-10 09:00
            链接: https://mp.weixin.qq.com/s/FakeShortLink01
            原创: 是
            ---

            # 虚构的公众号文章

            第一段讲**重点**。

            ![](https://mmbiz.qpic.cn/fake/body-1.jpg)

            ### 小标题

            第二段有[链接](https://example.com/more)。

            """)

        // 没有署名、不是原创的，开头不写这两行
        _ = try await agent.post("/v1/collect", W.collect(raw: W.article(title: "第二篇", mid: "2247480002", author: "", original: false)))
        let second = try agent.contents("收藏/公众号/@虚构公众号/2026-12-02 第二篇")
        #expect(!second.contains("署名:") && !second.contains("原创:") && !second.contains("付费:") && second.contains("\n公众号: \"虚构公众号\"\n发布: "))

        // 付费文章没买（第 07 张）：插件交来的只是试读部分，开头写明（防：只存了一截，AI 和人都当成全文）
        _ = try await agent.post("/v1/collect", W.collect(raw: W.article(title: "第三篇", mid: "2247480003", trial: true)))
        let third = try agent.contents("收藏/公众号/@虚构公众号/2026-12-02 第三篇")
        #expect(third.contains("\n原创: 是\n付费: 仅保存了试读部分\n---\n"))
    }

    @Test("按公众号编号＋消息编号＋第几篇认同一篇：短链接、长链接打开都只有一份；再点是重新抓取；废纸篓里的再存放回来")
    func dedupes() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        #expect(try await agent.post("/v1/collect", W.collect(page: W.longLink)).body["status"].string == "accepted")
        #expect(try await agent.post("/v1/collect", W.collect(page: W.shortLink)).body["status"].string == "already_collected")
        #expect(try await agent.post("/v1/collected", W.query([W.id(), W.id(idx: "2")])).body["collected_ids"] == .array([.string(W.id())]))

        let changed = W.article(page: W.page(body: "<p>改过的正文</p>"))
        #expect(try await agent.post("/v1/collect", W.collect("refresh", raw: changed)).body["status"].string == "updated")
        #expect(try agent.contents(Self.folder).hasSuffix("# 虚构的公众号文章\n\n改过的正文\n"))

        _ = try await agent.post(TrashAPI.trash, .object(["ids": .array([.int(1)]), "trashed": .bool(true)]), origin: nil)
        #expect(try await agent.post("/v1/collect", W.collect()).body["status"].string == "restored")
        // 同一个公众号的第 2 篇是另一条
        #expect(try await agent.post("/v1/collect", W.collect(raw: W.article(title: "同一次推送的第二篇", idx: "2"))).body["status"].string == "accepted")
        #expect(try agent.items().count == 2)
    }

    @Test("列表那一行：标题、摘要、公众号名和头像、封面（列表的第一张图）")
    func listRow() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", W.collect())
        let page = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?source=wechat&limit=10").data)
        let item = try #require(page.items.first)
        #expect(item.lead == "虚构的公众号文章" && item.summary == "一句话摘要" && item.authorName == "虚构公众号")
        #expect(item.media.count == 1 && item.media.first?.kind == .image)
        // 不下载时列表从原网站拿封面
        #expect(item.media.first?.thumb == "https://mmbiz.qpic.cn/fake/cover.jpg")

        // 没写摘要的拿正文开头顶上
        _ = try await agent.post("/v1/collect", W.collect(raw: W.article(title: "没摘要", mid: "2247480002", summary: "")))
        let both = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?source=wechat&limit=10").data)
        #expect(both.items.first { $0.lead == "没摘要" }?.summary == "第一段讲重点。 小标题 第二段有链接。")
    }

    @Test("关键词搜得到标题、正文、公众号名、署名") func searchable() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", W.collect())
        for word in ["公众号文章", "第二段有链接", "虚构公众号", "张三"] {
            #expect(try await agent.get("/v1/items?q=\(word.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)!)").body["items"].array?.count == 1, "搜「\(word)」")
        }
    }

    @Test("缺东西、对不上的拒收，说清楚缺了什么") func rejects() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        func error(_ body: JSONValue) async throws -> String? {
            let reply = try await agent.post("/v1/collect", body)
            #expect(reply.status == 400)
            return reply.body["error"].string
        }
        #expect(try await error(W.collect(raw: W.article(title: " "))) == "公众号文章缺标题，请刷新页面后重试")
        #expect(try await error(W.collect(raw: W.article(page: ""))) == "公众号文章缺正文，请刷新页面后重试")
        #expect(try await error(W.collect(raw: W.article(page: "<div><p>没关上</div>"))) == "公众号文章的正文读不懂，请更新插件和 himind 后重试")
        #expect(try await error(W.collect(raw: W.article(page: #"<html xmlns="http://www.w3.org/1999/xhtml"><body><p>没有正文区</p></body></html>"#)))
                == "公众号文章的正文读不懂，请更新插件和 himind 后重试", "防：整页里找不到正文区也收下，存一篇空文章")
        #expect(try await error(W.collect(raw: W.article(published: nil))) == "公众号文章的发布时间读不出来，微信页面可能已改版，请更新插件和 himind 后重试")
        #expect(try await error(W.collect(raw: W.article(mid: ""))) == "公众号文章缺文章编号，请刷新页面后重试")
        #expect(try await error(W.collect(rootId: "别的编号")) == "收件请求的编号和公众号文章的编号对不上")
        #expect(try await error(W.collect(kind: "tweet")) == "公众号的收件请求只能是文章")
        #expect(try await error(W.collect(raw: W.article(type: "picture"))) == "小绿书缺图片，请刷新页面后重试")
        #expect(try agent.items().isEmpty)
    }
}
