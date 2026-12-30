import Foundation
import Shared
import Synchronization
import Testing
@testable import Agent

/// 指着一批改动里的几处各写一句，照着重做（助手第 07 张）：先叫它归一遍类，再在那一批上标注。模型是假的，照写好的单子回；认是哪几处、就地改、撤这一句都是真走一遍。
/// 防：没标注的也被动了、改完另开一批找不着、撤一下回不到标注以前、撤那一处回不到最早。内容全是编的。
@Suite struct AssistantNoteTests {
    typealias Desk = AssistantDesk
    typealias API = AssistantAPI
    typealias Edits = AssistantEditTests

    private static let rules = [("骑车", "影像｜一段骑行录像"), ("帐篷", "新：露营｜帐篷配件"), ("营地", "新：露营｜选营地"), ("炉头", "新：露营｜炉子"),
                                ("哈哈", "？设计"), ("海报", "设计｜讲排版")]

    private struct Sorted {
        let desk: Desk, model: Desk.Listener
        /// 归类以前、归完以后
        let before: [String], after: [String]
        let row: [Int64: Int64], made: Int64
        /// 那几条收藏各是第几处
        let nth: [Int64: Int]

        /// 照着一句一句回；归类那几问已经问完了
        func plays(_ lines: String...) {
            let left = Mutex(lines[...])
            model.answer = { _ in .success(left.withLock { $0.count > 1 ? $0.removeFirst() : $0.first ?? "" }) }
        }
        func homes(_ item: Int64) throws -> [Int64?] {
            try desk.agent.rows("SELECT category_id FROM item_categories WHERE item_id = \(item) ORDER BY added_at, category_id").map { $0[0].integer }
        }
        func undo(_ line: API.Line) async throws -> TestAgent.Reply { try await desk.post(API.undo, ["id": .int(line.id)]) }
    }

