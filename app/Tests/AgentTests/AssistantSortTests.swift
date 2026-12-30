import Foundation
import Shared
import Testing
@testable import Agent

/// 归一遍类（助手第 07 张）：模型是假的，照写好的一行行回；挑哪些、认它的回话、放进去、建新分类、最后怎么说都是真走一遍。内容全是编的。
/// 防：漏掉几条不说、随手建一堆只有一条的分类、放好的又被挪走、停下以后前面的白做。
@Suite struct AssistantSortTests {
    typealias Desk = AssistantDesk
    typealias API = AssistantAPI

    private static let texts = ["江边骑车一镜到底", "拍夜景的三脚架怎么选", "帐篷防潮垫怎么挑", "营地选址看风向", "炉头用气罐还是酒精", "哈哈哈", "海报留白的三个办法"]
    private static let order = #"{"do":[{"tidy":["没分类的","放错的"]}]}"#

    /// 影像 1、设计 2；第 7 条放在影像里（放错了），第 8 条放在设计里（对的）
    private func desk(_ model: Desk.Listener, trip: Int = 24) async throws -> Desk {
        var limits = Assistant.Limits()
        (limits.sorting, limits.pause) = (trip, .zero)
        let desk = try await Desk.start(model, limits: limits), library = desk.agent.agent.library
        for (index, text) in (Self.texts + ["字体怎么配"]).enumerated() {
            _ = try await KnowledgeLibraryTests.keep(library, "980\(index + 1)", text)
            desk.clock.advance(seconds: 60)
        }
        for name in ["影像", "设计"] { _ = try await library.createCategory(name) }
        for (item, category) in [(7, 1), (8, 2)] as [(Int64, Int64)] { _ = try await library.file(.init(ids: [item], category: category, add: true)) }
        desk.clock.advance(hours: 1)
        return desk
    }

    /// 照题目里写的字回：哪一条放哪
    private static func reply(_ given: String, _ rules: [(String, String)]) -> String {
        given.matches(of: /【(\d+)】[^\n]*\n([^\n]+)/).compactMap { match in
            rules.first { $0.0.isEmpty || match.2.contains($0.0) }.map { "\(match.1)｜\($0.1)" }
        }.joined(separator: "\n")
    }

    private static let rules = [("骑车", "影像｜一段骑行录像"), ("三脚架", "影像+设计｜拍照器材"), ("帐篷", "新：露营｜帐篷配件"), ("营地", "新：露营｜选营地"),
                                ("炉头", "新：户外炉具｜炉子"), ("哈哈", "？"), ("海报", "设计｜讲排版"), ("字体", "对")]

