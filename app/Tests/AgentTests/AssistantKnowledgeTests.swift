import Foundation
import Shared
import Testing
@testable import Agent

/// 助手替用户改知识库（助手第 08 张）：模型是假的，照写好的单子回；认编号、核对原话、改、撤都是真走一遍。内容全是编的。
/// 防：凭的原话对不上也改了、编的数写进知识库、撤了和原来不一样、把他后来自己改的盖掉、改到不给看的那几条。
@Suite struct AssistantKnowledgeTests {
    typealias Desk = AssistantDesk
    typealias E = AssistantEditTests
    typealias S = StudyTests

    struct Scene {
        let desk: Desk, model: Desk.Listener
        /// 「手冲咖啡」这一页，和它的三句：水温（页上写短句）、粗细、滤纸
        let page: String, warm: String, finer: String, paper: String
        var library: Library { desk.agent.agent.library }

        func topic(_ id: String? = nil) async throws -> Knowledge.Topic { try await library.knowledgeTopic(id ?? page) }
        func claim(_ id: String) async throws -> Knowledge.Claim? { try await topic().claims.first { $0.id == id } }
        func snapshot() async throws -> Set<String> { try await KnowledgeTreeTests.snapshot(library) }
        /// 写着编号的地方换成真的编号
        func filled(_ order: String) -> String {
            [("<页>", page), ("<水温>", warm), ("<粗细>", finer), ("<滤纸>", paper)].reduce(order) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
        }
        /// 模型交一张单子，再答一句。只是读的，别让它答「改好了」：没改却这么说，会被多问一回
        @discardableResult
        func ask(_ order: String, _ said: String = "改一下", at claim: String? = nil, answer: String = "改好了。") async throws -> AssistantAPI.Line {
            model.plays(#"{"do":[\#(filled(order))]}"#, answer)
            var place: [String: JSONValue] = ["page": .string("手冲咖啡"), "topic": .string(page)]
            place["claim"] = claim.map(JSONValue.string)
            return try await desk.say(said, place)
        }
        var given: String { model.asked.last?.last?.content ?? "" }
    }

