import Foundation
import Shared
import Testing
@testable import Agent

/// 点「存到知识库」的整条路（知识库第 42 张、助手第 18 张）：读、在收藏里找、摆一屏、点好了写成几页、整回撤。模型是假的，收藏是编的（KeepModel）。
/// 防：没点就写进去了、他不要的也写了、撤了和原来不一样、没写成的那一屏没了、不给看的拿去整理了。
@Suite struct AssistantKeepTests {
    typealias Desk = AssistantDesk
    typealias Keep = KeepModel
    typealias E = AssistantEditTests

    private static func topic(_ desk: Desk, _ line: AssistantAPI.Line) async throws -> Knowledge.Topic {
        try await desk.agent.agent.library.knowledgeTopic(try #require(line.refs.first { $0.kind == .topic }).key)
    }
    private static func tree(_ desk: Desk) async throws -> Set<String> { try await KnowledgeTreeTests.snapshot(desk.agent.agent.library) }
    private static func asked(_ model: Desk.Listener, _ step: Keep.Step) -> [String] {
        model.asked.compactMap { $0.last?.content }.filter { Keep.step($0) == step }
    }
    private static func ids(_ desk: Desk, _ query: String) throws -> [Int64] { try desk.agent.rows(query).compactMap { $0[0].integer } }

    // MARK: - 摆一屏

    @Test("摆一屏：先说是什么，原因、分类换好了写着换了哪个；事只写「推荐」不替他点；找到的说清什么关系；这时候什么都还没改") func asks() async throws {
        let model = Desk.Listener("甲"), desk = try await Keep.desk(model)
        defer { desk.agent.stop() }
        let tree = try await Self.tree(desk), marks = try E.state(desk)
        let line = try await desk.keep([1]), form = try #require(line.form), blocks = Dictionary(uniqueKeysWithValues: form.blocks.map { ($0.id, $0) })
        #expect(line.state == .done && line.said == "存到知识库" && line.answer == "一份在阳台上种番茄的做法，讲花盆、打侧枝和浇水。", "\(line)")
        #expect(form.blocks.map(\.id) == ["why", "kind", "use", "with", "gaps", "page"] && form.send == "写到知识树上" && form.rest == "按推荐写")
        #expect(blocks["why"]?.labels?.filter(\.on).map(\.text) == ["照着做"] && blocks["why"]?.note == "「写作参考」去掉了，讲的是怎么种。", "\(form)")
        #expect(blocks["kind"]?.labels == [.init(id: "1", text: "种菜", on: true), .init(id: "2", text: "吃的", on: false)], "\(form)")
        #expect(blocks["kind"]?.note == "「吃的」去掉了，讲种，不讲吃。")
        let choices = blocks["use"]?.choices ?? []
        #expect(choices.map(\.text) == ["在阳台上种番茄", "教新手种菜", "不用写"] && choices.map(\.suggested) == [true, false, false], "\(choices)")
        #expect(choices.map(\.makes) == ["做法", "例子", nil] && choices.last?.alone == "不写")
        let items = blocks["with"]?.items ?? []
        #expect(items.map(\.id) == ["x/9903", "x/9902"] && items.map(\.relation) == [.adds, .against] && items.allSatisfy(\.on), "\(items)")
        #expect(items.map(\.when) == [["u1", "u2"], ["u1"]] && items.last?.note == "留两根主秆", "不相干的那条不该列出来：\(items)")
        #expect(blocks["gaps"]?.gaps == [.init(text: "番茄要不要授粉", when: ["u1"])])
        #expect(blocks["page"]?.pages?.map(\.note) == ["做法，新的一页，种菜", "例子，新的一页，吃的"], "表里没有的主干，照它的分类放：\(form)")
        #expect(try await Self.tree(desk) == tree, "防：还没点就写进去了")
        #expect(try E.state(desk) == marks, "防：还没点就改了")
    }

    @Test("他自己标的原因、自己放的分类不动：照现在的摆着，不写换了什么") func keepsHisOwn() async throws {
        let model = Desk.Listener("甲"), desk = try await Keep.desk(model)
        defer { desk.agent.stop() }
        try desk.agent.sql("DELETE FROM ai_filings")
        try desk.agent.sql("INSERT INTO reason_touches (item_id, touched_at) VALUES (1, '2026-11-10T01:00:00.000Z')")
        let blocks = try #require(try await desk.keep([1]).form).blocks
        #expect(blocks[0].labels?.filter(\.on).map(\.text) == ["写作参考"] && blocks[0].note == nil, "\(blocks[0])")
        #expect(blocks[1].labels?.filter(\.on).map(\.text) == ["吃的"] && blocks[1].note == nil, "\(blocks[1])")
        #expect(Self.asked(model, .think).first?.contains("他自己标的，照抄，不换") == true)
    }

    @Test("几条一起存：不改原因、分类，头一条以外的都摆着、勾着，它漏说的也在") func several() async throws {
        let model = Desk.Listener("甲"), desk = try await Keep.desk(model)
        defer { desk.agent.stop() }
        let line = try await desk.keep([1, 2, 4]), form = try #require(line.form)
        #expect(line.said == "存到知识库" && form.blocks.map(\.id) == ["use", "with", "gaps", "page"], "\(form)")
        let items = form.blocks[1].items ?? []
        #expect(Set(items.map(\.id)) == ["x/9902", "x/9903", "x/9904"] && items.first { $0.id == "x/9904" }?.on == true, "\(items)")
        #expect(Self.asked(model, .relate).first?.contains("x/9902、x/9904也要列在「收藏」里") == true)
    }

    // MARK: - 写

    @Test("一样没点照推荐写：一页带着名字、短句、外文的中文意思、说法相反的两边、拿去用的、还缺的、这回的选择；原因、分类跟着改；整回撤掉和原来一样")
    func writesAdvised() async throws {
        let model = Desk.Listener("甲"), desk = try await Keep.desk(model)
        defer { desk.agent.stop() }
        let tree = try await Self.tree(desk), marks = try E.state(desk, times: false)
        let form = try #require(try await desk.keep([1]).form), done = try await desk.fill(form)
        #expect(done.state == .done && done.answer.hasPrefix("写好了：2 件事，1 处说法相反。") && done.undo == .can, "\(done)")
        #expect(done.chosen?.map(\.title) == ["以后用在", "一起写的"] && done.chosen?.first?.advised == true, "没动过的原因、分类不列：\(String(describing: done.chosen))")
        #expect(try await desk.lines().allSatisfy { $0.form == nil }, "交出去的那一屏收掉")

        let page = try await Self.topic(desk, done)
        #expect(page.name == "阳台种番茄" && page.line == "盆要大，侧枝早打，土干了再浇透" && page.rest.path.map(\.name) == ["种菜"], "\(page)")
        let pot = try #require(page.rest.claims.first { $0.label == "花盆" }), water = try #require(page.rest.claims.first { $0.label == "什么时候浇" })
        #expect(pot.short == "口径 30 厘米起" && pot.mark == .single && pot.supports.map(\.item) == ["x/9901"], "\(pot)")
        #expect(water.supports.first?.quotes.first?.text == "Water tomatoes in the morning, never at night", "\(water)")
        #expect(water.supports.first?.quotes.first?.zh == "早上给番茄浇水，晚上绝不浇")
        let clash = try #require(page.rest.claims.first { $0.mark == .disputed }), told = page.rest.paragraphs.map(\.text).joined(separator: "\n")
        #expect(Set(clash.supports.map(\.item)) == ["x/9901", "x/9902"] && clash.why == "2 条收藏说法相反", "\(clash)")
        #expect(told.contains("**侧枝打不打**") && told.contains("**留两根**｜老周：") && told.contains("要果子多留两根"), "\(told)")
        #expect(page.rest.uses?.first?.rows.first?.take?.text == "〔今天〕土面干了没有" && page.rest.gaps.map(\.text) == ["番茄要不要授粉"])
        let kept = try #require(page.rest.together?.first)
        #expect(page.rest.together?.count == 1 && kept.item == "x/9901" && kept.makes == "做法" && kept.passed == nil && kept.said == nil, "\(kept)")
        #expect(kept.picked.map(\.title) == ["为什么收", "分类", "以后用在", "一起写的"] && kept.picked.prefix(3).allSatisfy { $0.advised == true }, "\(kept)")
        #expect(try Self.ids(desk, "SELECT category_id FROM item_categories WHERE item_id = 1") == [1])
        #expect(try Self.ids(desk, "SELECT r.id FROM item_reasons i JOIN reasons r ON r.id = i.reason_id WHERE i.item_id = 1 AND r.name = '照着做'").count == 1)

        #expect(try await desk.post(AssistantAPI.undo, ["id": .int(done.id)]).status == 200)
        #expect(try await desk.line(done.id).undo == .done)
        #expect(try await Self.tree(desk) == tree, "防：撤了还留着几样")
        #expect(try E.state(desk, times: false) == marks, "防：原因、分类没退回去")
        #expect(try await desk.post(AssistantAPI.undo, ["id": .int(done.id)]).status < 500, "再撤一回不出错")
    }

    @Test("他点了别的那件、去掉了收藏、写了一句：只写点着的；想法原样放进页里标他写的，吩咐照办不进页；没点的记着他没要") func writesHis() async throws {
        let model = Desk.Listener("甲")
        let desk = try await Keep.desk(model, [.note: [#"{"想法":"种菜最怕贪多。","吩咐":"只写一行。"}"#]])
        defer { desk.agent.stop() }
        let form = try #require(try await desk.keep([1]).form), said = "种菜最怕贪多。只写一行。"
        let done = try await desk.fill(form, ["use": ["u2"], "with": []], text: said), page = try await Self.topic(desk, done)
        #expect(done.said == said && page.name == "讲种菜" && page.rest.path.map(\.name) == ["吃的"], "\(done)")
        let written = Self.asked(model, .write)
        #expect(written.count == 1 && written[0].contains("他交代：「只写一行。」") && !written[0].contains("Water tomatoes"), "\(written)")
        #expect(page.rest.paragraphs.first { $0.by == .user }?.text == "种菜最怕贪多。" && !page.rest.paragraphs.contains { $0.text.contains("只写一行") }, "\(page)")
        let kept = try #require(page.rest.together?.first)
        #expect(kept.said == said && kept.passed == ["在阳台上种番茄"] && kept.left?.map(\.why) == ["没讲怎么教人"], "\(kept)")
        #expect(kept.picked.contains(.init(title: "以后用在", texts: ["教新手种菜"])), "他自己点的不写「照推荐」：\(kept.picked)")
    }

    @Test("点了「不用写」：知识库一样不动，改好的原因、分类照改，不再多问模型；也撤得掉") func writesNothing() async throws {
        let model = Desk.Listener("甲"), desk = try await Keep.desk(model)
        defer { desk.agent.stop() }
        let tree = try await Self.tree(desk), marks = try E.state(desk, times: false)
        let form = try #require(try await desk.keep([1]).form), asked = model.asked.count
        let done = try await desk.fill(form, ["use": ["none"], "kind": ["1", "2"]])
        #expect(done.answer == "没有写进知识库，收藏原因和分类已改好。" && done.undo == .can && model.asked.count == asked, "\(done)")
        #expect(try await Self.tree(desk) == tree)
        #expect(try Self.ids(desk, "SELECT category_id FROM item_categories WHERE item_id = 1 ORDER BY 1") == [1, 2])
        _ = try await desk.post(AssistantAPI.undo, ["id": .int(done.id)])
        #expect(try E.state(desk, times: false) == marks)
    }

    @Test("他写的是另一件以后要做的事：在收藏里为它再找一回，另写一页；推荐的那件他没点，就不写") func writesOther() async throws {
        let other = #"{"事":"决定番茄留几根主秆","写成":"判断的依据","写什么":"两边各凭什么","找":["主秆"]}"#
        let model = Desk.Listener("甲")
        let desk = try await Keep.desk(model, [.note: [#"{"想法":"","吩咐":"","就写":[],"另写":\#(other),"不写":false}"#], .write: [Keep.page(rows: [Keep.pot])]])
        defer { desk.agent.stop() }
        let form = try #require(try await desk.keep([1]).form), done = try await desk.fill(form, text: "我是想定下来番茄留几根主秆")
        let pages = done.refs.filter { $0.kind == .topic }
        #expect(pages.map(\.title) == ["番茄留几根主秆"] && done.answer.hasPrefix("写好了：1 件事。"), "\(done)")
        #expect(done.chosen?.contains(.init(title: "以后用在", texts: ["决定番茄留几根主秆"])) == true, "\(String(describing: done.chosen))")
        #expect(Self.asked(model, .write).first?.contains("留两根主秆，结的果子多一半") == true, "为它找到的那条要拿去写")
        #expect(try await Self.topic(desk, done).rest.together?.first?.passed == ["在阳台上种番茄", "教新手种菜"])
    }

    // MARK: - 没写成、停下、拦住

    @Test("没写成：什么都没改，那一屏摆回来，再交一回能写成；写成了再交一回说交过了；又来一屏的，旧的那屏作废") func putsBack() async throws {
        let model = Desk.Listener("甲"), desk = try await Keep.desk(model, [.write: ["这一页我写不出来"]])
        defer { desk.agent.stop() }
        let tree = try await Self.tree(desk), marks = try E.state(desk)
        let form = try #require(try await desk.keep([1]).form), failed = try await desk.fill(form, ["use": ["u1"]])
        #expect(failed.state == .failed && failed.problem?.contains("模型的回复格式有误") == true && failed.form == form && failed.chosen != nil, "\(failed)")
        #expect(try await Self.tree(desk) == tree, "防：写到一半的留在了里面")
        #expect(try E.state(desk) == marks)

        Keep.plays(model)
        #expect(try await desk.fill(form).state == .done)
        let again = try await desk.handed(form)
        #expect(again.status == 409 && again.body["error"].string == "这一屏已经交过了", "\(again.body)")

        let first = try #require(try await desk.keep([2]).form)
        _ = try await desk.keep([3])
        #expect(try await desk.handed(first).status == 409, "又来了一屏，旧的那屏还能交")
        #expect(try await desk.lines().filter { $0.form != nil }.count == 1)
    }

    @Test("写到一半点停：一样没写进去，那一屏摆回来；正忙着不收第二屏；两件事里有一件没写成，写成的留着，说清是哪件") func stopsHalfway() async throws {
        let model = Desk.Listener("甲"), desk = try await Keep.desk(model)
        defer { desk.agent.stop() }
        let tree = try await Self.tree(desk), form = try #require(try await desk.keep([1]).form)
        model.writes = { Keep.step($0) == .write ? "{" : nil }
        let line: AssistantAPI.Line = try Desk.read(try await desk.handed(form))
        _ = try await desk.until(line.id) { $0.doing?.kind == .page }
        #expect(try await desk.post(AssistantFormAPI.keep, ["items": .array([.int(2)])]).status == 409)
        _ = try await desk.post(AssistantAPI.stop)
        let stopped = try await desk.line(line.id)
        #expect(stopped.state == .stopped && stopped.form == form && stopped.undo == nil, "\(stopped)")
        #expect(try await Self.tree(desk) == tree)

        model.writes = { _ in nil }
        model.answer = { asked in
            if asked.contains("这一页叫「讲种菜」") { return .failure(.init(message: "所选模型的服务暂时出错")) }
            return .success(Keep.usual(Keep.step(asked) ?? .talk, asked))
        }
        let half = try await desk.fill(form, ["use": ["u1", "u2"]])
        #expect(half.state == .done && half.refs.filter { $0.kind == .topic }.map(\.title) == ["阳台种番茄"], "\(half)")
        #expect(half.answer.contains("「讲种菜」没有写成：所选模型的服务暂时出错。"), "\(half.answer)")
    }

    @Test("整理不了的当场说：没有的、废纸篓里的、标了不给看的、知识库里没有这一页、没选模型、一回太多条；哪一样都不记下那一句") func refuses() async throws {
        let model = Desk.Listener("甲"), desk = try await Keep.desk(model), library = desk.agent.agent.library
        defer { desk.agent.stop() }
        _ = try await library.trash(.init(ids: [3], trashed: true))
        _ = try await library.mark(.init(ids: [2], withheld: true))
        func status(_ items: [Int64], _ topic: String? = nil) async throws -> Int {
            try await desk.post(AssistantFormAPI.keep, ["items": .array(items.map { .int($0) }), "topic": topic.map(JSONValue.string) ?? .null]).status
        }
        let gone = try await [status([99]), status([3]), status([1, 2]), status([1], "n0000000000"), status([]), status(Array(1...21))]
        #expect(gone == [404, 404, 409, 404, 400, 400])
        let shown = try #require(try await desk.keep([1]).form).blocks.flatMap { $0.items ?? [] }
        #expect(!shown.contains { $0.id == "x/9902" || $0.id == "x/9903" }, "防：不给看的、废纸篓里的摆了出来：\(shown)")
        _ = try await library.updateAIModels { $0.uses[AIModelAPI.Feature.assistant.rawValue] = nil }
        #expect(try await status([1]) == AssistantAPI.noModelStatus)
        #expect(try await desk.lines().count == 1)
    }

    // MARK: - 补进旧页、叫助手存

    @Test("补进已经有的一页：不再问原因、分类和用在哪；页上原来那句又有人说相反的，标有争议；新的一句进原来那一节；撤了回到原来") func addsToPage() async throws {
        let model = Desk.Listener("甲"), desk = try await Keep.desk(model, [.write: [Keep.page(rows: [Keep.pot])]]), library = desk.agent.agent.library
        defer { desk.agent.stop() }
        let first = try await desk.fill(try #require(try await desk.keep([1]).form), ["with": []]), page = try await Self.topic(desk, first)
        let pot = try #require(page.rest.claims.first), tree = try await Self.tree(desk)
        desk.clock.advance(hours: 1)
        let against = #"{"行":"\#(pot.id)","关系":"相反","说":"两根主秆的，盆要再大","出处":\#(Keep.cite("9902", "留两根主秆，结的果子多一半"))}"#
        Keep.plays(model, [.write: [Keep.page("", rows: [Keep.water], olds: against)]])
        let line = try await desk.keep([3, 2], into: page.id), form = try #require(line.form)
        #expect(line.said == "补进知识库的这一页" && form.blocks.map(\.id) == ["with", "gaps", "page"] && form.send == "补进这一页", "\(form)")
        #expect(form.blocks.last?.pages?.first?.note == "已有的一页，种菜" && form.blocks[0].items?.allSatisfy(\.on) == true, "\(form)")

        let done = try await desk.fill(form), now = try await library.knowledgeTopic(page.id)
        #expect(done.answer.hasPrefix("补好了：2 件事。") && done.refs.first?.key == page.id, "\(done)")
        #expect(now.rest.claims.first { $0.id == pot.id }?.mark == .disputed && now.rest.claims.count == 2 && now.rest.facets.count == 1, "\(now)")
        #expect(now.line == page.line && now.rest.together?.count == 2 && now.rest.history.contains { $0.text.contains("补进 2 条收藏") }, "\(now.rest.history)")
        _ = try await desk.post(AssistantAPI.undo, ["id": .int(done.id)])
        #expect(try await Self.tree(desk) == tree)
        #expect(try await library.knowledgeTopic(page.id).rest.together?.count == 1)
    }

    @Test("页上已经写着的争议，又来一条讲同一件事的：并进原来那处，多出来的一边接在后面，不另写一份；两边页上都有了的不写；撤了回到原来") func joinsClash() async throws {
        let model = Desk.Listener("甲"), desk = try await Keep.desk(model), library = desk.agent.agent.library
        defer { desk.agent.stop() }
        let page = try await Self.topic(desk, try await desk.fill(try #require(try await desk.keep([1]).form))), tree = try await Self.tree(desk)
        func disputed(_ page: Knowledge.Topic) throws -> (claims: [Knowledge.Claim], text: String) {
            let facet = try #require(page.rest.facets.first { $0.name == KnowledgePage.clashes }).id
            return (page.rest.claims.filter { $0.facet == facet }, page.rest.paragraphs.filter { $0.facet == facet }.map(\.text).joined(separator: "\n\n"))
        }
        let was = try disputed(page)
        func side(_ name: String, _ who: String, _ text: String, _ cites: String) -> String { #"{"说":"\#(name)","谁":"\#(who)","句":"\#(text)","出处":\#(cites)}"# }
        let early = side("早打", "阿禾", "苗长到 30 厘米就打掉", Keep.cite("9901", "苗长到三十厘米就打掉侧枝，只留一根主秆"))
        let dry = side("先看天", "Mina", "叶子湿着过夜会生病", Keep.cite("9903", "Wet leaves overnight invite blight", "叶子湿着过夜会招病"))
        let clash = #"{"哪件事":"侧枝该不该打","两边":[\#(early),\#(dry)],"怎么选":"看天"}"#
        Keep.plays(model, [.write: [Keep.page("", rows: [], clash: clash)]])
        desk.clock.advance(hours: 1)
        let done = try await desk.fill(try #require(try await desk.keep([3, 1], into: page.id).form))
        let now = try disputed(try await library.knowledgeTopic(page.id))
        #expect(model.asked.contains { $0.last?.content.contains("早打｜阿禾：") == true }, "页上那处两边各说了什么，写的时候看得到")
        #expect(now.claims.map(\.id) == was.claims.map(\.id) && now.claims.first?.why == "3 条收藏说法相反", "\(now.claims)")
        let sides = now.text.split(separator: "\n").filter { $0.hasPrefix("- ") }
        #expect(sides.count == 3 && sides.last?.hasPrefix("- **先看天**｜Mina：叶子湿着过夜会生病[^") == true && now.text.contains("要果子多留两根"), "\(now.text)")
        _ = try await desk.post(AssistantAPI.undo, ["id": .int(done.id)])
        #expect(try await Self.tree(desk) == tree)
        #expect(try disputed(try await library.knowledgeTopic(page.id)).text == was.text)
    }

    @Test("叫助手「把这条存到知识库」：和点的一样摆一屏；说补进没有的那一页，告诉它没有；规矩里教过怎么写，他说了要存的再提一回") func asksAssistant() async throws {
        let model = Desk.Listener("甲"), desk = try await Keep.desk(model, [.talk: [#"{"do":[{"keep":["x/9901"]}]}"#]])
        defer { desk.agent.stop() }
        let line = try await desk.say("把这条存到知识库", ["item": .int(1)])
        #expect(line.form?.blocks.first?.id == "why" && line.answer.hasPrefix("一份在阳台上种番茄的做法"), "\(line)")
        #expect(model.asked[0].last?.content.contains("他叫你存到知识库的，写") == true)
        Keep.plays(model, [.talk: [#"{"do":[{"keep":["x/9903"],"into":"没开过的页"}]}"#, "知识库里没有这一页。"]])
        #expect(try await desk.say("把第三条补进没开过的页").form == nil)
        #expect(model.asked.last?.last?.content.contains("知识库里没有这一页") == true, "\(String(describing: model.asked.last?.last))")
        #expect(try await desk.lines().filter { $0.form != nil }.map(\.id) == [line.id], "说别的，那一屏还在")
    }

    // MARK: - 整理时的选择

    @Test("删掉「整理时的选择」：那一页上不见了，正文不动；撤得回来；删了满三十天真的删，没满、撤回了的都留着") func forgets() async throws {
        let model = Desk.Listener("甲"), desk = try await Keep.desk(model), library = desk.agent.agent.library
        defer { desk.agent.stop() }
        let done = try await desk.fill(try #require(try await desk.keep([1]).form)), page = try await Self.topic(desk, done)
        func forget() async throws -> String {
            try await KnowledgeTreeTests.change(library, .init(op: .forget, turn: try #require(page.rest.together?.first).turn)).turn
        }
        func left() async throws -> Int? { try await library.knowledgeTopic(page.id).rest.together?.count }
        let gone = try await forget()
        #expect(try await left() == nil)
        #expect(try await library.knowledgeTopic(page.id).rest.claims == page.rest.claims)
        _ = try await KnowledgeTreeTests.change(library, .init(op: .undo, turn: gone))
        desk.clock.advance(days: 40)
        try await library.sweepKeeps()
        #expect(try await left() == 1, "撤回来了的不能真删")
        let now = desk.clock.date
        _ = try await library.withKnowledge { try $0.change(.init(op: .forget, turn: "k1"), at: now).reply }
        desk.clock.advance(days: 29)
        try await library.sweepKeeps()
        #expect(try desk.agent.rows("SELECT id FROM kb_keeps").count == 1)
        desk.clock.advance(days: 2)
        try await library.sweepKeeps()
        #expect(try desk.agent.rows("SELECT id FROM kb_keeps UNION ALL SELECT keep FROM kb_keep_pages").isEmpty)
        await #expect(throws: Rejection.self, "已经删了的再删一回") { _ = try await forget() }
    }
}
