import Foundation
import Shared
import Testing
@testable import Agent

/// 助手替用户改收藏、改分类（助手第 07 张）：模型是假的，照写好的单子回；认名字、照单子改、记下原来的、撤回去都是真走一遍。内容全是编的。
/// 防：撤了和原来不一样、把用户后来自己改的盖掉、重开以后撤不了、改到不给看的那几条。
@Suite struct AssistantEditTests {
    typealias Desk = AssistantDesk
    typealias API = AssistantAPI

    /// 影像 1、设计 2、AI 3 › 教程 4；1、2 在影像里（1 是 AI 放的），2 也在设计里，3 被用户从设计里拿出来过，4 标了星，5 在教程里，6 在废纸篓里
    static func desk(_ model: Desk.Listener, limits: Assistant.Limits = .init()) async throws -> Desk {
        let desk = try await Desk.start(model, limits: limits), library = desk.agent.agent.library
        for (id, text) in [("1", "江边骑车一镜到底"), ("2", "拍夜景的三脚架怎么选"), ("3", "海报的留白"), ("4", "旧木门改成书桌"), ("5", "教你写提示词"), ("6", "抽奖")] {
            _ = try await KnowledgeLibraryTests.keep(library, "970\(id)", text)
            desk.clock.advance(seconds: 60)
        }
        for name in ["影像", "设计", "AI"] { _ = try await library.createCategory(name) }
        _ = try await library.createCategory("教程", under: 3)
        for (item, category) in [(1, 1), (2, 1), (2, 2), (3, 2), (5, 4)] as [(Int64, Int64)] {
            _ = try await library.file(.init(ids: [item], category: category, add: true))
            desk.clock.advance(hours: 1)
        }
        _ = try await library.file(.init(ids: [3], category: 2, add: false))
        for name in ["想做", "参考"] { _ = try await library.createReason(name) }
        _ = try await library.mark(.init(ids: [4], starred: true))
        _ = try await library.trash(.init(ids: [6], trashed: true))
        try desk.agent.sql("INSERT INTO ai_filings (category_id, item_id, model, filed_at) VALUES (1, 1, '甲', '2026-11-10T01:00:00.000Z')")
        let reasons = try desk.agent.rows("SELECT id, name FROM reasons").reduce(into: [String: Int64]()) { $0[$1[1].text ?? ""] = $1[0].integer }
        try desk.agent.sql("INSERT INTO item_reasons (reason_id, item_id, added_at) VALUES (\(reasons["参考"] ?? 0), 1, '2026-11-10T01:00:00.000Z')")
        desk.clock.advance(hours: 1)
        return desk
    }

    /// 收藏和分类现在的样子：times 是连放进去的时间一起比
    static func state(_ desk: Desk, times: Bool = true) throws -> [String] {
        func at(_ column: String) -> String { times ? column : "\(column) IS NOT NULL" }
        return try ["SELECT id, read_state, starred, \(at("trashed_at")), archived FROM items ORDER BY id",
                    "SELECT ROW_NUMBER() OVER (ORDER BY position, id), id, name, parent_id, note, icon, source, created_at FROM categories ORDER BY 1",
                    "SELECT category_id, item_id, \(at("added_at")) FROM item_categories ORDER BY 1, 2",
                    "SELECT category_id, item_id, model, \(at("filed_at")) FROM ai_filings ORDER BY 1, 2",
                    "SELECT category_id, item_id, \(at("refused_at")) FROM filing_refusals ORDER BY 1, 2",
                    "SELECT reason_id, item_id, \(at("added_at")) FROM item_reasons ORDER BY 1, 2",
                    "SELECT item_id FROM reason_touches ORDER BY 1"].flatMap { query in
            try desk.agent.rows(query).map { query.split(separator: " FROM ")[1].prefix(16) + "：\($0)" }
        }
    }

    static func batch(_ desk: Desk, _ id: Int64 = 1) async throws -> EditAPI.Batch { try Desk.read(try await desk.agent.get("\(EditAPI.one)?id=\(id)")) }
    static func turn(_ desk: Desk, _ path: String, _ batch: Int64 = 1, rows: [Int64]? = nil) async throws -> EditAPI.Done {
        var body: [String: JSONValue] = ["batch": .int(batch)]
        body["rows"] = rows.map { .array($0.map { .int($0) }) }
        return try Desk.read(try await desk.post(path, body))
    }

