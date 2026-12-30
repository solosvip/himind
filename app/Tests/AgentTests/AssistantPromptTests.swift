import Foundation
import Shared
import Testing
@testable import Agent

/// 助手替用户改提示词（助手第 08 张）：题目、分类、标星、废纸篓。模型是假的，改和撤都是真走一遍。内容全是编的。
/// 防：撤了和原来不一样、分类撤到别的地方、提示词.md 没跟着改、改到不给看的那几条。
@Suite struct AssistantPromptTests {
    typealias Desk = AssistantDesk
    typealias E = AssistantEditTests

    /// 1、2 是插画，3 是文字；2 标了星，3 的题目是用户起的
    static func desk(_ model: Desk.Listener) async throws -> Desk {
        let desk = try await Desk.start(model), library = desk.agent.agent.library
        for (id, text) in [("9901", "窗台上的纸船"), ("9902", "写一段雪夜")] {
            _ = try await KnowledgeLibraryTests.keep(library, id, text)
        }
        let columns = "kind, category_id, title, text, slots, segments, folder, item_id, position, source, source_id, author, url, made_at, made_by"
        for (id, kind, title, item) in [(1, "image", "漂着的纸船", 1), (2, "image", "窗台上的纸船", 1), (3, "text", "写一段雪夜", 2)] as [(Int, String, String, Int)] {
            try desk.agent.sql("""
                INSERT INTO prompts (\(columns))
                SELECT '\(kind)', (SELECT id FROM prompt_categories WHERE kind = '\(kind)' ORDER BY position, id LIMIT 1), '\(title)',
                  '编的第 \(id) 条', '[]', '[]', '编的 \(id)', \(item), \(id), 'x', '990\(item)', '小林', 'https://example.com', '2026-11-10T01:00:00.000Z', '甲'
                """)
        }
        try desk.agent.sql("UPDATE prompts SET starred_at = '2026-11-10T02:00:00.000Z' WHERE id = 2")
        _ = try await library.editPrompt(.init(id: 3, title: "雪夜里的一段"))
        desk.clock.advance(hours: 1)
        return desk
    }

    static func state(_ desk: Desk, times: Bool = true) throws -> [String] {
        func at(_ column: String) -> String { times ? column : "\(column) IS NOT NULL" }
        let asked = "SELECT id, title, kind, category_id, edited, \(at("starred_at")), \(at("trashed_at")) FROM prompts ORDER BY id"
        return try desk.agent.rows(asked).map { "\($0)" }
    }

    /// 图片、文字里排在第二的那一类
    static func second(_ desk: Desk, _ kind: PromptAPI.Kind) async throws -> PromptAPI.Category {
        try await PromptEditTests.shelves(desk.agent, kind).filter { $0.rest != true }[1]
    }