    @Test("没分类的归好、放错的改过来、凑够三条才建新分类、拿不准的不动；整批撤了和原来一模一样")
    func sorts() async throws {
        let model = Desk.Listener("甲"), desk = try await desk(model)
        defer { desk.agent.stop() }
        let before = try AssistantEditTests.state(desk)
        model.answer = { given in
            if given.contains("露营（2 条）") { return .success("露营｜设计｜帐篷、营地、炉具｜露营+户外炉具") }
            return .success(given.contains("一共 8 条") ? Self.reply(given, Self.rules) : Self.order)
        }
        let line = try await desk.say("把没分类的归一下，再看看有没有放错的")
        #expect(line.state == .done && line.answer == """
            没分类的 6 条，放好了 2 条；新建了「露营」，放了 3 条；1 条拿不准，没有动。
            分好的 2 条里，1 条放错了，已经改过来，原来是你自己放的。
            """, "\(line)")
        let batch = try await AssistantEditTests.batch(desk)
        #expect(batch.kind == .sort && batch.state == .done && batch.total == 8 && batch.seen == 8 && batch.unsorted == 6, "\(batch)")
        #expect(batch.counts == [.init(category: 1, count: 1), .init(category: 2, count: 1)])
        #expect(batch.rows.first { $0.item == 2 }?.to.map(\.name) == ["影像", "设计"] && batch.rows.first { $0.item == 1 }?.why == "一段骑行录像")
        let wrong = try #require(batch.rows.first { $0.item == 7 })
        #expect(wrong.from.map(\.name) == ["影像"] && wrong.to.map(\.name) == ["设计"] && wrong.mine == true && wrong.why == "讲排版", "\(wrong)")
        #expect(batch.rows.first { $0.kind == .made }?.place == .init(id: 3, name: "露营", up: "设计"))
        #expect(batch.rows.first { $0.item == 6 }?.state == .unsure)
        #expect(batch.rows.contains { $0.item == 8 } == false, "放对了的不列")
        #expect(try desk.agent.rows("SELECT DISTINCT model FROM ai_filings").map { $0[0].text } == ["甲"], "是它挑的，用户还能一处处认")
        #expect(line.edit?.done == 7 && line.edit?.unsure == 1)

        desk.clock.advance(hours: 1)
        #expect(try await desk.post(API.undo, ["id": .int(line.id)]).status == 200)
        #expect(try AssistantEditTests.state(desk) == before)
    }

    @Test("一趟几条，前面几趟起的名字告诉后面；漏回的再问一回，还漏的算拿不准；不给看的不交")
    func trips() async throws {
        let model = Desk.Listener("甲"), desk = try await desk(model, trip: 3)
        defer { desk.agent.stop() }
        _ = try await desk.agent.agent.library.mark(.init(ids: [1], withheld: true))
        model.answer = { given in
            if given.contains("最后把它们") || given.contains("（") && given.contains("条）：") { return .success("") }
            return .success(given.contains("条，回") ? Self.reply(given, Self.rules.filter { $0.0 != "哈哈" }) : #"{"do":[{"tidy":"没分类的"}]}"#)
        }
        let line = try await desk.say("把没分类的归一下")
        let trips = model.asked.filter { $0.last?.content.contains("条，回") == true }
        #expect(trips.map { $0.last?.content.contains("一共 3 条") } == [true, false, false], "3 条、2 条，漏的 1 条再问一回：\(trips.map { $0.last?.content ?? "" })")
        #expect(trips.allSatisfy { !($0.last?.content.contains("江边骑车") ?? true) }, "防：不给看的交出去了")
        #expect(trips[0][0].content.contains("这一回新起的名字") == false && trips[1][0].content.contains("这一回新起的名字：户外炉具"), "\(trips[1][0].content)")
        #expect(trips[0][0].content.contains("他说的：「把没分类的归一下」"))
        let rows = try await AssistantEditTests.batch(desk).rows
        #expect(rows.filter { $0.state == .unsure }.compactMap(\.item).sorted() == [3, 4, 5, 6], "没建成的那几条也算拿不准：\(rows)")
        #expect(line.answer == "没分类的 5 条，放好了 1 条；4 条拿不准，没有动。", "\(line.answer)")
        #expect(try await desk.agent.agent.library.categories().categories.count == 2)
    }

    @Test("中途停下、没问通：放好的照样算数、撤得回去；正在归的时候不能撤")
    func stops() async throws {
        let model = Desk.Listener("甲"), desk = try await desk(model, trip: 2)
        defer { desk.agent.stop() }
        model.answer = { given in .success(given.contains("条，回") ? Self.reply(given, [("海报", "设计"), ("哈哈", "影像｜笑话"), ("炉头", "设计｜炉子")]) : Self.order) }
        model.writes = { $0.contains("帐篷") && $0.contains("条，回") ? "1｜" : nil }
        let line = try await desk.begin("把没分类的归一下")
        let doing = try await desk.until(line.id) { $0.doing?.seen == 2 }.doing
        #expect(doing?.kind == .sort && doing?.total == 8 && doing?.edit == 1, "\(String(describing: doing))")
        #expect(try await desk.post(EditAPI.undo, ["batch": .int(1)]).status == 409)
        #expect(try await desk.post(API.stop).status == 200)
        let stopped = try await desk.line(line.id)
        #expect(stopped.state == .stopped && stopped.undo == .can && stopped.edit?.done == 2, "\(stopped)")
        #expect(stopped.answer.hasPrefix("看了 2 条，还有 6 条没有看。"), "\(stopped.answer)")
        #expect(try await AssistantEditTests.batch(desk).state == .stopped)
        #expect(try await AssistantEditTests.turn(desk, EditAPI.undo).kept.isEmpty)

        model.writes = { _ in nil }
        model.answer = { given in given.contains("条，回") ? .failure(.init(message: "余额不足")) : .success(Self.order) }
        let failed = try await desk.say("再来")
        #expect(failed.state == .failed && failed.problem == "余额不足" && failed.undo == nil && failed.edit == nil, "一处都没改：\(failed)")
    }

    @Test("拿不准的点一下放哪：放进去、换一类、又不放；看的那会儿用户自己放好了的不动")
    func picks() async throws {
        let model = Desk.Listener("甲"), desk = try await desk(model), library = desk.agent.agent.library
        defer { desk.agent.stop() }
        model.answer = { given in .success(given.contains("条，回") ? Self.reply(given, [("", "？设计")]) : #"{"do":[{"tidy":"没分类的"}]}"#) }
        try await desk.say("把没分类的归一下")
        let row = try #require(try await AssistantEditTests.batch(desk).rows.first { $0.item == 3 })
        #expect(row.state == .unsure && row.options.map(\.name) == ["设计"], "\(row)")
        func pick(_ category: Int64?) async throws -> EditAPI.Row? {
            var body: [String: JSONValue] = ["row": .int(row.id)]
            body["category"] = category.map { .int($0) }
            return try Desk.read(try await desk.post(EditAPI.pick, body), EditAPI.Done.self).batch.rows.first { $0.id == row.id }
        }
        func homes() throws -> [Int64?] { try desk.agent.rows("SELECT category_id FROM item_categories WHERE item_id = 3").map { $0[0].integer } }
        #expect(try await pick(2)?.state == .done)
        #expect(try homes() == [2])
        #expect(try await pick(1)?.options.map(\.name) == ["设计", "影像"], "没列出来的也能放")
        #expect(try homes() == [1])
        #expect(try await pick(nil)?.state == .unsure)
        #expect(try homes().isEmpty)

        _ = try await library.file(.init(ids: [4], category: 1, add: true))
        let stale = SortScript.Item(id: 4, facts: "", text: "营地选址看风向"), batch = try await AssistantEditTests.batch(desk)
        try await library.sorted([(stale, .init(verdict: .place([2])))], seen: 1, in: batch.id, by: "甲")
        #expect(try desk.agent.rows("SELECT category_id FROM item_categories WHERE item_id = 4").map { $0[0].integer } == [1], "防：把用户刚放好的挪走")
    }

    @Test("回话怎么认：编号的括号、竖线全角半角、多出来的字都认；名字写错的那一行不算")
    func reads() throws {
        let names = CategoryNames([.init(id: 1, name: "AI", initials: "ai"), .init(id: 2, name: "教程", initials: "jc", parent: 1),
                                   .init(id: 3, name: "UI/UX", initials: "ui"), .init(id: 4, name: "C++", initials: "c")])
        let script = SortScript(names: names, source: nil, counts: [2: 7], said: "归一下", ask: nil)
        let items = (0..<9).map { SortScript.Item(id: $0, facts: "", text: "字", homes: $0 == 8 ? [2] : []) }
        let read = script.read("""
            好的，下面是结果：
            1｜AI › 教程｜教怎么写提示词
            【2】| ai/教程 | 同上
            3. UI/UX｜界面
            4｜没有的类｜随便
            5｜新：C++｜其实有
            6｜新建：手工｜木工
            7｜？AI+C++
            8｜对
            9｜对
            1｜C++｜第二回说的不算
            """, items)
        #expect(read[0] == .init(verdict: .place([2]), why: "教怎么写提示词"))
        #expect(read[1]?.verdict == .place([2]) && read[2]?.verdict == .place([3]) && read[4]?.verdict == .place([4]))
        #expect(read[3] == nil && read[7] == nil, "没有的类、没分类却说对的，再问一回")
        #expect(read[5]?.verdict == .fresh("手工") && read[6]?.verdict == .unsure([1, 4]) && read[8]?.verdict == .right)
        let forgot = script.read("1｜露营｜帐篷\n2｜编织｜毛线\n3｜手工+编织", items, fresh: ["露营"])
        #expect(forgot == [0: .init(verdict: .fresh("露营"), why: "帐篷")], "起过的名字忘了写「新：」照样认：\(forgot)")
        #expect(script.read("2｜编织｜毛线", items, fresh: [], last: true)[1]?.verdict == .fresh("编织"), "第二回还这么写，就是想新起一个")
        #expect(script.rules(["手工"]).contains("- AI › 教程（7 条）"))

        let fresh = script.settled("手工｜AI｜木工、编织｜手工+木作\n教程｜｜｜课程\n空的｜｜｜没起过\n理财｜｜管钱｜", ["手工", "木作", "课程", "理财"])
        #expect(fresh == [.init(name: "手工", under: 1, note: "木工、编织", known: nil, from: ["手工", "木作"]),
                          .init(name: "教程", under: nil, note: nil, known: 2, from: ["课程"]),
                          .init(name: "理财", under: nil, note: "管钱", known: nil, from: ["理财"])], "末一格空着的就是它自己：\(fresh)")
    }
}