    /// 每一种改动和它改完以后看得见的一样东西
    static let orders: [(String, String)] = [
        (#"{"change":["x/9701","x/9703"],"into":"设计","out":"影像","why":"讲的是排版"}"#, "影像 → 设计"),
        (#"{"change":["x/9701"],"into":["AI/教程","设计"]}"#, "放进AI › 教程、设计"),
        (#"{"change":["x/9702"],"out":"全部"}"#, "影像、设计 里拿出来"),
        (#"{"change":{"in":"影像"},"star":true,"read":true}"#, "标了星"),
        (#"{"change":["x/9704"],"star":false}"#, "去掉了星"),
        (#"{"change":["x/9702"],"trash":true}"#, "放进废纸篓"),
        (#"{"change":{"trashed":true},"trash":false}"#, "从废纸篓放回来"),
        (#"{"change":["x/9701"],"reason":"想做","unreason":"参考"}"#, "收藏原因记上「想做」"),
        (#"{"category":"露营","new":true,"under":"设计","note":"帐篷和营地"},{"change":["x/9702","x/9703"],"into":"露营"}"#, "新建分类「设计 › 露营」"),
        (#"{"category":"影像","rename":"影视"}"#, "分类「影像」改名为「影视」"),
        (#"{"category":"影像","note":"拍的和剪的"}"#, "的说明改成：拍的和剪的"),
        (#"{"category":"影像","under":"设计"}"#, "分类「影像」挪到「设计」下面"),
        (#"{"category":"AI › 教程","under":""}"#, "分类「教程」挪到最上层"),
        (#"{"category":"影像","merge":"设计"}"#, "分类「影像」并进「设计」，搬过去 1 条"),
        (#"{"category":"AI","merge":"影像"}"#, "分类「AI」并进「影像」，搬过去 1 条"),
        (#"{"category":"AI","remove":true}"#, "删掉分类「AI」"),
        (#"{"category":"AI","remove":true,"children":true}"#, "删掉分类「AI」"),
    ]

    @Test("每一种改动：改完看得见，撤了和原来一模一样，再改一次又是改完的样子，再撤又是原来的样子", arguments: orders.indices)
    func undoes(_ index: Int) async throws {
        let (order, told) = Self.orders[index], model = Desk.Listener("甲")
        let desk = try await Self.desk(model)
        defer { desk.agent.stop() }
        let before = try Self.state(desk)
        model.plays(#"{"do":[\#(order)]}"#, "改好了。")
        let line = try await desk.say("改一下")
        #expect(line.state == .done && line.answer == "改好了。" && line.undo == .can, "\(line)")
        #expect(line.edit?.kind == .change && (line.edit?.done ?? 0) > 0 && line.edit?.state == .done, "\(String(describing: line.edit))")
        let given = model.asked.last?.last?.content ?? ""
        #expect(given.contains("记作 b1") && given.contains(told), "改了哪几处要告诉它：\(given)")
        let after = try Self.state(desk, times: false)
        #expect(try Self.state(desk) != before)

        desk.clock.advance(hours: 5)
        let lines = try Desk.read(try await desk.post(API.undo, ["id": .int(line.id)]), API.Talk.self).lines
        #expect(lines.last?.undo == .done && lines.last?.edit?.done == 0, "\(lines)")
        #expect(try Self.state(desk) == before)
        #expect(try await desk.post(API.undo, ["id": .int(line.id)]).status == 200, "再点一下不算出错")
        #expect(try Self.state(desk) == before)

        let again = try await Self.turn(desk, EditAPI.redo)
        #expect(again.kept.isEmpty && again.batch.rows.allSatisfy { $0.state == .done }, "\(again)")
        #expect(try Self.state(desk, times: false) == after)
        #expect(try await Self.turn(desk, EditAPI.undo).kept.isEmpty)
        #expect(try Self.state(desk) == before)
    }

    @Test("改过的几批：新的在前，写着他说的那一句；要几批给几批，另说一共几批；那句话没有了的不写，一批都没改过的是空的")
    func lists() async throws {
        let model = Desk.Listener("甲"), desk = try await Self.desk(model)
        defer { desk.agent.stop() }
        func list(_ query: String = "") async throws -> EditAPI.List { try Desk.read(try await desk.agent.get(EditAPI.list + query), EditAPI.List.self) }
        #expect(try await list() == .init(batches: [], total: 0))
        for (said, stars) in [("第一条标星", "1"), ("第二条标星", "2"), ("第三条标星", "3")] {
            model.plays(#"{"do":[{"change":["x/970\#(stars)"],"star":true}]}"#, "标好了。")
            try await desk.say(said)
            desk.clock.advance(hours: 1)
        }
        let all = try await list()
        #expect(all.batches.map(\.said) == ["第三条标星", "第二条标星", "第一条标星"] && all.total == 3 && all.batches.map(\.done) == [1, 1, 1], "\(all)")
        #expect(try await list("?limit=2") == .init(batches: Array(all.batches.prefix(2)), total: 3))
        for bad in ["0", "x", "2001"] { #expect(try await desk.agent.get(EditAPI.list + "?limit=\(bad)").status == 400) }
        try desk.agent.sql("UPDATE assistant_batches SET line_id = NULL WHERE id = 1")
        #expect(try await list().batches.map(\.said) == ["第三条标星", "第二条标星", nil])
    }

    @Test("用户后来自己又动过的那一处不撤，别的照撤；一处都撤不了的直说；重开以后昨天的还撤得了")
    func keepsUsersOwn() async throws {
        let model = Desk.Listener("甲"), desk = try await Self.desk(model)
        model.plays(#"{"do":[{"change":["x/9701","x/9703"],"into":"设计","out":"影像"}]}"#, "好了。")
        let line = try await desk.say("这两条挪到设计")
        _ = try await desk.agent.agent.library.file(.init(ids: [1], category: 3, add: true))
        _ = try await desk.agent.agent.library.file(.init(ids: [1], category: 2, add: false))
        await desk.agent.agent.assistant.stop()
        desk.agent.stop(keepLibrary: true)

        let next = try await Desk.start(model, library: desk.agent.library)
        defer { next.agent.stop() }
        let done = try await Self.turn(next, EditAPI.undo), first = try #require(done.batch.rows.first)
        #expect(done.kept == [first.id] && done.batch.rows.map(\.state) == [.done, .undone], "\(done)")
        #expect(try next.agent.rows("SELECT category_id FROM item_categories WHERE item_id = 1").map { $0[0].integer } == [3], "用户自己放的留着")
        #expect(try next.agent.rows("SELECT category_id FROM item_categories WHERE item_id = 3").isEmpty)
        let refused = try await next.post(API.undo, ["id": .int(line.id)])
        #expect(refused.status == 409 && refused.body["error"] == .string("这几处后来又改过，无法撤销"), "\(refused)")
    }

    @Test("新建的那一类：里面又放了别的就不删；编号后来给了别的分类，不会撤到它头上；一条条撤完，空了的那一类跟着没了，再改一次又回来")
    func madeShelves() async throws {
        let model = Desk.Listener("甲"), desk = try await Self.desk(model), library = desk.agent.agent.library
        defer { desk.agent.stop() }
        model.plays(#"{"do":[{"category":"露营","new":true},{"change":["x/9703","x/9704"],"into":"露营"}]}"#, "好了。")
        #expect(try await desk.say("放进新分类露营").edit?.title == "放进「露营」")
        let rows = try await Self.batch(desk).rows, moved = rows.filter { $0.kind == .filed }.map(\.id)
        #expect(rows.map(\.kind) == [.made, .filed, .filed] && rows[1].to.first?.id == 5 && rows[1].to.first?.name == "露营", "\(rows)")
        _ = try await Self.turn(desk, EditAPI.undo, rows: [moved[0]])
        #expect(try await library.categories().categories.contains { $0.name == "露营" }, "里面还有一条")
        let last = try await Self.turn(desk, EditAPI.undo, rows: [moved[1]])
        #expect(last.batch.rows.allSatisfy { $0.state == .undone }, "防：剩一个空分类")
        #expect(try await library.categories().categories.contains { $0.name == "露营" } == false)

        // 腾出来的编号给了别的分类
        desk.clock.advance(hours: 1)
        #expect(try await library.createCategory("菜谱").value.id == 5)
        #expect(try await Self.turn(desk, EditAPI.redo, rows: [moved[0]]).kept.isEmpty)
        #expect(try desk.agent.rows("SELECT name FROM categories JOIN item_categories ON category_id = id WHERE item_id = 3").map { $0[0].text } == ["露营"])
        _ = try await library.file(.init(ids: [2], category: 6, add: true))
        let left = try await Self.turn(desk, EditAPI.undo)
        #expect(left.kept == [rows[0].id], "\(left)")
        #expect(try desk.agent.rows("SELECT item_id FROM item_categories WHERE category_id = 6").map { $0[0].integer } == [2])
        #expect(try await library.categories().categories.contains { $0.name == "菜谱" })
    }

    @Test("不给其他 AI 看的：列不出来，点名、照条件都改不到它")
    func withheld() async throws {
        let model = Desk.Listener("甲"), desk = try await Self.desk(model)
        defer { desk.agent.stop() }
        _ = try await desk.agent.agent.library.mark(.init(ids: [2], withheld: true))
        model.plays(#"{"do":[{"list":{"in":"影像"}},{"change":["x/9702"],"trash":true},{"change":{"in":"影像"},"star":true}]}"#, "好了。")
        let line = try await desk.say("影像里的都标星")
        let given = model.asked.last?.last?.content ?? ""
        #expect(given.contains("一共 1 条") && !given.contains("三脚架") && given.contains("没有 x/9702"), "\(given)")
        #expect(line.edit?.done == 1)
        #expect(try desk.agent.rows("SELECT id FROM items WHERE starred = 1 OR trashed_at IS NOT NULL ORDER BY id").map { $0[0].integer } == [1, 4, 6])
    }

    @Test("写错了名字的，告诉它现有哪几类、什么都不改；撤回来能只撤第几处；改过的它自己打得开")
    func namesAndNumbers() async throws {
        let model = Desk.Listener("甲"), desk = try await Self.desk(model)
        defer { desk.agent.stop() }
        let before = try Self.state(desk)
        model.plays(#"{"do":[{"change":["x/9701"],"into":"摄影"}]}"#, "没有摄影这个分类。")
        #expect(try await desk.say("放进摄影").edit == nil)
        let told = model.asked.last?.last?.content ?? ""
        #expect(told.contains("没有「摄影」这个分类") && told.contains("- AI › 教程") && told.contains("- 影像"), "\(told)")
        #expect(try Self.state(desk) == before)

        model.plays(#"{"do":[{"change":["x/9703","x/9704"],"into":"影像","why":"都是拍的"}]}"#, "好了。")
        try await desk.say("这两条放进影像")
        model.plays(#"{"do":[{"undo":"b1","only":["2"]}]}"#, "撤了。")
        let line = try await desk.say("第二处撤回来")
        #expect(line.edit == nil && line.undo == nil, "撤是撤别的那一批，这一句自己没改过：\(line)")
        #expect(try desk.agent.rows("SELECT item_id FROM item_categories WHERE category_id = 1 ORDER BY 1").map { $0[0].integer } == [1, 2, 3])
        model.plays(#"{"do":[{"read":"b1"}]}"#, "改过两处。")
        try await desk.say("刚才改了哪几处")
        let page = model.asked.last?.last?.content ?? ""
        #expect(page.contains("1. x/9703《海报的留白》：放进影像（都是拍的）") && page.contains("2. x/9704《旧木门改成书桌》：放进影像（都是拍的）（已撤回）"), "\(page)")

        // 窗口里新建的分类写在最上面，下面才是一条条收藏：「第一条」不是新建分类那一处
        model.plays(#"{"do":[{"category":"露营","new":true},{"change":["x/9703","x/9704"],"into":"露营"}]}"#, "好了。")
        let camp = try #require(try await desk.say("新建一个露营，放这两条").edit)
        model.plays(#"{"do":[{"undo":"b\#(camp.id)","only":["1"]}]}"#, "撤了。")
        try await desk.say("第一条撤回来")
        let left = try desk.agent.rows("SELECT item_id FROM item_categories JOIN categories ON categories.id = category_id WHERE categories.name = '露营'")
        #expect(left.map { $0[0].integer } == [4], "\(left)")
    }
}
