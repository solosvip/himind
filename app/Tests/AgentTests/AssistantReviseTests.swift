import Foundation
import Shared
import Testing
@testable import Agent

/// 改报告里的一段（助手第 06 张）：模型是假的，照写好的回；认是哪一段、核对、换上、撤回去都是真走一遍。内容全是编的。
/// 防：改了不该动的段落、编的话跟着改进来、没改成却把原来那段弄丢了、撤了以后和原来不一样。
@Suite struct AssistantReviseTests {
    typealias Desk = AssistantDesk
    typealias API = AssistantAPI

    private static let deep = "阳台种番茄，土要十五厘米深，浇水三天一回。侧芽长到五厘米就掰掉。"
    private static let daily = "种番茄我从来不掰侧芽，掰了反而少结果。浇水要每天一回。"
    private static let lead = "浇水两种说法都有：一位说三天一回[[x/9701|浇水三天一回]]，一位说每天一回[[x/9702|浇水要每天一回]]。"
    private static let step = "土要 15 厘米深[[x/9701|土要十五厘米深]]。", second = "侧芽长到五厘米就掰掉[[x/9701|侧芽长到五厘米就掰掉]]。"
    private static let draft = """
        \(lead)

        ## 怎么种
        1. \(step)
        2. \(second)

        ## 怎么浇水
        三天一回就够了[[x/9701|浇水三天一回]]，土要 15 厘米深[[x/9701|土要十五厘米深]]才存得住水。

        ## 没弄清的
        一株能结多少个，这几条都没有写。
        """

