import Foundation
import Shared
import Testing
@testable import Agent

/// 每日检查（助手第 09 张）：模型是假的，照写好的一行行回；到没到点、挑哪些看、列成单子、点改点不改都是真走一遍。内容全是编的。
/// 防：没点就改了、同一处天天列、点了不改的又冒出来、没有新的也去问、编的原话也列上来、他自己放过的说放错了。
@Suite struct DailyCheckTests {
    typealias Desk = AssistantDesk
    typealias E = AssistantEditTests
    typealias S = StudyTests

    private static let texts = ["海报留白的三个办法", "拍夜景的三脚架怎么选", "江边骑车一镜到底", "旧木门改成书桌", "不给看的一条"]

    /// 影像 1、设计 2。1 没分类，2 是 AI 放进影像的，3 他自己放进影像，5 不给其他 AI 看；4 没分类、是三天以前存的
    private static func desk(_ models: Desk.Listener..., limits: Assistant.Limits = .init()) async throws -> Desk {
        let desk = try await Desk.start(models[0], models.last!, limits: limits), library = desk.agent.agent.library
        for (index, text) in texts.enumerated() {
            _ = try await KnowledgeLibraryTests.keep(library, "990\(index + 1)", text)
            desk.clock.advance(seconds: 60)
        }
        for name in ["影像", "设计"] { _ = try await library.createCategory(name) }
        for item in [2, 3] as [Int64] { _ = try await library.file(.init(ids: [item], category: 1, add: true)) }
        try desk.agent.sql("INSERT INTO ai_filings (category_id, item_id, model, filed_at) VALUES (1, 2, '乙', '2026-11-10T01:05:00.000Z')")
        try desk.agent.sql("UPDATE items SET saved_at = '2026-11-07T01:00:00.000Z' WHERE id = 4")
        _ = try await library.mark(.init(ids: [5], withheld: true))
        return desk
    }

    /// 选好模型，等它看完眼下该看的
    private static func choose(_ desk: Desk, _ model: String?) async throws {
        _ = try await desk.agent.agent.library.updateAIModels { $0.uses[AIModelAPI.Feature.dailyCheck.rawValue] = model }
        await look(desk)
    }

    private static func look(_ desk: Desk) async {
        await desk.agent.agent.assistant.daily.wake()
        await desk.agent.agent.assistant.daily.idle()
    }

    private static func sheet(_ desk: Desk) async throws -> CheckAPI.Sheet { try Desk.read(try await desk.agent.get(CheckAPI.sheet)) }

    private static func decline(_ desk: Desk, _ batch: Int64, _ rows: [Int64], on: Bool = true) async throws -> EditAPI.Batch {
        let body: [String: JSONValue] = ["batch": .int(batch), "rows": .array(rows.map { .int($0) }), "on": .bool(on)]
        return try Desk.read(try await desk.post(CheckAPI.decline, body), EditAPI.Done.self).batch
    }

    /// 照题目里写的字回：哪一条放哪
    private static let filing: @Sendable (String) -> Result<String, AIClient.Failure> = { given in
        let rules = [("海报", "设计｜讲排版"), ("三脚架", "设计｜拍照器材"), ("骑车", "设计｜不该问到"), ("桌", "设计｜木工"), ("帐篷", "影像｜露营")]
        return .success(given.matches(of: /【(\d+)】[^\n]*\n([^\n]+)/).compactMap { match in
            rules.first { match.2.contains($0.0) }.map { "\(match.1)｜\($0.1)" }
        }.joined(separator: "\n"))
    }