    /// 影像 1、设计 2，归完多一类露营 3：1 归到影像；2、3、4 放进露营；5 拿不准；6 从影像挪到设计。都记在 b1
    private func sorted() async throws -> Sorted {
        let model = Desk.Listener("甲"), desk = try await Desk.start(model), library = desk.agent.agent.library
        for (index, text) in ["江边骑车一镜到底", "帐篷防潮垫怎么挑", "营地选址看风向", "炉头用气罐还是酒精", "哈哈哈", "海报留白的三个办法"].enumerated() {
            _ = try await KnowledgeLibraryTests.keep(library, "990\(index + 1)", text)
            desk.clock.advance(seconds: 60)
        }
        for name in ["影像", "设计"] { _ = try await library.createCategory(name) }
        _ = try await library.file(.init(ids: [6], category: 1, add: true))
        desk.clock.advance(hours: 1)
        let before = try Edits.state(desk)
        model.answer = { given in
            if given.contains("露营（3 条）") { return .success("露营｜｜帐篷、营地、炉具｜露营") }
            guard given.contains("条，回") else { return .success(#"{"do":[{"tidy":["没分类的","放错的"]}]}"#) }
            return .success(given.matches(of: /【(\d+)】[^\n]*\n([^\n]+)/).compactMap { match in
                Self.rules.first { match.2.contains($0.0) }.map { "\(match.1)｜\($0.1)" }
            }.joined(separator: "\n"))
        }
        try await desk.say("把没分类的归一下，再看看有没有放错的")
        desk.clock.advance(hours: 1)
        let rows = try await Edits.batch(desk).rows
        #expect(rows.count == 7, "\(rows)")
        return Sorted(desk: desk, model: model, before: before, after: try Edits.state(desk, times: false),
                      row: Dictionary(uniqueKeysWithValues: rows.compactMap { row in row.item.map { ($0, row.id) } }),
                      made: try #require(rows.first { $0.kind == .made }).id,
                      nth: Dictionary(uniqueKeysWithValues: rows.compactMap(\.item).enumerated().map { ($1, $0 + 1) }))
    }

    @Test("标注三处只动这三处，就地改在那一批里；照单子改完 himind 自己说一声；撤这一句回到标注以前，撤整批回到最早")
    func redoes() async throws {
        let one = try await sorted(), desk = one.desk
        defer { desk.agent.stop() }
        one.plays(#"""
            {"do":[{"change":["x/9901"],"into":"设计","out":"影像","why":"讲的是构图"},{"undo":"b1"},{"change":["x/9905"],"into":"影像"},
            {"change":["x/9903"],"star":true}]}
            """#)
        let asked = one.model.asked.count, notes = [(one.row[1]!, "放设计"), (one.row[2]!, "拿出来"), (one.row[5]!, " 一段搞笑录像 ")]
        let line = try await desk.say("", notes: notes)
        // 「undo」没写是哪几处：只是标注的、还没改的那几处
        #expect(line.state == .done && line.answer == """
            已照标注改好 3 处：
            1. 《江边骑车一镜到底》：放进了「设计」
            2. 《帐篷防潮垫怎么挑》：拿出来了，没有分类
            3. 《哈哈哈》：放进了「影像」
            """, "\(line)")
        #expect(line.notes?.map(\.text) == ["放设计", "拿出来", "一段搞笑录像"])
        #expect(line.notes?.map(\.title) == ["江边骑车一镜到底", "帐篷防潮垫怎么挑", "哈哈哈"])
        #expect(one.model.asked.count == asked + 1, "都改好了不用再问")
        let given = one.model.asked.last?.last?.content ?? ""
        #expect(given.contains("他在 b1 里标注了 3 处") && given.contains("1. 第 \(one.nth[1]!) 处，x/9901《江边骑车一镜到底》：放进影像（一段骑行录像）。他写：「放设计」"), "\(given)")
        #expect(given.contains("（没有另外写话）") && given.contains("# 他标注的几条") && given.contains("｜现在在：影像\n江边骑车一镜到底") && given.contains("- 露营（3 条）"), "\(given)")
        #expect(try one.homes(3) == [3] && desk.agent.rows("SELECT starred FROM items WHERE id = 3")[0][0].integer == 0, "没标注的不动")
        #expect(try one.homes(1) == [2] && one.homes(2).isEmpty && one.homes(5) == [1])
        let list = try Desk.read(try await desk.agent.get(EditAPI.list), EditAPI.List.self).batches
        #expect(list.map(\.id) == [1], "不另开一批：\(list)")
        #expect(line.edit?.id == 1 && line.undo == .can)

        #expect(try await one.undo(line).status == 200)
        #expect(try Edits.state(desk, times: false) == one.after)
        let back = try await Edits.batch(desk).rows
        #expect(back.allSatisfy { $0.note == nil } && back.first { $0.item == 5 }?.state == .unsure && back.first { $0.item == 1 }?.why == "一段骑行录像", "\(back)")
        #expect(try await one.desk.lines().last?.undo == .done)
        #expect(try await Edits.turn(desk, EditAPI.undo).kept.isEmpty)
        #expect(try Edits.state(desk) == one.before)
    }

    @Test("换一类、也放进一类：那一处写着原来在哪、现在在哪、照哪句改的；撤那一处回到最早；同一处再标注一回，还是一处")
    func keepsOneRow() async throws {
        let one = try await sorted(), desk = one.desk
        defer { desk.agent.stop() }
        one.plays(#"{"do":[{"change":["x/9901"],"into":"设计","out":"影像"},{"change":["x/9906"],"into":"影像"}]}"#)
        let line = try await desk.say("", notes: [(one.row[1]!, "放设计"), (one.row[6]!, "影像里也留着")])
        #expect(line.answer == "已照标注改好 2 处：\n1. 《江边骑车一镜到底》：放进了「设计」\n2. 《海报留白的三个办法》：放进了「设计」", "\(line.answer)")
        var rows = try await Edits.batch(desk).rows, first = try #require(rows.first { $0.item == 1 }), second = try #require(rows.first { $0.item == 6 })
        #expect(rows.count == 7 && first.from.isEmpty && first.to.map(\.name) == ["设计"] && first.note == "放设计", "\(first)")
        #expect(second.from.isEmpty && second.to.map(\.name) == ["设计"] && second.note == "影像里也留着", "原来就在影像里，现在多了设计：\(second)")
        #expect(try one.homes(6) == [1, 2])

        one.plays(#"{"do":[{"change":["x/9901"],"into":"露营","out":"设计"}]}"#)
        let again = try await desk.say("", notes: [(first.id, "其实是露营路上拍的")])
        #expect(again.answer == "已照标注改好。《江边骑车一镜到底》：放进了「露营」。", "\(again.answer)")
        rows = try await Edits.batch(desk).rows
        first = try #require(rows.first { $0.item == 1 })
        #expect(rows.count == 7 && first.from.isEmpty && first.to.map(\.name) == ["露营"] && first.note == "其实是露营路上拍的", "\(first)")
        // 前一句的那一处已经又改过了，只撤得了另一处
        #expect(try await one.undo(line).status == 200)
        #expect(try one.homes(1) == [3] && one.homes(6) == [2])
        #expect(try await one.undo(again).status == 200)
        #expect(try one.homes(1) == [2])
        second = try #require(try await Edits.turn(desk, EditAPI.undo, rows: [one.row[1]!, one.row[6]!]).batch.rows.first { $0.item == 6 })
        #expect(try one.homes(1).isEmpty && one.homes(6) == [1] && second.state == .undone, "\(second)")
    }

    @Test("新建的那一类搬空了跟着撤掉，撤这一句又回来；指着新建的说换个名字，再说一回还是那一处")
    func shelves() async throws {
        let one = try await sorted(), desk = one.desk, library = desk.agent.agent.library
        defer { desk.agent.stop() }
        one.plays(#"{"do":[{"change":["x/9902","x/9903","x/9904"],"into":"设计","out":"露营"}]}"#)
        let moved = try await desk.say("", notes: [2, 3, 4].map { (one.row[$0]!, "放设计") })
        #expect(moved.state == .done && moved.answer.hasPrefix("已照标注改好 3 处："), "\(moved)")
        #expect(try await library.categories().categories.map(\.name) == ["影像", "设计"], "防：剩一个空分类")
        #expect(try await one.undo(moved).status == 200)
        #expect(try Edits.state(desk, times: false) == one.after)

        one.plays(#"{"do":[{"category":"露营","rename":"野营"}]}"#)
        let renamed = try await desk.say("", notes: [(one.made, "叫野营")])
        #expect(renamed.answer == "已照标注改好。分类「露营」改名为「野营」。" && renamed.notes?.first?.title == "露营", "\(renamed)")
        one.plays(#"{"do":[{"category":"野营","rename":"营地"}]}"#)
        let last = try await desk.say("", notes: [(one.made, "还是叫营地")]), rows = try await Edits.batch(desk).rows
        #expect(last.answer == "已照标注改好。分类「露营」改名为「营地」。" && rows.filter { $0.kind == .renamed }.map(\.text) == ["营地"], "\(last.answer)、\(rows)")
        #expect(try await library.categories().categories.map(\.name) == ["影像", "设计", "营地"])
        #expect(try await one.undo(last).status == 200)
        #expect(try await library.categories().categories.map(\.name).last == "野营")
        #expect(try await one.undo(renamed).status == 200)
        #expect(try Edits.state(desk, times: false) == one.after)
    }

    @Test("另外还写了话的，别的几条照平常另记一批，撤这一句两边都撤；漏了一处的告诉它再改")
    func alsoSaid() async throws {
        let one = try await sorted(), desk = one.desk
        defer { desk.agent.stop() }
        one.plays(#"{"do":[{"change":["x/9901"],"into":"设计","out":"影像"},{"change":["x/9903"],"star":true}]}"#,
                  #"{"do":[{"undo":"b1","only":["x/9902"]}]}"#, "都改好了。")
        let line = try await desk.say("选营地那条标个星", notes: [(one.row[1]!, "放设计"), (one.row[2]!, "不用归")])
        #expect(line.answer == "都改好了。" && line.edit?.done == 3 && line.edit?.undone == 0, "\(line)")
        let given = one.model.asked.suffix(2).map { $0.last?.content ?? "" }
        #expect(given[0].contains("他标注的还有 1 处没有改：\n- 第 \(one.nth[2]!) 处，x/9902") && !given[1].contains("没有改"), "\(given)")
        #expect(try one.homes(1) == [2] && one.homes(2).isEmpty && desk.agent.rows("SELECT starred FROM items WHERE id = 3")[0][0].integer == 1)
        #expect(try await one.undo(line).status == 200)
        #expect(try Edits.state(desk, times: false) == one.after)
    }

    @Test("改完他自己又动过的撤不回去，直说；拿不准的那一处他又点了别的，不再撤；归一遍类的单子不认")
    func keepsUsersOwn() async throws {
        let one = try await sorted(), desk = one.desk, library = desk.agent.agent.library
        defer { desk.agent.stop() }
        one.plays(#"{"do":[{"tidy":"放错的"}]}"#, #"{"do":[{"change":["x/9901"],"into":"设计","out":"影像"}]}"#)
        let line = try await desk.say("", notes: [(one.row[1]!, "放设计")])
        #expect(one.model.asked.last?.last?.content.contains("只改那几处") == true && line.answer.contains("放进了「设计」"), "\(line)")
        _ = try await library.file(.init(ids: [1], category: 2, add: false))
        #expect(try await one.undo(line).status == 409)

        one.plays(#"{"do":[{"change":["x/9905"],"into":"影像"}]}"#)
        let unsure = try await desk.say("", notes: [(one.row[5]!, "放影像")])
        #expect(try await desk.post(EditAPI.pick, ["row": .int(one.row[5]!), "category": .int(2)]).status == 200)
        #expect(try await desk.line(unsure.id).undo == .done, "他自己换过了，没有可撤的")
        #expect(try one.homes(5) == [2])
        #expect(try await Edits.batch(desk).rows.first { $0.item == 5 }?.note == nil)
    }

    @Test("不给看的、找不到的、不在一批里的、空的都不收，收了什么一处都没动")
    func refuses() async throws {
        let one = try await sorted(), desk = one.desk, library = desk.agent.agent.library
        defer { desk.agent.stop() }
        one.plays(#"{"do":[{"change":["x/9903"],"star":true}]}"#, "好了。")
        try await desk.say("选营地那条标星")
        let other = try #require(try await Edits.batch(desk, 2).rows.first).id
        _ = try await library.mark(.init(ids: [6], withheld: true))
        let before = try await desk.lines().count
        let bad: [([(Int64, String)], Int)] = [([(one.row[6]!, "放影像")], 409), ([(999, "放影像")], 404), ([(one.row[1]!, "放设计"), (other, "去掉")], 400),
                                               ([(one.row[1]!, "  ")], 400), ([(one.row[1]!, "甲"), (one.row[1]!, "乙")], 400), ([], 400)]
        for (notes, status) in bad {
            let reply = try await desk.sent("", notes: notes)
            #expect(reply.status == status, "\(notes)：\(reply)")
        }
        #expect(try await desk.lines().count == before)
        #expect(try await desk.say("还在吗").state == .done, "防：没收成以后再说一句，被当成上一句没答完")
    }
}
