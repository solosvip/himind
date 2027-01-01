import Foundation
import Shared
import Testing
@testable import Agent

/// 助手替他点 himind 里点得到的（助手第 12～14 张，docs/adr/0031）：模型是假的，走的是窗口那些路。内容全是编的。
/// 防：以后多了一条路没人管；没点「执行」就动了手；连点两下做两回；改了设置退不回原样；标了不给看的漏出去。
@Suite struct DeedsTests {
    typealias Desk = AssistantDesk

    /// 影像 1、设计 2、AI 3 › 教程 4；收藏 1～5，6 在废纸篓里
    private func desk(_ model: Desk.Listener = .init("甲")) async throws -> Desk { try await AssistantEditTests.desk(model) }

    private func hands(_ desk: Desk) -> AssistantHands { desk.agent.agent.assistant.hands }
    /// 说过一句以后：接下来做的算在这一句头上
    private func by(_ desk: Desk) async throws -> Library.EditBy {
        let line = try await desk.say("你好")
        return .init(try #require(try await desk.agent.agent.library.assistantLine(line.id)), "甲")
    }
    private func act(_ desk: Desk, _ order: String, _ by: Library.EditBy?) async throws -> String {
        await hands(desk).act(try JSONValue.parse(Data(order.utf8)), by: by).0
    }
    private func deeds(_ desk: Desk, _ line: Int64) async throws -> [AssistantAPI.Deed] { try await desk.line(line).deeds ?? [] }
    private func pick(_ desk: Desk, _ deed: Int64, _ choice: String) async throws -> TestAgent.Reply {
        try await desk.post(AssistantAPI.deed, ["id": .int(deed), "choice": .string(choice)])
    }
    /// 点一下，等它做完
    private func picked(_ desk: Desk, _ deed: Int64, _ choice: String) async throws -> Int {
        let status = try await pick(desk, deed, choice).status
        await desk.agent.agent.assistant.idle()
        return status
    }

    @Test("窗口能要的每一条路：要么登记了一样，要么写明为什么不给它") func everyRoad() {
        let used = Set(Deeds.all.flatMap { [$0.road] + $0.also }.map(\.path)), roads = Set(Deeds.all.map(\.road.path)), kept = Deeds.kept.flatMap(\.paths)
        let lost = WindowAPI.forwarded.subtracting(used).subtracting(kept).sorted()
        #expect(lost.isEmpty, "这几条路助手还不会用：在 Assistant/Deeds 里登记一样，或者在 Deeds.kept 里写明为什么不给它")
        #expect(roads.union(kept).subtracting(WindowAPI.forwarded).isEmpty && roads.isDisjoint(with: kept), "没有这条路，或者两边都写了")
        #expect(Set(kept).count == kept.count && Set(Deeds.all.map(\.name)).count == Deeds.all.count, "写重了")
        #expect(Set(Deeds.groups.map(\.name)).count == Deeds.groups.count)
        for deed in Deeds.all {
            let words = deed.needs.map(\.word)
            #expect(Set(words).count == words.count && Set(words).isDisjoint(with: DeedReader.own), "「\(deed.name)」收的几样重名")
            #expect(deed.weight != .look || deed.back == nil && deed.asks == nil)
        }
        #expect(!Deeds.guide.contains("/v1/"))
    }

    /// 改了看得见、撤得回去的：做哪一样、看哪条路
    static let undone: [(String, String)] = [
        (#"{"act":"置顶作者","source":"X","author":"@AUTHOR","pinned":true}"#, "/v1/authors?source=x"),
        (#"{"act":"改外观","paper":"米灰","alpha":90}"#, SettingsAPI.settings),
        (#"{"act":"改图片质量","image_quality":75}"#, SettingsAPI.settings),
        (#"{"act":"开关自动保存","source":"小红书","on":false}"#, SettingsAPI.settings),
        (#"{"act":"开关自动做的事","which":"每日检查","on":false}"#, SettingsAPI.settings),
        (#"{"act":"改下载哪些平台","images":["小红书"]}"#, SettingsAPI.settings),
        (#"{"act":"改转写设置","when":"视频下好就转"}"#, TranscribeAPI.settings),
        (#"{"act":"改处理时间","mode":"一直","plug":true}"#, LocalModelAPI.state),
        (#"{"act":"给其他 AI 看","on":true}"#, ReadingAPI.state),
        (#"{"act":"改自动备份","mode":"每天","hour":3}"#, BackupAPI.state),
        (#"{"act":"新建收藏原因","name":"灵感"}"#, ReasonAPI.reasons),
        (#"{"act":"收藏原因改名","reason":"参考","name":"资料"}"#, ReasonAPI.reasons),
        (#"{"act":"收藏原因排前后","reason":"参考","place":1}"#, ReasonAPI.reasons),
        (#"{"act":"分类排前后","category":"设计"}"#, CategoryAPI.categories),
        (#"{"act":"停用分类","category":"设计"}"#, CategoryAPI.categories),
        (#"{"act":"新建提示词分类","kind":"图片","name":"剪纸"}"#, PromptAPI.prompts + "?ids="),
        (#"{"act":"开关拆解方向","direction":"知识点","on":false}"#, KnowledgeAPI.directions),
    ]

    @Test("说了就做的：做完看得见变了，点「撤销」和原来一样", arguments: undone) func undoes(order: String, path: String) async throws {
        let desk = try await desk(), by = try await by(desk)
        defer { desk.agent.stop() }
        let set = try JSONEncoder().encode(JSONValue.object(["paper_alpha": .object(["mi": .int(95)]), "xhs_auto_save": .bool(true)]))
        #expect(try await desk.agent.send("PUT", SettingsAPI.settings, body: set, origin: nil).status == 200)
        let authors = try await desk.agent.get("/v1/authors?source=x").body["authors"].array ?? []
        let order = order.replacing("@AUTHOR", with: authors.first?["name"].string ?? ""), before = try await desk.agent.get(path)
        #expect(before.status == 200)
        let told = try await act(desk, order, by)
        #expect(told.hasPrefix("做好了："), "\(told)")
        #expect(try await desk.agent.get(path).body != before.body, "没有变")
        let deed = try #require(try await deeds(desk, by.line).first)
        #expect(deed.state == .done && deed.undoable == true, "\(deed)")
        #expect(try await picked(desk, deed.id, "undo") == 200)
        #expect(try await desk.agent.get(path).body == before.body, "撤了和原来不一样")
        #expect(try await deeds(desk, by.line).first?.state == .undone)
        #expect(try await picked(desk, deed.id, "undo") == 409)
    }

    /// 设置里的每一项各由哪一样来改
    static let settings = [
        #"{"act":"改外观","paper":"米灰","alpha":90,"wechat_look":"大图卡片"}"#, #"{"act":"改图片质量","image_quality":75}"#, #"{"act":"图片自动归类","photo_filing":false}"#,
        #"{"act":"改导出放哪","folder":"/tmp","ask":false}"#, #"{"act":"开关自动做的事","which":"每日检查","on":false}"#, #"{"act":"改下载哪些平台","on":true}"#,
        #"{"act":"网页上的保存按钮","web_dot":false}"#, #"{"act":"恢复某个网站的保存按钮","site":"example.com"}"#, #"{"act":"显示高级设置","advanced":true}"#,
    ] + ["公众号", "收件箱里的推文", "小红书", "抖音", "Reddit", "YouTube", "哔哩哔哩", "Instagram"].map { #"{"act":"开关自动保存","source":"\#($0)","on":true}"# }

    @Test("设置里的每一项助手都改得了，或者写明为什么不给它（防：以后多了一项，它说做不了）") func everySetting() async throws {
        let desk = try await desk(), door = hands(desk).door, reader = DeedReader(library: desk.agent.agent.library, door: door)
        defer { desk.agent.stop() }
        var changed: Set<String> = []
        for order in Self.settings {
            let one = try JSONValue.parse(Data(order.utf8))
            let deed = try #require(Deeds.named(one["act"].string ?? ""), "\(order)")
            let filled = try await reader.fill(deed, one)
            for call in try await deed.calls?(filled, door) ?? filled.calls(deed) where call.path == SettingsAPI.settings {
                guard case .object(let fields) = call.body else { continue }
                changed.formUnion(fields.keys)
            }
        }
        #expect(SettingsRoutes.known.subtracting(changed).sorted() == Deeds.settingsKept.sorted())
        #expect(changed.isSubset(of: SettingsRoutes.known))
    }

    /// 只看的：做哪一样、回话里有什么
    static let looked: [(String, String)] = [
        (#"{"act":"各平台条数"}"#, #""source":"x""#), (#"{"act":"看设置"}"#, "paper"), (#"{"act":"看模型"}"#, "uses"), (#"{"act":"看备份"}"#, "schedule"),
        (#"{"act":"下载情况"}"#, "{"), (#"{"act":"星标情况"}"#, "{"), (#"{"act":"拆解方向","has":"知识点"}"#, "知识点"), (#"{"act":"写过的报告"}"#, "{"),
        (#"{"act":"收件箱"}"#, "{"), (#"{"act":"共享情况"}"#, "{"), (#"{"act":"自动翻译情况"}"#, "{"), (#"{"act":"整理到哪了","id":"x/9701"}"#, "没有整理过提示词"),
        (#"{"act":"统计"}"#, "{"), (#"{"act":"图片视频下好没有","ids":["x/9701"]}"#, "{"), (#"{"act":"本地模型情况"}"#, "queue"),
    ]

    @Test("只看的：每一类都看得到，什么都不记", arguments: looked) func looks(order: String, has: String) async throws {
        let desk = try await desk(), by = try await by(desk)
        defer { desk.agent.stop() }
        let told = try await act(desk, order, by)
        #expect(told.contains(has) && !told.contains("这一样这么写"), "\(told)")
        #expect(try await deeds(desk, by.line).isEmpty)
    }

    @Test("撤不回来的先备好：没点什么都没动；连点两下只做一回；点了「取消」就点不了「执行」") func asksFirst() async throws {
        let model = Desk.Listener("甲"), desk = try await desk(model)
        defer { desk.agent.stop() }
        func binned() throws -> Int { try desk.agent.rows("SELECT id FROM items WHERE trashed_at IS NOT NULL").count }
        model.plays(#"{"do":[{"act":"清空废纸篓","source":"X"}]}"#, "备好了，点「执行」就清空。")
        let line = try await desk.say("清空 X 的废纸篓"), deed = try #require(line.deeds?.first)
        #expect(deed.state == .waiting && deed.title == "清空废纸篓：X" && deed.detail == "1 条，彻底删除后找不回来")
        #expect(try binned() == 1)
        // 嘴上说好不算：再备一回，旧的那颗按钮收起来
        let again = try await desk.say("好，清空吧")
        #expect(again.deeds == nil, "没有再备的，只答了话")
        #expect(try binned() == 1)
        #expect(model.asked.last?.last?.content.contains("〔himind 附注：他还没有点你备好的：清空废纸篓：X（备好了，他还没有点）") == true)
        desk.clock.advance(seconds: 5)
        async let one = pick(desk, deed.id, "run"), two = pick(desk, deed.id, "run")
        let both = try await [one.status, two.status].sorted()
        await desk.agent.agent.assistant.idle()
        #expect(both == [200, 409])
        #expect(try binned() == 0)
        #expect(try await deeds(desk, line.id).first?.state == .done)
        try await desk.say("然后呢")
        #expect(model.asked.last?.last?.content.contains("他刚才点了你备好的：清空废纸篓：X（做好了）") == true)

        model.plays(#"{"do":[{"act":"彻底删除提示词","ids":["p9"]}]}"#, #"{"do":[{"act":"断开 Telegram"}]}"#, "备好了。")
        let other = try await desk.say("断开 Telegram"), left = try #require(other.deeds?.first)
        #expect(other.deeds?.count == 1, "没有这条提示词的不备")
        #expect(try await picked(desk, left.id, "cancel") == 200)
        #expect(try await picked(desk, left.id, "run") == 409)
        #expect(try await deeds(desk, other.id).first?.state == .declined)
    }

    @Test("一样的又备了一回：只留新的那颗按钮；后台重开，等着点的还在，做到一半的照实说") func keeps() async throws {
        let model = Desk.Listener("甲"), desk = try await desk(model)
        model.plays(#"{"do":[{"act":"清空废纸篓","source":"X"}]}"#, "备好了。", #"{"do":[{"act":"清空废纸篓","source":"X"}]}"#, "备好了。")
        let old = try await desk.say("清空废纸篓"), new = try await desk.say("清空啊")
        #expect(try await deeds(desk, old.id).map(\.state) == [.declined])
        #expect(new.deeds?.map(\.state) == [.waiting])
        try desk.agent.sql("UPDATE assistant_deeds SET state = 'doing' WHERE line_id = \(old.id)")
        desk.agent.stop(keepLibrary: true)
        let later = try await Desk.start(model, library: desk.agent.library)
        defer { later.agent.stop() }
        #expect(try await deeds(later, new.id).map(\.state) == [.waiting])
        let lost = try #require(try await deeds(later, old.id).first)
        #expect(lost.state == .failed && lost.problem?.contains("不确定") == true)
        #expect(try await picked(later, try #require(new.deeds?.first).id, "run") == 200)
        #expect(try await deeds(later, new.id).map(\.state) == [.done])
    }

    /// 写错的：回话里说清差在哪
    static let wrong: [(String, String)] = [
        (#"{"act":"洗碗"}"#, "没有「洗碗」"), (#"{"act":"改外观","color":"红"}"#, "没有 color"), (#"{"act":"改外观","paper":"黑"}"#, "只能写：白、米灰、淡蓝"),
        (#"{"act":"改外观"}"#, "没有写要改什么"), (#"{"act":"导出","ids":["x/9701"]}"#, "format 要写"), (#"{"act":"导出","ids":["x/404"],"format":"HTML"}"#, "没有这几条：x/404"),
        (#"{"act":"置顶作者","source":"X","author":"查无此人","pinned":true}"#, "没有「查无此人」"), (#"{"act":"分类排前后","category":"烹饪"}"#, "没有「烹饪」这个分类"),
        (#"{"act":"改图片质量","image_quality":300}"#, "70～95"), (#"{"act":"选模型","feature":"翻译","model":"没接过的"}"#, "没有「没接过的」"),
        (#"{"act":"清空废纸篓","source":"微博"}"#, "source 只能写"), (#"{"act":"导入排版样式","path":"/没有这个文件.md"}"#, "没有做成"),
    ]

    @Test("写错了：说清差在哪、该怎么写", arguments: wrong) func tellsWrong(order: String, why: String) async throws {
        let desk = try await desk(), by = try await by(desk)
        defer { desk.agent.stop() }
        let told = try await act(desk, order, by)
        #expect(told.hasPrefix("没有做") && told.contains(why), "\(told)")
        #expect(try await deeds(desk, by.line).allSatisfy { $0.state == .failed })
    }

    @Test("标了不给看的：点名点不到，照条件挑不进来，列出来的里面也没有") func hides() async throws {
        let desk = try await desk(), by = try await by(desk)
        defer { desk.agent.stop() }
        try desk.agent.sql("UPDATE items SET withheld = 1 WHERE id = 1")
        #expect(try await act(desk, #"{"act":"图片视频下好没有","ids":["x/9701"]}"#, by).contains("没有这几条"))
        let door = hands(desk).door, filled = try await DeedReader(library: desk.agent.agent.library, door: door)
            .fill(try #require(Deeds.named("导出")), .object(["ids": .object(["source": .string("X")]), "format": .string("HTML")]))
        #expect(!filled.ids().isEmpty && !filled.ids().contains(1))
        // 他只标注了几处、没写别的话的，别的都不替他点
        var only = by
        only.only = true
        #expect(try await act(desk, #"{"act":"改图片质量","image_quality":80}"#, only).contains("只改那几处"))
    }

    @Test("认单子：问怎么写、替他点、带他去；提示词里写着 {\"act\" 的不算") func reads() {
        #expect(AssistantOrder(#"{"do":[{"how":"备份"},{"act":"看备份"},{"go":"x/9","in":"浏览器"}]}"#)
            == .order([.how("备份"), .act(.object(["act": .string("看备份")])), .go("x/9", .browser)]))
        #expect(AssistantOrder(#"{"act":"看备份"}"#) == .order([.act(.object(["act": .string("看备份")]))]))
        let prompt = #"{"act":"Linux Terminal","prompt":"I want you to act as a linux terminal"}"#
        #expect(AssistantOrder(prompt) == .answer(prompt))
        guard case .broken = AssistantOrder(#"{"do":[{"act":""}]}"#) else { return #expect(Bool(false), "没写做哪一样") }
        for group in Deeds.groups { #expect(group.deeds.allSatisfy { Deeds.how(group.name).contains("\"act\":\"\($0.name)\"") }) }
        #expect(Deeds.how("封面").contains("重做封面") && Deeds.how("养鱼").contains("有这几类"))
    }

    private struct Page: Decodable { let say: String, title: String, going: AssistantAPI.Going }

    @Test("去哪一页：名单上每一页都认得，设置有几页就写着几页") func goes() async throws {
        let desk = try await desk(), library = desk.agent.agent.library
        defer { desk.agent.stop() }
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Samples/AssistantPages.json")
        let pages = try WindowAPI.decoder.decode([Page].self, from: Data(contentsOf: file))
        for page in pages {
            let (title, going) = try await library.going(to: page.say, .here)
            #expect(title == page.title && going == page.going, "\(page.say)")
        }
        #expect(DeedPages.settings.allSatisfy { tab in pages.contains { $0.going.page == ["设置", tab] } })
        #expect(DeedPages.others.allSatisfy { one in pages.contains { $0.say == one.name } })
        let item = try await library.going(to: "x/9701", .finder)
        #expect(item.going.ref?.id == 1 && item.going.how == .finder && item.title.hasPrefix("在访达中显示《"))
        for wrong in ["设置/厨房", "厨房", "X/归档", "x/404", ""] {
            await #expect(throws: Rejection.self) { try await library.going(to: wrong, .here) }
        }
    }

    @Test("带他去：记成一行，不算改过东西") func leads() async throws {
        let model = Desk.Listener("甲"), desk = try await desk(model)
        defer { desk.agent.stop() }
        model.plays(#"{"do":[{"go":"设置/备份"}]}"#, "到了，密码填在第一格。")
        let line = try await desk.say("我要改备份密码"), deed = try #require(line.deeds?.first)
        #expect(deed.title == "设置 › 备份" && deed.state == .done && deed.undoable == nil && deed.going?.page == ["设置", "备份"])
        #expect(line.answer == "到了，密码填在第一格。" && model.asked.count == 2)
    }
}