    /// 两条说法相反的收藏，照它们写好了一份报告
    private func desk(_ model: Desk.Listener) async throws -> Desk {
        let desk = try await Desk.start(model)
        for (id, text) in [("9701", Self.deep), ("9702", Self.daily)] { _ = try await KnowledgeLibraryTests.keep(desk.agent.agent.library, id, text) }
        model.plays(#"{"do":[{"report":"番茄怎么种","use":["x/9701","x/9702"]}]}"#, Self.draft)
        try await desk.say("番茄怎么种")
        return desk
    }

    private func report(_ desk: Desk) async throws -> ReportAPI.Report { try Desk.read(try await desk.agent.get("\(ReportAPI.one)?id=1")) }
    private func body(_ desk: Desk) throws -> String { try desk.agent.rows("SELECT body FROM assistant_reports WHERE id = 1")[0][0].text ?? "" }
    private func place(_ quote: String, _ passage: String? = nil) -> [String: JSONValue] {
        var place: [String: JSONValue] = ["page": .string("助手"), "report": .int(1), "quote": .string(quote)]
        place["passage"] = passage.map { .string($0) }
        return place
    }
    private static let order = #"{"do":[{"revise":"r1","ask":"写细一点"}]}"#

    @Test("改选中的那一段：同样的字别处也有，改的是选中的那处，别的段落一个字不动；编的那句去掉，他自己补充的留着；撤了和原来一模一样")
    func revises() async throws {
        for talks in [false, true] {
            let model = Desk.Listener("甲", talks: talks)
            let desk = try await desk(model), before = try body(desk), was = try await report(desk)
            defer { desk.agent.stop() }
            #expect(was.edits == 0 && was.blocks.count == 7, "\(was.blocks)")
            model.plays(Self.order, """
                ## 怎么浇水
                三天一回就够了[[x/9701|浇水三天一回]]，土要 15 厘米深[[x/9701|土要十五厘米深]]才存得住水。每次浇两升[[x/9701|每次浇两升]]。

                也有人每天浇[[x/9702|浇水要每天一回]]。

                你说的：阳台只有半天太阳，可以少浇一回。
                """, "【1】去掉")
            let line = try await desk.say("这里再细一点，我家阳台只有半天太阳", place("土要 15 厘米深", "三天一回就够了1，土要 15 厘米深1才存得住水。"))
            #expect(line.state == .done && line.answer == "改好了这一段。[[r1]]" && line.undo == .can, "\(line)")
            #expect(line.quote == "土要 15 厘米深", "防：窗口里多出「在报告的这一段里」")
            let page = try await report(desk)
            #expect(page.edits == 1 && page.blocks.map(\.kind) == [.text, .heading, .list, .heading, .text, .text, .text, .heading, .text], "\(page.blocks)")
            #expect(Array(page.blocks[..<4]) == Array(was.blocks[..<4]) && Array(page.blocks[7...]) == Array(was.blocks[5...]), "防：动了别的段落")
            #expect(page.blocks[4...6].map(\.text) == [
                "三天一回就够了[[x/9701|浇水三天一回]]，土要 15 厘米深[[x/9701|土要十五厘米深]]才存得住水。",
                "也有人每天浇[[x/9702|浇水要每天一回]]。", "你说的：阳台只有半天太阳，可以少浇一回。",
            ], "\(page.blocks)")

            let sent = try #require(talks ? model.opened.first { $0.said.contains { $0.contains("要改的那一段") } }?.said.first
                : model.asked.first { $0.last?.content.contains("要改的那一段") == true }?.last?.content)
            #expect(sent.contains("要改的那一段：\n\n三天一回就够了") && sent.contains("他说的：这里再细一点") && sent.contains("也就是：写细一点"), "\(sent)")
            #expect(sent.contains(Self.deep) && sent.contains(Self.daily) && sent.contains(Self.lead), "写它时的原文、整份报告都带着：\(sent)")
            if talks { #expect(model.opened.allSatisfy { !$0.isOpen }, "防：开着的程序没关") }
            let file = desk.agent.library.appending(path: "报告/2026-11-10 番茄怎么种.md")
            #expect(try String(contentsOf: file, encoding: .utf8).contains("也有人每天浇"), "另存的那份跟着改")

            let lines = try Desk.read(try await desk.post(API.undo, ["id": .int(line.id)]), API.Talk.self).lines
            #expect(lines.last?.undo == .done && lines.first?.undo == nil, "\(lines)")
            #expect(try body(desk) == before)
            #expect(try await report(desk).edits == 0)
            #expect(try String(contentsOf: file, encoding: .utf8).contains("也有人每天浇") == false)
            #expect(try await desk.post(API.undo, ["id": .int(line.id)]).status == 200, "再点一下不算出错")
            #expect(try body(desk) == before, "防：点两下多撤一处")
        }
    }

    @Test("选中的只是一步：别的几步不动、不变淡；没写号的也认；换成了表格的，前后几步分开") func revisesOneStep() async throws {
        let model = Desk.Listener("甲")
        let desk = try await desk(model)
        defer { desk.agent.stop() }
        model.writes = { $0.contains("要改的那一段") ? "侧芽" : nil }
        model.plays(Self.order)
        let line = try await desk.begin("再细一点", place("五厘米就掰", "侧芽长到五厘米就掰掉1。"))
        _ = try await desk.until(line.id) { $0.doing?.kind == .revise }
        let list = try await report(desk).blocks[2]
        #expect(list.changing == nil && list.items?.map(\.changing) == [nil, true], "\(list)")
        _ = try await desk.post(API.stop)

        model.writes = { _ in nil }
        // 把别的几步、别的段落也抄了一遍回来：只要这一步
        model.plays(Self.order, """
            1. \(Self.step)
            2. 侧芽长到五厘米就掰掉[[x/9701|侧芽长到五厘米就掰掉]]。也有人从来不掰[[x/9702|从来不掰侧芽]]。
            3. 留着的也能结果，你说的。

            ## 没弄清的
            一株能结多少个，这几条都没有写。
            """)
        try await desk.say("再细一点", place("五厘米就掰", "侧芽长到五厘米就掰掉1。"))
        #expect(try await report(desk).blocks[2].items?.map(\.text) == [Self.step, Self.second + "也有人从来不掰[[x/9702|从来不掰侧芽]]。", "留着的也能结果，你说的。"])
        let sent = try #require(model.asked.last?.last?.content)
        #expect(sent.contains("要改的那一段：\n\n1. \(Self.second)\n\n————") && sent.contains("说的时候选中的字：「五厘米就掰」"), "\(sent)")

        model.plays(Self.order, "| | 掰侧芽 |\n| --- | --- |\n| 甲 | 五厘米就掰[[x/9701|侧芽长到五厘米就掰掉]] |")
        try await desk.say("改成表格", place("也有人从来不掰"))
        #expect(try await report(desk).blocks.map(\.kind) == [.text, .heading, .list, .table, .list, .heading, .text, .heading, .text])
    }

    @Test("没选字的照它抄的开头认；认不出来的叫它先去读；说原文就是这样的不改；不要了的拿掉；都对不上原文的报告不动") func others() async throws {
        let model = Desk.Listener("甲")
        let desk = try await desk(model), before = try body(desk)
        defer { desk.agent.stop() }
        model.plays(#"{"do":[{"revise":"r1","ask":"写细一点"}]}"#, #"{"do":[{"revise":"r1","part":"土要 15 厘米深","ask":"核对"}]}"#,
                    "【不改】那条写的就是十五厘米[[x/9701|土要十五厘米深]]。")
        let kept = try await desk.say("报告第一步那个深度不对吧")
        #expect(kept.answer == "那条写的就是十五厘米[[x/9701|土要十五厘米深]]。[[r1]]" && kept.undo == nil, "\(kept)")
        #expect(model.asked.contains { $0.last?.content.contains("在 r1 里找不到要改的那一段") == true })
        #expect(try body(desk) == before)

        model.plays(Self.order, "每次浇两升[[x/9701|每次浇两升]]。", "【1】还是两升[[x/9701|两升]]。")
        let wrong = try await desk.say("写细一点", place("三天一回就够了"))
        #expect(wrong.state == .failed && wrong.problem?.contains("对不上原文") == true, "\(wrong)")
        #expect(try body(desk) == before)

        let asked = model.asked.count
        model.plays(#"{"do":[{"revise":"r1","drop":true}]}"#)
        let dropped = try await desk.say("这段不要了", place("怎么浇水"))
        #expect(dropped.answer == "已拿掉这一段。[[r1]]" && dropped.undo == .can, "\(dropped)")
        #expect(model.asked.count == asked + 1, "防：不要了的还拿去重写，抄回来一堆别的")
        #expect(try await report(desk).blocks.compactMap(\.text) == [Self.lead, "怎么种", "没弄清的", "一株能结多少个，这几条都没有写。"], "选中的是小标题，下面那一节一起去掉")

        model.plays(Self.order, "【拿掉】")
        #expect(try await desk.say("第一步也别留了", place("土要 15 厘米深")).answer == "已拿掉这一段。[[r1]]")
        #expect(try await report(desk).blocks[2].items?.map(\.text) == [Self.second], "没写 drop 的，重写时说不要了也照拿")

        model.plays(#"{"do":[{"revise":"r9","ask":"写细一点"}]}"#, "没有这一份")
        #expect(try await desk.say("改一下第九份").answer == "没有这一份")
        #expect(model.asked.last?.last?.content.contains("没有 r9 这份报告") == true)
    }

    @Test("写它时用过的收藏后来删了：原来引着它的那句留着，新写的不能再引它；它要照别的写，出处跟着多一条") func keepsOldSentences() async throws {
        let model = Desk.Listener("甲")
        let desk = try await desk(model), library = desk.agent.agent.library
        defer { desk.agent.stop() }
        _ = try await KnowledgeLibraryTests.keep(library, "9703", "番茄浇水看叶子，叶子发蔫了再浇。")
        let gone = try #require(try await report(desk).sources.first { $0.key == "x/9702" }?.id)
        _ = try await library.trash(.init(ids: [gone], trashed: true))
        model.plays(#"{"do":[{"revise":"r1","ask":"加上看叶子的说法","use":["x/9703"]}]}"#,
                    Self.lead + "还有一位看叶子，发蔫了再浇[[x/9703|叶子发蔫了再浇]]。每天浇的那位从来不掰侧芽[[x/9702|从来不掰侧芽]]。", "【1】去掉")
        try await desk.say("加上看叶子的说法", place("浇水两种说法都有"))
        let page = try await report(desk)
        #expect(page.blocks[0].text == Self.lead + "还有一位看叶子，发蔫了再浇[[x/9703|叶子发蔫了再浇]]。", "\(page.blocks[0])")
        #expect(page.sources.map(\.key) == ["x/9701", "x/9702", "x/9703"] && page.sources[1].gone == true, "\(page.sources)")
    }

    @Test("正在改的那几块标着；这时候删不了、撤不了；停下来报告一个字不动") func stops() async throws {
        let model = Desk.Listener("甲")
        let desk = try await desk(model), before = try body(desk)
        defer { desk.agent.stop() }
        model.writes = { $0.contains("要改的那一段") ? "三天一回" : nil }
        model.plays(Self.order)
        let line = try await desk.begin("写细一点", place("才存得住水"))
        let doing = try await desk.until(line.id) { $0.doing?.kind == .revise }
        #expect(doing.doing == .init(kind: .revise, what: "番茄怎么种", report: 1) && doing.answer.isEmpty, "\(doing)")
        #expect(try await report(desk).blocks.map(\.changing) == [nil, nil, nil, nil, true, nil, nil])
        for path in [ReportAPI.remove, ReportAPI.undo] { #expect(try await desk.post(path, ["id": .int(1)]).status == 409, "\(path)") }
        _ = try await desk.post(API.stop)
        let stopped = try await desk.line(line.id), page = try await report(desk)
        #expect(stopped.state == .stopped && stopped.undo == nil, "\(stopped)")
        #expect(page.edits == 0 && page.blocks.allSatisfy { $0.changing == nil }, "\(page.blocks)")
        #expect(try body(desk) == before)
    }

    @Test("改了两处：先改的那句要等后改的撤了才撤得了；一处处撤到没有；另存的那份丢了，问在哪时重写一份；重开后台照样撤得了") func undoesInTurn() async throws {
        let model = Desk.Listener("甲")
        let desk = try await desk(model), before = try body(desk)
        model.plays(Self.order, "三天一回[[x/9701|浇水三天一回]]。")
        let first = try await desk.say("短一点", place("才存得住水"))
        model.plays(Self.order, "一位说三天一回[[x/9701|浇水三天一回]]。")
        let second = try await desk.say("短一点", place("浇水两种说法都有"))
        #expect(try await desk.lines().map(\.undo) == [nil, nil, .can])
        #expect(try await desk.post(API.undo, ["id": .int(first.id)]).status == 409)
        #expect(try await report(desk).edits == 2)
        desk.agent.stop(keepLibrary: true)

        let again = try await Desk.start(model, library: desk.agent.library)
        defer { again.agent.stop() }
        #expect(try await again.post(API.undo, ["id": .int(second.id)]).status == 200)
        #expect(try await again.lines().map(\.undo) == [nil, .can, .done])
        #expect(try await again.post(ReportAPI.undo, ["id": .int(1)]).status == 200)
        #expect(try body(again) == before)
        #expect(try await again.post(ReportAPI.undo, ["id": .int(1)]).status == 404)

        let found: FilePlace = try Desk.read(try await again.agent.get("\(ReportAPI.place)?id=1"))
        #expect(found.path.hasSuffix("报告/2026-11-10 番茄怎么种.md"), "\(found)")
        try FileManager.default.removeItem(atPath: found.path)
        let rewritten: FilePlace = try Desk.read(try await again.agent.get("\(ReportAPI.place)?id=1"))
        #expect(rewritten == found && FileManager.default.fileExists(atPath: found.path))
        #expect(try await again.agent.get("\(ReportAPI.place)?id=7").status == 404)
    }

    @Test("选中的字认得出是哪一段：夹着出处的号、跨了几段、只有小标题、一步步里的一步、太长掐了中间的；认不出来的是 nil") func finds() {
        let text = ReportText(Self.draft)
        func part(_ words: String, _ within: String? = nil) -> ReportText.Part? { text.part(saying: words, within: within) }
        #expect(part("一位说三天一回1，一位说每天一回2") == .init(blocks: 0..<1))
        #expect(part("怎么种\n1\n土要 15 厘米深1。") == .init(blocks: 1..<3))
        #expect(part("怎么种") == .init(blocks: 1..<3) && part("没弄清的") == .init(blocks: 5..<7))
        #expect(part("侧芽长到五厘米") == .init(blocks: 2..<3, items: 1..<2) && part("厘米深1。\n2\n侧芽") == .init(blocks: 2..<3), "几步都选上了，算整串")
        #expect(part("三天一回", "浇水两种说法都有") == .init(blocks: 0..<1) && part("三天一回", "三天一回就够了1，土要") == .init(blocks: 4..<5))
        // 模型抄的（没有 within）：先认小标题，再认一段的开头，别认到前面顺口提到的那几个字
        #expect(part("三天一回") == .init(blocks: 4..<5) && part("## 怎么种") == .init(blocks: 1..<3) && part("没弄清的那一节") == .init(blocks: 5..<7))
        #expect(part("没弄清") == .init(blocks: 5..<7) && part("怎么种", "没有这样开头的") == .init(blocks: 1..<3))
        let all = AssistantCites.bare(text.markdown), note = PickedWords.note(String(repeating: "中间很长。", count: 120))
        #expect(part(all.prefix(40) + "……" + all.suffix(20)) == .init(blocks: 0..<7))
        #expect(note.count < 520 && note.contains("……") && PickedWords.read(in: note)?.hasPrefix("中间很长。") == true)
        #expect(part("没有写过的话") == nil && part("，。") == nil)
    }
}