    static let orders: [(order: String, told: String, kind: EditAPI.Row.Kind)] = [
        (#"{"prompt":["p1"],"title":"夜里的纸船"}"#, "提示词「漂着的纸船」改名为「夜里的纸船」", .renamed),
        (#"{"prompt":"p3","title":"雪夜"}"#, "（原来那样是用户自己改的）", .renamed),
        (#"{"prompt":["p1","p2"],"category":"图片 › <图片>"}"#, "挪到「图片 › <图片>」", .moved),
        (#"{"prompt":[1],"category":"文字 › <文字>"}"#, "挪到「文字 › <文字>」", .moved),
        (#"{"prompt":["p1","p2"],"star":true}"#, "提示词「漂着的纸船」标了星", .starred),
        (#"{"prompt":["p2"],"star":false}"#, "提示词「窗台上的纸船」去掉了星", .starred),
        (#"{"prompt":["p2","p3"],"trash":true}"#, "提示词「窗台上的纸船」放进废纸篓", .trashed),
    ]

    @Test("每一种改动：改完看得见、文件跟着改，撤了和原来一模一样，再改一次又是改完的样子，再撤又是原来的样子", arguments: orders.indices)
    func undoes(_ index: Int) async throws {
        let one = Self.orders[index], model = Desk.Listener("甲"), desk = try await Self.desk(model)
        defer { desk.agent.stop() }
        let names = [("<图片>", try await Self.second(desk, .image).name), ("<文字>", try await Self.second(desk, .text).name)]
        func filled(_ text: String) -> String { names.reduce(text) { $0.replacingOccurrences(of: $1.0, with: $1.1) } }
        let before = try Self.state(desk)
        model.plays(#"{"do":[\#(filled(one.order))]}"#, "改好了。")
        let line = try await desk.say("改一下"), given = model.asked.last?.last?.content ?? ""
        #expect(line.answer == "改好了。" && line.undo == .can && given.contains("记作 b1") && given.contains(filled(one.told)), "\(line)\n\(given)")
        let rows = try await E.batch(desk).rows, after = try Self.state(desk, times: false)
        #expect(rows.allSatisfy { $0.kind == one.kind && $0.state == .done && $0.prompt?.id != nil }, "\(rows)")
        #expect(try Self.state(desk) != before)

        desk.clock.advance(hours: 5)
        #expect(try await desk.post(AssistantAPI.undo, ["id": .int(line.id)]).status == 200)
        #expect(try Self.state(desk) == before)
        #expect(try await E.turn(desk, EditAPI.redo).kept.isEmpty)
        #expect(try Self.state(desk, times: false) == after)
        #expect(try await E.turn(desk, EditAPI.undo).kept.isEmpty)
        #expect(try Self.state(desk) == before)
    }

    @Test("用户后来又改过的不撤；不给看的、没有的说没有；没有这一类的列出现有的；本来就是这样的说一处都没改")
    func refuses() async throws {
        let model = Desk.Listener("甲"), desk = try await Self.desk(model), library = desk.agent.agent.library
        defer { desk.agent.stop() }
        func ask(_ order: String) async throws -> String {
            model.plays(#"{"do":[\#(order)]}"#, "好了。")
            _ = try await desk.say("改一下")
            return model.asked.last?.last?.content ?? ""
        }
        _ = try await ask(#"{"prompt":["p1","p2"],"title":"两条一样"}"#)
        #expect(try Self.state(desk).contains { $0.contains("两条一样") } == false, "一个题目不能给两条")
        _ = try await ask(#"{"prompt":["p1"],"title":"夜里的纸船"},{"prompt":["p2"],"trash":true}"#)
        _ = try await library.editPrompt(.init(id: 1, title: "他自己起的"))
        let done = try await E.turn(desk, EditAPI.undo)
        #expect(done.kept == [done.batch.rows[0].id] && done.batch.rows.map(\.state) == [.done, .undone], "\(done)")
        #expect(done.batch.rows[0].prompt?.title == "他自己起的" && done.batch.rows[0].text == "夜里的纸船", "\(done)")

        let shelves = try await ask(#"{"prompt":["p1"],"category":"图片 › 没有这一类"}"#)
        #expect(shelves.contains("提示词里没有「图片 › 没有这一类」这一类") && shelves.contains("- 文字："), "\(shelves)")
        let known = try await ask(#"{"categories":true}"#)
        #expect(known.contains("提示词的分类：\n- 图片："), "\(known)")
        #expect(try await ask(#"{"prompt":["p2"],"star":true}"#).contains("一处都没改"))
        let item = try #require(try await library.extractItem("x/9902"))
        _ = try await library.mark(.init(ids: [item], withheld: true))
        let lost = try await ask(#"{"prompt":["p3","p99"],"star":true}"#)
        #expect(lost.contains("一条都没改：没有「p3」这条提示词") && lost.contains("没有「p99」这条提示词。编号不能猜"), "\(lost)")
        #expect(try await ask(#"{"prompt":["雪夜"],"star":true}"#).contains("没有「雪夜」这条提示词"), "不给看的，写题目也认不出来")
    }

    @Test("没列出来过的，写题目里的几个字也认；对得上好几条的一条都不改，列出来照编号写（防：模型照例子猜一个编号）")
    func namesPrompts() async throws {
        let model = Desk.Listener("甲"), desk = try await Self.desk(model)
        defer { desk.agent.stop() }
        func ask(_ order: String) async throws -> String {
            model.plays(#"{"do":[\#(order)]}"#, "好了。")
            _ = try await desk.say("改一下")
            return model.asked.last?.last?.content ?? ""
        }
        let two = try await ask(#"{"prompt":["纸船"],"title":"雨后"}"#)
        #expect(two.contains("题目里有「纸船」的提示词有 2 条，照编号写：p1《漂着的纸船》、p2《窗台上的纸船》"), "\(two)")
        let starred = try await ask(#"{"prompt":["漂着的 纸船","雪夜"],"star":true}"#)
        #expect(starred.contains("提示词「漂着的纸船」标了星") && starred.contains("提示词「雪夜里的一段」标了星"), "\(starred)")
        #expect(try await ask(#"{"prompt":["窗台上的纸船"],"trash":true}"#).contains("提示词「窗台上的纸船」放进废纸篓"))
        let named = try await ask(#"{"prompt":["纸船"],"title":"雨后"}"#)
        #expect(named.contains("改名为「雨后」"), "废纸篓里的不算：\(named)")
        let back = try await ask(#"{"prompt":["窗台"],"trash":false}"#)
        #expect(back.contains("从废纸篓放回来"), "\(back)")
    }
}