    /// 一页「手冲咖啡」：两条收藏长出来的三句，和用户自己写的一段；旁边另有「滤纸」一页、「器具」一个分支
    static func scene() async throws -> Scene {
        let model = Desk.Listener("甲"), desk = try await Desk.start(model), library = desk.agent.agent.library
        let page = try await S.write(library, "9801", [S.warm, S.finer])
        desk.clock.advance(hours: 1)
        try await S.write(library, "9802", [S.paper])
        let claims = try await library.knowledgeTopic(page).claims
        func id(_ text: String) throws -> String { try #require(claims.first { $0.text == text }).id }
        let trunk = try #require(try await library.withKnowledge { try $0.shape.trunks().first?.id }), finer = try id(S.finer.says)
        for (kind, name) in [(Knowledge.Change.Making.topic, "滤纸"), (.branch, "器具")] {
            _ = try await KnowledgeTreeTests.change(library, .init(op: .create, to: trunk, kind: kind, name: name))
        }
        _ = try await KnowledgeTreeTests.change(library, .init(op: .create, to: page, text: "滴得太快就磨细一格[^\(finer)]，再不行换豆子。", kind: .paragraph))
        desk.clock.advance(hours: 1)
        return .init(desk: desk, model: model, page: page, warm: try id(S.warm.says), finer: finer, paper: try id(S.paper.says))
    }

    /// 每一种改动、告诉助手改了什么、窗口上那一处是哪一种
    static let orders: [(order: String, told: String, kind: EditAPI.Row.Kind)] = [
        (#"{"claim":"<粗细>","text":"滴得太快的磨细一格","quote":{"from":"x/9801","said":"两分钟就滴完的磨细一格"}}"#,
         "知识库「手冲咖啡」里的一句改成「滴得太快的磨细一格」，原来是「两分钟就滴完的磨细一格」", .worded),
        (#"{"claim":"<水温>","text":"92 度就不酸","quote":"[[x/9801|手冲水温提到92度就不酸了]]"}"#, "改成「92 度就不酸」，原来是「92 度，不酸」", .worded),
        (#"{"claim":"<粗细>","mark":"有误","why":"新的几条都不这么说"}"#, "标成有误，原来是单一来源", .marked),
        (#"{"claim":"<滤纸>","to":"滤纸"}"#, "挪到「滤纸」", .moved),
        (#"{"claim":"<滤纸>","remove":true}"#, "里拿掉了「滤纸先用热水冲一遍」", .removed),
        (#"{"topic":"<页>","rename":"手冲"}"#, "知识库「手冲咖啡」改名为「手冲」", .renamed),
        (#"{"topic":"手冲咖啡","line":"慢慢冲的咖啡"}"#, "的简介改成「慢慢冲的咖啡」", .noted),
        (#"{"topic":"<页>","under":"咖啡 › 器具"}"#, "知识库「手冲咖啡」挪到「咖啡 › 器具」", .moved),
        (#"{"topic":"滤纸","merge":"<页>"}"#, "知识库「滤纸」并进「手冲咖啡」", .merged),
        (#"{"topic":"<页>","star":true}"#, "知识库「手冲咖啡」标了星", .starred),
        (#"{"topic":"<页>","remove":true}"#, "删掉了知识库「手冲咖啡」这一页", .removed),
        (#"{"topic":"冷萃","new":true,"under":"器具"}"#, "新开了知识库「冷萃」这一页，放在「咖啡 › 器具」", .made),
        (#"{"topic":"<页>","was":"滴得太快就磨细一格〔单一来源，说法 2〕","text":"滴得太快先磨细一格"}"#, "「滴得太快就磨细一格」改成「滴得太快先磨细一格」", .worded),
    ]

    @Test("每一种改动：改完看得见，撤了和原来一模一样，再改一次又是改完的样子，再撤又是原来的样子；树没断", arguments: orders.indices)
    func undoes(_ index: Int) async throws {
        let one = Self.orders[index], scene = try await Self.scene(), desk = scene.desk
        defer { desk.agent.stop() }
        let before = try await scene.snapshot(), line = try await scene.ask(one.order)
        #expect(line.state == .done && line.answer == "改好了。" && line.undo == .can && line.edit?.done == 1, "\(line)\n\(scene.given)")
        #expect(scene.given.contains("记作 b1") && scene.given.contains(one.told), "改了什么要告诉它：\(scene.given)")
        let row = try #require(try await E.batch(desk).rows.first), after = try await scene.snapshot()
        #expect(row.kind == one.kind && row.state == .done && row.item == nil && row.known != nil, "\(row)")
        #expect((row.known?.passage != nil) == one.order.contains(#""was":"#), "换几个字的，窗口要知道是哪一段：\(row)")
        #expect(after != before)

        desk.clock.advance(hours: 5)
        let lines = try Desk.read(try await desk.post(AssistantAPI.undo, ["id": .int(line.id)]), AssistantAPI.Talk.self).lines
        #expect(lines.last?.undo == .done && lines.last?.edit?.done == 0, "\(lines)")
        #expect(try await scene.snapshot() == before)
        let again = try await E.turn(desk, EditAPI.redo)
        #expect(again.kept.isEmpty && again.batch.rows.allSatisfy { $0.state == .done }, "\(again)")
        #expect(try await scene.snapshot() == after)
        #expect(try await E.turn(desk, EditAPI.undo).kept.isEmpty)
        #expect(try await scene.snapshot() == before)
        #expect(try await KnowledgeTreeTests.broken(scene.library) == [])
    }

    @Test("改在他正开着的那一页上的，拿掉一句、改了两三句，窗口都留在那一页；在别处说的、改得多的去看那一批；答话里的编号换成名字")
    func staysOnPage() async throws {
        let scene = try await Self.scene(), desk = scene.desk
        defer { desk.agent.stop() }
        var line = try await scene.ask(#"{"claim":"<滤纸>","remove":true}"#, "滤纸那句删掉", answer: "删好了，记作「b1」。")
        #expect(line.edit?.at == .init(topic: scene.page), "\(line)")
        #expect(line.answer == "删好了，记作《\(line.edit?.title ?? "")》。", "\(line.answer)")
        let merged = #"{"claim":"<滤纸>","remove":true},{"claim":"<粗细>","text":"滴得太快的磨细一格","quote":"[[x/9801|两分钟就滴完的磨细一格]]"}"#
        #expect(try await desk.post(AssistantAPI.undo, ["id": .int(line.id)]).status == 200)
        line = try await scene.ask(merged, "这两句合成一句")
        #expect(line.edit?.done == 2 && line.edit?.at == .init(topic: scene.page, claim: scene.finer), "先看还在的那一句：\(line)")
        #expect(try await desk.post(AssistantAPI.undo, ["id": .int(line.id)]).status == 200)
        scene.model.plays(#"{"do":[\#(scene.filled(merged))]}"#, "改好了。")
        line = try await desk.say("手冲咖啡那页的两句合成一句", ["page": .string("全部")])
        #expect(line.edit?.done == 2 && line.edit?.at == nil, "没开着那一页的，去看改了哪几处：\(line)")
    }

    @Test("凭的原话在原文里找不到、抄得太短、多出来的数哪儿都没有的，一个字都不改，说清为什么；他自己说过的数算有来处；没写凭哪句的，窗口上看得出来")
    func checksQuotes() async throws {
        let scene = try await Self.scene(), desk = scene.desk
        defer { desk.agent.stop() }
        let before = try await scene.snapshot()
        for (order, why) in [
            (#"{"claim":"<粗细>","text":"磨细两格","quote":{"from":"x/9801","said":"要磨细两格才行"}}"#, "「要磨细两格才行」在 x/9801 的原文里找不到，没有改"),
            (#"{"claim":"<粗细>","text":"磨细","quote":{"from":"x/9801","said":"磨细"}}"#, "抄的原话太短"),
            (#"{"claim":"<粗细>","text":"磨细","quote":{"from":"x/1","said":"两分钟就滴完的"}}"#, "找不到这条收藏"),
            (#"{"claim":"<粗细>","text":"七十秒就滴完的磨细 3 格","quote":{"from":"x/9801","said":"两分钟就滴完的磨细一格"}}"#, "「3 格」在凭的那条收藏里没有"),
            (#"{"topic":"<页>","was":"再不行换豆子","text":"再不行等 45 秒"}"#, "「45 秒」原来那句、用户的话里也没有"),
            (#"{"topic":"<页>","was":"没有这几个字","text":"改"}"#, "里找不到「没有这几个字」"),
        ] {
            let line = try await scene.ask(order)
            #expect(scene.given.contains("没有改成：") && scene.given.contains(why), "\(order)\n\(scene.given)")
            #expect(line.edit == nil && line.undo == nil, "\(line)")
        }
        #expect(try await scene.snapshot() == before)

        try await scene.ask(#"{"claim":"<粗细>","text":"滴不到 100 秒的磨细一格"}"#, "写成不到 100 秒的")
        let row = try #require(try await E.batch(desk).rows.last)
        #expect(row.text == "滴不到 100 秒的磨细一格" && row.quote == nil && row.was == S.finer.says, "他说过的数写得进去：\(scene.given)")
        try await scene.ask(#"{"claim":"<水温>","text":"92 度就不酸","quote":{"from":"x/9801","said":"手冲水温提到92度就不酸了"}}"#)
        let quoted = try #require(try await E.batch(desk, 2).rows.last)
        #expect(quoted.quote?.text == S.warm.says && quoted.quote?.item?.key == "x/9801", "记的是原文里的那一句：\(quoted)")
        let his = #"{"claim":"<滤纸>","text":"滤纸冲 3 遍","quote":{"from":"x/9802","said":"滤纸先用热水冲一遍"}}"#
        try await scene.ask(his, "滤纸要冲 3 遍，我试过")
        let own = try #require(try await E.batch(desk, 3).rows.last)
        #expect(own.text == "滤纸冲 3 遍" && own.quote == nil, "他说的和原文不一样，原文不能写成依据：\(own)")
    }

    @Test("几处里有一处改不成，前面的也不留；用户在「最近更新」里自己退过的算撤了，他后来自己又改过的不撤；重开以后昨天的还撤得了")
    func keepsUsersOwn() async throws {
        let scene = try await Self.scene(), desk = scene.desk
        let before = try await scene.snapshot()
        try await scene.ask(#"{"claim":["<粗细>","s0000000000"],"mark":"有争议"}"#)
        #expect(scene.given.contains("没有 s0000000000 这一句"), "\(scene.given)")
        #expect(try await scene.snapshot() == before)

        let line = try await scene.ask(#"{"claim":["<粗细>","<滤纸>"],"mark":"有争议"},{"topic":"<页>","rename":"手冲"}"#)
        #expect(line.edit?.done == 3 && line.edit?.title == "修改「手冲咖啡」", "\(line)")
        let turn = try #require(try await scene.library.withKnowledge { try $0.recent(offset: 0, limit: 1).rows.first })
        #expect(turn.by == .user && turn.canUndo, "算他自己改的：以后 AI 读到新的不会盖掉")
        try await scene.library.withKnowledge { _ = try $0.undo(turn.id, at: TestAgent.now) }
        #expect(try await E.batch(desk).rows.map(\.state) == [.done, .done, .undone], "他退掉了改名那一处")
        #expect(try await desk.line(line.id).edit?.undone == 1)
        _ = try await KnowledgeTreeTests.change(scene.library, .init(op: .edit, id: scene.finer, field: "mark", text: "confirmed"))
        await desk.agent.agent.assistant.stop()
        desk.agent.stop(keepLibrary: true)

        let next = try await Desk.start(scene.model, library: desk.agent.library)
        defer { next.agent.stop() }
        let done = try await E.turn(next, EditAPI.undo)
        #expect(done.kept == [done.batch.rows[0].id] && done.batch.rows.map(\.state) == [.done, .undone, .undone], "\(done)")
        let page = try await next.agent.agent.library.knowledgeTopic(scene.page)
        #expect(page.claims.first { $0.id == scene.finer }?.mark == .confirmed && page.claims.first { $0.id == scene.paper }?.mark == .single, "\(page.claims)")
    }

    @Test("点着一句说话：头一回就把那句写的什么、凭什么交给它，不先整页读；读一页时每句有编号，页上写短句的、他自己改过的写明；只改一处的，窗口直接去那一句")
    func knowsWhere() async throws {
        let scene = try await Self.scene(), desk = scene.desk
        defer { desk.agent.stop() }
        _ = try await KnowledgeTreeTests.change(scene.library, .init(op: .edit, id: scene.paper, field: "text", text: "滤纸要先冲"))
        var line = try await scene.ask(#"{"claim":"<水温>","text":"92 度就不酸","quote":{"from":"x/9801","said":"手冲水温提到 92 度就不酸了"}}"#, "这里写得不顺", at: scene.warm)
        let first = scene.model.asked[0].last?.content ?? ""
        #expect(first.contains("点着里面这一句 \(scene.warm)：「92 度，不酸」") && first.contains("# 他点着的那一句，在知识库「手冲咖啡」这一页"), "\(first)")
        #expect(first.contains("\(scene.warm)，说法 1〕") && first.contains("原话「\(S.warm.says)」") && first.contains("编号 x/9801"), "\(first)")
        #expect(line.edit?.at == .init(topic: scene.page, claim: scene.warm), "\(line)")
        #expect(try await scene.claim(scene.warm)?.short == "92 度就不酸")

        line = try await scene.ask(#"{"read":"手冲咖啡"}"#, "这一页讲什么", answer: "讲怎么冲。")
        for text in ["〔单一来源，\(scene.warm)，说法 1〕", "（页上写作：92 度就不酸）", "\n2. 〔单一来源，\(scene.finer)〕\(S.finer.says)",
                     "（下面这一段是用户自己写的，没有编号）\n滴得太快就磨细一格〔单一来源，说法 2〕",
                     "，\(scene.paper)，说法 3〕滤纸要先冲（用户改过）"] {
            #expect(scene.given.contains(text), "\(text)\n\(scene.given)")
        }
        #expect(!scene.given.contains("92 度就不酸）（用户改过）"), "助手替他改的不算他自己改的：\(scene.given)")
        #expect(line.edit == nil, "只是读，没有改动：\(line)")
        try await scene.ask(#"{"read":"<粗细>"},{"read":"s0000000000"}"#, "这句凭什么", answer: "凭一条收藏。")
        #expect(scene.given.contains("在知识库「手冲咖啡」这一页") && scene.given.contains("〔单一来源，\(scene.finer)〕\(S.finer.says)"), "照编号读一句：\(scene.given)")
        #expect(scene.given.contains("知识库里没有 s0000000000 这一句"))
        line = try await scene.ask(#"{"claim":"<滤纸>","text":"滤纸先冲","quote":{"from":"x/9802","said":"滤纸先用热水冲一遍"}}"#)
        #expect(try await E.batch(desk, 2).rows.first?.mine == true && scene.given.contains("（原来那样是用户自己改的）"), "\(scene.given)")
        #expect(!ReaderPages.topic(try await scene.topic(), timeZone: .gmt).text.contains(scene.finer), "别的 AI 看到的照旧，没有这些编号")
    }

    @Test("嘴上说改好了、停下来问要不要改，单子却没交的：提一回让它交；说清为什么没动的照原样给他，一句只提一回")
    func catchesUnmade() async throws {
        let scene = try await Self.scene(), desk = scene.desk
        defer { desk.agent.stop() }
        let place: [String: JSONValue] = ["page": .string("手冲咖啡"), "topic": .string(scene.page), "claim": .string(scene.finer)]
        let order = scene.filled(#"{"do":[{"claim":"<粗细>","text":"滴得太快就磨细一格","quote":{"from":"x/9801","said":"两分钟就滴完的磨细一格"}}]}"#)
        for lazy in ["我把这句改短成「滴得太快就磨细一格」。", "要我现在改吗？"] {
            scene.model.plays(lazy, order, "改好了。")
            let line = try await desk.say("写短点", place)
            #expect(line.answer == "改好了。" && line.edit?.done == 1, "\(lazy)：\(line)")
            #expect(try await scene.claim(scene.finer)?.text == "滴得太快就磨细一格")
            _ = try await E.turn(desk, EditAPI.undo, #require(line.edit).id)
        }
        var asked = scene.model.asked.count
        scene.model.plays("这句和原文一样，我没有改。你想改成什么，告诉我。")
        #expect(try await desk.say("这里写的不对", place).answer.hasPrefix("这句和原文一样"))
        #expect(scene.model.asked.count == asked + 1, "说清为什么没动的，不催")
        asked = scene.model.asked.count
        scene.model.plays("已经改成短的了。", "已经改成短的了。")
        #expect(try await desk.say("写短点", place).edit == nil && scene.model.asked.count == asked + 2, "只提一回，不来回绕")
    }

    @Test("来源里有设为不给其他 AI 看的：点名改也不改，和没有一样；整页只剩它撑着的，读不到也改不了")
    func respectsWithheld() async throws {
        let scene = try await Self.scene(), desk = scene.desk
        defer { desk.agent.stop() }
        let hidden = try #require(try await scene.library.extractItem("x/9802"))
        _ = try await scene.library.mark(.init(ids: [hidden], withheld: true))
        let before = try await scene.snapshot()
        for (order, why) in [(#"{"claim":"<滤纸>","mark":"有误"}"#, "知识库里没有 \(scene.paper) 这一句"),
                             (#"{"claim":"<粗细>","text":"磨细一格","quote":{"from":"x/9802","said":"滤纸先用热水冲一遍"}}"#, "找不到这条收藏")] {
            try await scene.ask(order)
            #expect(scene.given.contains(why), "\(scene.given)")
        }
        #expect(try await scene.snapshot() == before)
    }

    @Test("指着改过的那一句说不对：接着那一处改，说的还是「最早的 → 现在的」；没标注的别的页不动；撤这一句回到标注以前，再撤那一句回到最早；说撤回来的退掉")
    func reworksNoted() async throws {
        let scene = try await Self.scene(), desk = scene.desk
        defer { desk.agent.stop() }
        let before = try await scene.snapshot()
        let first = try await scene.ask(#"{"claim":"<粗细>","text":"滴得太快的磨细一格","quote":{"from":"x/9801","said":"两分钟就滴完的磨细一格"}}"#)
        let once = try await scene.snapshot(), row = try #require(try await E.batch(desk).rows.first).id

        let finer = #"{"claim":"<粗细>","text":"太快滴完的磨细","quote":{"from":"x/9801","said":"两分钟就滴完的磨细一格"}}"#
        scene.model.plays(scene.filled(#"{"do":[\#(finer),{"topic":"滤纸","star":true}]}"#))
        let second = try await desk.say("", ["topic": .string(scene.page)], notes: [(row, "还是不顺")])
        let given = scene.model.asked.map { $0.last?.content ?? "" }.first { $0.contains("标注了 1 处") } ?? ""
        #expect(given.contains("# 标注的第 1 处，在知识库「手冲咖啡」这一页") && given.contains("他写：「还是不顺」") && !given.contains("# 现有的分类"), "\(given)")
        #expect(second.answer.contains("已照标注改好") && second.answer.contains("太快滴完的磨细") && second.edit?.at?.claim == scene.finer, "\(second)")
        var rows = try await E.batch(desk).rows
        #expect(rows.count == 1 && rows[0].was == S.finer.says && rows[0].text == "太快滴完的磨细" && rows[0].note == "还是不顺", "\(rows)")
        #expect(try await scene.topic(try #require(try await scene.library.readerPages(named: "滤纸").first).id).starred == false, "没标注的不动")

        _ = try await desk.post(AssistantAPI.undo, ["id": .int(second.id)])
        #expect(try await scene.snapshot() == once)
        rows = try await E.batch(desk).rows
        #expect(rows[0].text == "滴得太快的磨细一格" && rows[0].state == .done && rows[0].note == nil, "\(rows)")
        _ = try await desk.post(AssistantAPI.undo, ["id": .int(first.id)])
        #expect(try await scene.snapshot() == before)
        #expect(try await KnowledgeTreeTests.broken(scene.library) == [])
    }

    @Test("整段的正文换几个字：出处跟着留下；隔着出处、标点写得不一样也认得出；找不到的回 nil")
    func passages() {
        typealias P = PassageEdit
        let whole = "水温先定 92 度[^s1]，太酸[^s2]再磨细。\n\n别的不动。"
        #expect(P.replacing("定 92 度", with: "用 92 度", in: whole) == "水温先用 92 度[^s1]，太酸[^s2]再磨细。\n\n别的不动。")
        #expect(P.replacing("92 度,太酸再磨细", with: "93 度，酸了再磨", in: whole) == "水温先定 93 度，酸了再磨[^s1][^s2]。\n\n别的不动。")
        #expect(P.replacing("，太酸再磨细", with: "", in: whole) == "水温先定 92 度[^s1]。\n\n别的不动。", "不要了的，出处跟着走")
        #expect(P.replacing("别处的字", with: "x", in: whole) == nil)
    }
}