    @Test("选好模型马上看最近一天的：没分类的、AI 放错的列上来，什么都没动；他自己放的、不给看的、更早的不问。到晚上 9 点才又看一回，没有新的一次都不问；停用了不再动")
    func looks() async throws {
        let model = Desk.Listener("甲"), desk = try await Self.desk(model)
        defer { desk.agent.stop() }
        let before = try E.state(desk)
        model.answer = Self.filing
        #expect(try await Self.sheet(desk) == .init(on: false, left: 0))
        #expect(try await desk.post(CheckAPI.run).status == 428)
        try await Self.choose(desk, "甲")
        let given = model.asked.flatMap { $0 }.map(\.content).joined(separator: "\n")
        #expect(model.asked.count == 1 && given.contains("海报留白") && given.contains("三脚架") && given.contains("现在在：影像"), "\(given)")
        for hidden in ["骑车", "书桌", "不给看"] { #expect(!given.contains(hidden), "\(hidden) 不该交出去：\(given)") }

        let sheet = try await Self.sheet(desk), batch = try await E.batch(desk)
        #expect(sheet == .init(on: true, batch: 1, left: 2, checkedAt: desk.clock.date), "\(sheet)")
        #expect(batch.kind == .check && batch.state == .done && batch.looked == .init(items: 2), "\(batch)")
        #expect(batch.rows.map(\.item) == [2, 1], "\(batch.rows)")
        #expect(batch.rows.allSatisfy { $0.state == .asked && $0.kind == .filed && $0.to.map(\.name) == ["设计"] }, "\(batch.rows)")
        #expect(batch.rows[0].from.map(\.name) == ["影像"] && batch.rows[0].mine == nil && batch.rows[1].why == "讲排版")
        #expect(try E.state(desk) == before, "没点以前什么都不动")
        #expect(try Desk.read(try await desk.agent.get(EditAPI.list), EditAPI.List.self).batches.isEmpty, "一处都没改的不进改动那一栏")

        // 存下新的，还没到点：不问
        _ = try await KnowledgeLibraryTests.keep(desk.agent.agent.library, "9906", "帐篷防潮垫怎么挑")
        desk.clock.advance(hours: 11)
        await Self.look(desk)
        #expect(model.asked.count == 1)
        // 9 点一过，只问新的那一条；没点过的两处带到新的一张上，新的在前
        desk.clock.advance(hours: 1)
        await Self.look(desk)
        #expect(model.asked.count == 2 && model.asked[1].last?.content.contains("一共 1 条") == true, "\(model.asked.last ?? [])")
        let second = try await Self.sheet(desk)
        #expect(second.batch == 2 && second.left == 3)
        #expect(try await E.batch(desk, 2).rows.map(\.item) == [6, 2, 1])
        #expect(try await desk.agent.get("\(EditAPI.one)?id=1").status == 404, "空了的那张不留")
        // 第二天没有新的：不问，单子还是那张，记着又看过一回
        desk.clock.advance(days: 1)
        await Self.look(desk)
        #expect(model.asked.count == 2)
        let seen = desk.clock.date
        #expect(try await Self.sheet(desk) == .init(on: true, batch: 2, left: 3, checkedAt: seen))
        // 不用了：到点、有新的都不问，列着的还在
        try await Self.choose(desk, nil)
        _ = try await KnowledgeLibraryTests.keep(desk.agent.agent.library, "9907", "海报的字距怎么调")
        desk.clock.advance(days: 2)
        await Self.look(desk)
        #expect(model.asked.count == 2)
        #expect(try await Self.sheet(desk) == .init(on: false, batch: 2, left: 3, checkedAt: seen))
    }

    @Test("点改就改、算他定的，撤了又等他点；点不改的还能放回；点过不改的、撤过的以后不再列；他自己后来放好了的，单子上跟着没了")
    func answers() async throws {
        let model = Desk.Listener("甲"), desk = try await Self.desk(model), library = desk.agent.agent.library
        defer { desk.agent.stop() }
        model.answer = Self.filing
        try await Self.choose(desk, "甲")
        let before = try E.state(desk), rows = try await E.batch(desk).rows
        let done = try await E.turn(desk, EditAPI.redo, rows: [rows[0].id])
        #expect(done.kept.isEmpty && done.batch.rows[0].state == .done && done.batch.rows[1].state == .asked, "\(done)")
        #expect(try desk.agent.rows("SELECT category_id FROM item_categories WHERE item_id = 2").map { $0[0].integer } == [2])
        #expect(try desk.agent.rows("SELECT 1 FROM ai_filings WHERE item_id = 2 AND category_id = 2").isEmpty, "他点的，算他定的")
        #expect(try await Self.sheet(desk).left == 1)
        #expect(try await E.turn(desk, EditAPI.undo, rows: [rows[0].id]).batch.rows[0].state == .asked)
        #expect(try E.state(desk) == before)

        #expect(try await Self.decline(desk, 1, [rows[0].id]).rows.map(\.state) == [.declined, .asked])
        #expect(try await Self.decline(desk, 1, [rows[0].id], on: false).rows.map(\.state) == [.asked, .asked])
        _ = try await Self.decline(desk, 1, [rows[0].id])
        #expect(try await Self.sheet(desk).left == 1)
        // 都改：点过不改的不带
        #expect(try await E.turn(desk, EditAPI.redo).batch.rows.map(\.state) == [.declined, .done])
        #expect(try await E.turn(desk, EditAPI.undo, rows: [rows[1].id]).batch.rows.map(\.state) == [.declined, .asked])

        // 两条又被动过、又该看一遍：都列过了，不再列；没点过的那一处照样带着
        try desk.agent.sql("UPDATE ai_filings SET filed_at = '2026-11-10T09:00:00.000Z' WHERE item_id = 2")
        desk.clock.advance(hours: 12)
        await Self.look(desk)
        #expect(model.asked.count == 2)
        #expect(try await E.batch(desk, 2).rows.map(\.item) == [1])
        #expect(try await E.batch(desk, 1).rows.isEmpty, "以前那张里点过不改的不列")
        // 他自己把它放好了：单子上没有了
        _ = try await library.file(.init(ids: [1], category: 2, add: true))
        #expect(try await Self.sheet(desk).left == 0)
        #expect(try await E.batch(desk, 2).rows.isEmpty)
        #expect(try await E.turn(desk, EditAPI.redo, 2).kept.count == 1, "点得慢了一步也不会再动它")
    }

    @Test("提示词认错的、知识库和原文对不上的列上来；抄的原话原文里没有的不列；都改、再全撤，和原来一模一样")
    func readsBoth() async throws {
        let scene = try await AssistantKnowledgeTests.scene(), desk = scene.desk, model = scene.model
        defer { desk.agent.stop() }
        let columns = "kind, category_id, title, text, slots, segments, folder, item_id, position, source, source_id, author, url, made_at, made_by, edited"
        for (id, title, edited) in [(1, "蓝色的船", "NULL"), (2, "这篇教程讲了什么", "NULL"), (3, "他起的题目", "'[\"title\"]'"), (4, "雪夜", "NULL")] as [(Int, String, String)] {
            try desk.agent.sql("""
                INSERT INTO prompts (\(columns)) SELECT 'image', (SELECT id FROM prompt_categories WHERE kind = 'image' ORDER BY position, id LIMIT 1),
                  '\(title)', '编的第 \(id) 条', '[]', '[]', '编的 \(id)', 1, \(id), 'x', '9801', '小林', 'https://example.com',
                  '2026-11-10T01:00:00.000Z', '甲', \(edited)
                """)
        }
        let shelf = try await AssistantPromptTests.second(desk, .image).name
        model.answer = { given in
            if given.contains("句，回") {
                return .success(given.matches(of: /【(\d+)】「[^」]*」里的一句：([^\n]+)/).map { match in
                    if match.2.contains("磨细") { return "\(match.1)｜两分钟就滴完的磨细一格｜条件：少说了是什么时候｜滴得太快的磨细一格" }
                    if match.2.contains("滤纸") { return "\(match.1)｜滤纸要冲两遍才行｜数：编的原话｜滤纸冲两遍" }
                    return "\(match.1)｜没有｜原文没讲｜没说"
                }.joined(separator: "\n"))
            }
            return .success(given.contains("蓝色的船") ? "1｜纸船的图片｜题目：窗台上的纸船｜说的不是船\n2｜一段介绍｜不是｜作者在介绍文章\n3｜一张图｜题目：别的｜换一个\n4｜雪夜的图片｜放：图片 › \(shelf)｜放错了" : "")
        }
        let before = try await scene.snapshot(), prompts = try AssistantPromptTests.state(desk)
        try await Self.choose(desk, "甲")
        let asked = model.asked.flatMap { $0 }.map(\.content).joined(separator: "\n")
        #expect(asked.contains("凭的原话：") && asked.contains("原文前后："), "\(asked)")
        let batch = try await E.batch(desk), rows = batch.rows
        #expect(batch.looked == .init(items: 2, prompts: 4, claims: 3), "\(String(describing: batch.looked))")
        #expect(rows.prefix(3).map(\.kind) == [.moved, .trashed, .renamed] && Set(rows.dropFirst(3).map(\.kind)) == [.removed, .worded], "\(rows)")
        #expect(rows.count == 5)
        #expect(rows.allSatisfy { $0.state == .asked })
        let worded = try #require(rows.first { $0.kind == .worded })
        #expect(worded.was == S.finer.says && worded.text == "滴得太快的磨细一格" && worded.known?.claim == scene.finer, "\(worded)")
        #expect(worded.quote?.item?.key == "x/9801" && worded.quote?.text == S.finer.says)
        #expect(rows[2].was == "蓝色的船" && rows[2].text == "窗台上的纸船" && rows[2].prompt?.id == 1 && rows[2].why == "说的不是船", "\(rows[2])")
        #expect(try await scene.snapshot() == before)
        #expect(try AssistantPromptTests.state(desk) == prompts)

        desk.clock.advance(hours: 2)
        let all = try await E.turn(desk, EditAPI.redo)
        #expect(all.kept.isEmpty && all.batch.rows.allSatisfy { $0.state == .done }, "\(all)")
        #expect(try await scene.claim(scene.finer)?.text == "滴得太快的磨细一格")
        #expect(try desk.agent.rows("SELECT trashed_at FROM prompts WHERE id = 2")[0][0].text == CoreDatabase.timestamp(desk.clock.date), "放进废纸篓的日子是他点的那天")
        #expect(try await E.turn(desk, EditAPI.undo).kept.isEmpty)
        #expect(try await scene.snapshot() == before)
        #expect(try AssistantPromptTests.state(desk) == prompts)
        #expect(try await Self.sheet(desk).left == 5, "撤了又等他点")
        #expect(try await KnowledgeTreeTests.broken(scene.library) == [])

        // 他自己改过那一句：不作数了
        _ = try await KnowledgeTreeTests.change(scene.library, .init(op: .edit, id: scene.finer, field: "text", text: "磨细一点"))
        #expect(try await Self.sheet(desk).left == 4)
        // 重开以后还在，照样点得了
        let left = try #require(try await E.batch(desk).rows.first { $0.kind == .removed })
        #expect(try await E.turn(desk, EditAPI.redo, rows: [left.id]).kept.isEmpty)
        #expect(try await scene.claim(scene.warm) == nil)
    }

    @Test("没问通：说清为什么，过一小时自己再来，换了模型马上来；太长的对半分；看到一半关掉的下回接着看")
    func fails() async throws {
        var limits = Assistant.Limits()
        limits.daily.pause = .zero
        let model = Desk.Listener("甲"), other = Desk.Listener("乙"), desk = try await Self.desk(model, other, limits: limits)
        defer { desk.agent.stop() }
        model.answer = { _ in .failure(.init(message: "余额不足")) }
        try await Self.choose(desk, "甲")
        let failed = try await E.batch(desk)
        #expect(failed.state == .failed && failed.problem == "余额不足" && failed.rows.isEmpty, "\(failed)")
        #expect(try await Self.sheet(desk) == .init(on: true, batch: 1, left: 0), "没看成的不算看过")
        desk.clock.advance(seconds: 3000)
        await Self.look(desk)
        #expect(model.asked.count == 1)
        desk.clock.advance(seconds: 700)
        await Self.look(desk)
        #expect(model.asked.count == 2, "过了一小时再来一回")

        other.answer = { given in given.contains("一共 2 条") ? .failure(.init(message: "太长", reach: .shorter)) : Self.filing(given) }
        try await Self.choose(desk, "乙")
        #expect(other.asked.count == 3, "换了模型不用等；两条太长，分成一条一条：\(other.asked.count)")
        let sheet = try await Self.sheet(desk)
        #expect(sheet.left == 2 && sheet.checkedAt == desk.clock.date)

        _ = try await KnowledgeLibraryTests.keep(desk.agent.agent.library, "9907", "帐篷防潮垫怎么挑")
        other.writes = { _ in "1｜" }
        let run = try await desk.post(CheckAPI.run)
        #expect(try Desk.read(run, CheckAPI.Sheet.self).running)
        for _ in Patience() {
            if other.asked.count == 4 { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        // 正看着的时候，带过来的几处照样点得了
        let now = try #require(try await Self.sheet(desk).batch), carried = try await E.batch(desk, now)
        #expect(carried.state == .running && carried.rows.count == 2)
        #expect(try await E.turn(desk, EditAPI.redo, now, rows: [carried.rows[0].id]).kept.isEmpty)
        desk.agent.stop(keepLibrary: true)

        other.writes = { _ in nil }
        let again = try await Desk.start(model, other, limits: limits, library: desk.agent.library)
        defer { again.agent.stop() }
        again.clock.advance(hours: 2)
        await Self.look(again)
        #expect(try await Self.sheet(again).left == 2, "没看完的那条接着看，带过来的还在")
    }

    @Test("聊天里说改哪几处、哪几处不用改，助手照单子做；单子上写着哪些还没改")
    func tellsAssistant() async throws {
        let model = Desk.Listener("甲"), checker = Desk.Listener("乙"), desk = try await Self.desk(model, checker)
        defer { desk.agent.stop() }
        checker.answer = Self.filing
        try await Self.choose(desk, "乙")
        model.plays("好")
        _ = try await desk.say("单子上有几处")
        #expect(model.asked[0].last?.content.contains("每日检查的单子是 b1，单子上还有 2 处没有改") == true, "没开着单子，说到它也知道是哪张")
        model.plays(#"{"do":[{"read":"b1"}]}"#, #"{"do":[{"redo":"b1","only":["1"]},{"undo":"b1","only":["2"]}]}"#, "照 b1 改好了。")
        func homes() throws -> [[Int64?]] {
            try desk.agent.rows("SELECT item_id, category_id FROM item_categories ORDER BY 1, 2").map { [$0[0].integer, $0[1].integer] }
        }
        let before = try homes()
        let line = try await desk.say("第一处改吧，第二处不用", ["page": .string("每日检查"), "edit": .int(1)])
        let read = model.asked[2].last?.content ?? "", done = model.asked[3].last?.content ?? ""
        #expect(model.asked[1].last?.content.contains(#"单子上还有 2 处没有改，等他点头。他叫你都改的，写 {"do":[{"redo":"b1"}]}"#) == true, "防：改一条就说全改好了")
        #expect(read.contains("1. x/9902") && read.contains("（还没改）") && read.contains(#"{"redo":"b1","only":["第几处"]}"#), "\(read)")
        #expect(done.contains("单子上改好了 1 处") && done.contains("这 1 处不改，以后也不再列"), "\(done)")
        #expect(try await E.batch(desk).rows.map(\.state) == [.done, .declined])
        #expect(line.answer == "照「每日检查」改好了。", "编号他不认得：\(line.answer)")
        #expect(line.edit?.id == 1 && line.edit?.done == 1 && line.undo == .can, "照单子改的算这一句改的，撤得回去：\(line)")
        #expect(try homes() != before)
        #expect(try await desk.post(AssistantAPI.undo, ["id": .int(line.id)]).status == 200)
        #expect(try await E.batch(desk).rows.map(\.state) == [.asked, .declined], "撤了就是还没改")
        #expect(try homes() == before)
        let first = try await E.batch(desk).rows[0].id
        #expect(try await E.turn(desk, EditAPI.redo, 1, rows: [first]).kept.isEmpty, "撤了的在单子上还能点改")
        model.plays("都处理过了")
        _ = try await desk.say("还有吗", ["page": .string("每日检查"), "edit": .int(1)])
        #expect(model.asked[4].last?.content.contains("单子上的都处理过了") == true)
    }

    @Test("每日检查发到外面的先要同意，和自动归类各记各的；决策模型不能用；改成另一家的先空出来") func agrees() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        func post(_ path: String, _ body: [String: JSONValue]) async throws -> TestAgent.Reply { try await agent.post(path, .object(body), origin: nil) }
        func add(_ url: String, _ format: String? = nil) async throws -> String {
            var fields: [String: JSONValue] = ["url": .string(url), "model": .string("m")]
            fields["format"] = format.map(JSONValue.string)
            return try #require(try await post(AIModelAPI.models, fields).body["models"].array?.last?["id"].string)
        }
        func use(_ id: String, _ agree: Bool, _ feature: String = "dailyCheck") async throws -> TestAgent.Reply {
            try await post(AIModelAPI.use, ["feature": .string(feature), "model": .string(id), "agree": .bool(agree)])
        }
        let outside = try await add("https://openrouter.ai/api/v1"), here = try await add("http://127.0.0.1:9/v1")
        let judge = try await add("https://a.example/v1", "typesafe")
        #expect(try await use(outside, true, "quickDecide").status == 200)
        #expect(try await agent.get(AIModelAPI.models).body["to_agree_checks"].array?.compactMap(\.string).contains(outside) == true, "同意过自动归类不算")
        #expect(try await use(outside, false).status == 409)
        #expect(try await use(judge, true).status == 400)
        #expect(try await use(here, false).status == 200)
        let agreed = try await use(outside, true)
        #expect(agreed.status == 200 && agreed.body["uses"]["dailyCheck"].string == outside)
        #expect(agreed.body["to_agree_checks"].array?.compactMap(\.string).contains(outside) == false)
        let moved = try await post(AIModelAPI.edit, ["id": .string(outside), "url": .string("https://b.example/v1"), "model": .string("m")])
        #expect(moved.status == 200 && moved.body["uses"]["dailyCheck"] == .null)
    }

    @Test("认它回的几行：多了空格、少了为什么、写成中文冒号都认；认不出来的、编号不对的、写不出错在哪一样的当没说") func reads() {
        let faults = CheckScript.faults("1｜码头的图片｜对\n2 | 一段介绍 | 不是 | 作者的介绍\n【3】｜纸船的图片｜题目：「夜里的纸船」\n4｜女孩的图片｜放到：图片 › 人像｜是人\n5｜说不好\n9｜目录｜不是", 5)
        #expect(faults.keys.sorted() == [1, 2, 3])
        #expect(faults[1]?.fault == .notPrompt && faults[1]?.why == "作者的介绍")
        #expect(faults[2]?.fault == .title("夜里的纸船") && faults[2]?.why == nil && faults[3]?.fault == .shelf("图片 › 人像"))
        let verdicts = CheckScript.verdicts("1｜原话｜一样｜对\n2｜「原话」｜数字：数写错了｜改好的\n3｜原话｜数：没写改成什么\n4｜没有｜没提｜没说\n5｜「原话」｜说得不够准确｜换个说法", 5)
        #expect(verdicts.keys.sorted() == [1, 3])
        #expect(verdicts[1]?.verdict == .wrong(text: "改好的", quote: "原话") && verdicts[1]?.why == "数写错了")
        #expect(verdicts[3]?.verdict == .unsaid && verdicts[3]?.why == "没提")
    }
}
