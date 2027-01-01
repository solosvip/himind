import Foundation
import Shared
import Testing
@testable import Agent

/// 写好的一页怎么认、怎么逐行核对（知识库第 42 张）；和「收藏里又有几条相关的」。内容是编的。
/// 防：编的原话、编的数写进知识库；英文原话不带中文意思；节名占了页上另有用处的名字；一行不对就整页不要。
@Suite struct KeepWritingTests {
    typealias Keep = KeepModel

    private static let materials = KeepModel.tweets.prefix(3).map { id, _, name, text in
        ReportMaterial(source: .init(key: "x/\(id)", kind: .item, title: text, author: name), page: text, full: text)
    }

    private static func writing(old: KeepWriting.Old? = nil) -> KeepWriting {
        .init(use: .init(id: "u1", text: "在阳台上种番茄", makes: "做法", note: "几步", page: "阳台种番茄"), told: "做法", materials: materials, old: old)
    }

    private static func draft(_ json: String, old: KeepWriting.Old? = nil) throws -> KeepDraft { try writing(old: old).read(#require(KeepFields(reply: json))) }

    /// 只有这几行的一页，核对下来：留着哪几行、没对上的各是为什么
    private static func checked(_ rows: [String], more: String = "") throws -> (draft: KeepDraft, why: [String]) {
        let (draft, faults) = KeepCheck(writing()).run(try draft(Keep.page(rows: rows, clash: more)))
        return (draft, faults.map(\.why))
    }

    // MARK: - 认

    @Test("同一节写了两回的并成一节；节名占了「有争议」「拿去用」这几个名字的换掉；空行不要；表里少一格的补空的") func reads() throws {
        func section(_ name: String, _ rows: [String]) -> String { #"{"节":"\#(name)","行":[\#(rows.joined(separator: ","))]}"# }
        let table = #"{"节":"水量","头":["天气","浇几回"],"行":[{"格":["晴天","一回"],"出处":\#(Keep.cite("9901", "一次浇透"))},{"格":["阴天"],"出处":[]},{"格":["",""]}]}"#
        let rows = [section("浇水", [Keep.water]), section("「有争议」", [Keep.pot]), section("浇水", [Keep.pot, Keep.row("空的", "", "[]")])]
        let draft = try Self.draft(#"{"一句":"盆要大。","节":[\#(rows.joined(separator: ","))],"表":[\#(table)],"原图":["x/9902","x/777"],"没写进来":[{"什么":"《搬家》"}]}"#)
        #expect(draft.sections.map(\.name) == ["浇水", "基本情况"] && draft.sections[0].rows.map(\.label) == ["什么时候浇", "花盆"], "\(draft.sections)")
        #expect(draft.tables.first?.rows.map(\.cells) == [["晴天", "一回"], ["阴天", ""]] && draft.shots == ["x/9902"], "\(draft)")
        #expect(draft.left == [.init(title: "搬家", why: "")] && draft.handy == nil && draft.line == "盆要大")
    }

    @Test("「一句」空着、一行都没有的退回去再要；补旧页时「一句」可以空着，旧的那几行只认页上真有的编号") func asksAgain() throws {
        #expect(throws: KeepTalk.Miss.self) { try Self.draft(Keep.page("", rows: [Keep.pot])) }
        #expect(throws: KeepTalk.Miss.self) { try Self.draft(Keep.page(rows: [])) }
        let old = KeepWriting.Old(id: "n0000000001", name: "阳台种番茄", body: "s0000000001 盆要大", claims: ["s0000000001"])
        func was(_ id: String, _ relation: String) -> String { #"{"行":"\#(id)","关系":"\#(relation)","说":"换季以后不算","出处":\#(Keep.cite("9902", "留两根主秆"))}"# }
        let more = [was("s0000000001", "过时"), was("s0000000009", "一样"), was("s0000000001", "差不多")].joined(separator: ",")
        #expect(try Self.draft(Keep.page("", rows: [], olds: more), old: old).olds.map(\.was) == [.init(claim: "s0000000001", relation: .ended)])
        #expect(throws: KeepTalk.Miss.self) { try Self.draft(Keep.page("", rows: []), old: old) }
        #expect(Self.writing(old: old).ask(["一", "二", "三"]).contains("s0000000001 盆要大") && !Self.writing().ask(["一", "二", "三"]).contains("「旧的」"))
    }

    @Test("补旧页：「哪件事」照抄页上争议的名字，一边也收，别的照旧要两边；引着同一句的认作同一处，页上有了的那边不要，一边新的都没有就不写") func joins() throws {
        let there = KeepClash(claim: "s0000000007", about: "侧枝打不打", quotes: [.init(key: "x/9901", text: "苗长到三十厘米就打掉侧枝，只留一根主秆")])
        var old = KeepWriting.Old(id: "n0000000001", name: "阳台种番茄", body: "s0000000007 侧枝打不打", claims: ["s0000000007"])
        #expect(!Self.writing(old: old).ask(["一", "二", "三"]).contains("不另写一份"))
        old.clashes = [there]
        #expect(Self.writing(old: old).ask(["一", "二", "三"]).contains("不另写一份"))
        func side(_ id: String, _ quote: String) -> String { #"{"说":"\#(id)","谁":"某人","句":"\#(quote)","出处":\#(Keep.cite(id, quote))}"# }
        func merged(_ about: String, _ sides: [String]) throws -> [KeepDraft.Clash] {
            let clash = #"{"哪件事":"\#(about)","两边":[\#(sides.joined(separator: ","))],"怎么选":""}"#
            let draft = try Self.draft(Keep.page("", rows: [Keep.pot], clash: clash), old: old)
            return KeepCheck(Self.writing(old: old)).run(draft).draft.merged(into: old.clashes).clashes
        }
        let early = side("9901", "苗长到三十厘米就打掉侧枝"), late = side("9902", "番茄侧枝不用急着打")
        #expect(try merged("「侧枝打不打」", [late]).map { [$0.joins, $0.sides.first?.label] } == [["s0000000007", "9902"]])
        #expect(try merged("要不要打侧枝", [late]).isEmpty)
        #expect(try merged("要不要打侧枝", [early, late]).map { [$0.joins] + $0.sides.map(\.label) } == [["s0000000007", "9902"]])
        #expect(try merged("侧枝打不打", [early]).isEmpty)
        #expect(try merged("留几根", [late, side("9902", "留两根主秆")]).map(\.joins) == [nil])
        #expect(KeepClash.joined("**头**\n\n- 甲\n- 乙\n\n怎么选", ["- 丙"]) == "**头**\n\n- 甲\n- 乙\n- 丙\n\n怎么选" && KeepClash.joined("用户改成了一段话", ["- 丙"]) == nil)
    }

    // MARK: - 核对

    @Test("原话要真在那一条里：编的退回去；抄对了编号写错的认真在的那条；几处里有一处对得上就留着那一处") func quotes() throws {
        let (draft, why) = try Self.checked([
            Keep.row("编的", "早上浇", Keep.cite("9901", "每天浇三遍")), Keep.row("写错编号", "只留一根主秆", Keep.cite("9902", "只留一根主秆")),
            Keep.row("没写出处", "早上浇", "[]"), Keep.row("没有这条", "早上浇", Keep.cite("777", "早上浇")),
            Keep.row("有一处对", "一次浇透", Keep.cite("9901", "一次浇透").dropLast() + "," + Keep.cite("9902", "编的一句").dropFirst()),
        ])
        #expect(why.count == 3 && why[0].contains("x/9901 里没有这一句原话「每天浇三遍」") && why[1] == "没有写出处" && why[2].contains("材料里没有编号 x/777"), "\(why)")
        #expect(draft.sections[1].rows[0].cites.map(\.key) == ["x/9901"] && draft.sections[4].rows[0].cites.count == 1, "\(draft)")
    }

    @Test("数要在写着的出处里找得到；英文的原话要带中文意思，中文的不用；「拿去用」里的数也查") func figures() throws {
        let (draft, why) = try Self.checked([
            Keep.row("花盆", "口径 40 厘米起", Keep.cite("9901", "花盆口径三十厘米起")), Keep.pot, Keep.row("浇水", "早上浇", Keep.cite("9903", "Water tomatoes in the morning")),
            Keep.row("侧枝", "早点打", Keep.cite("9901", "苗长到三十厘米就打掉侧枝", "多写了意思")),
        ])
        #expect(why.count == 2 && why[0].contains("40") && why[1].contains("不是中文，要写「意思」"), "\(why)")
        #expect(draft.sections[3].rows[0].cites[0].sense.isEmpty, "中文的原话不用写意思")
        let check = KeepCheck(Self.writing())
        #expect(check.unknown(in: .init(title: "单子", note: "", text: "盆 30 厘米")).isEmpty
            && !check.unknown(in: .init(title: "单子", note: "", text: "施肥 800 克")).isEmpty)
    }

    @Test("退回去重写：只说没对上的几行；重写了的换上，没提到的、写了「删」的去掉，别的不动；相反的只剩一边，那一件就不写了") func rewrites() throws {
        let wrong = Keep.cite("9901", "编的一句"), whole = try Self.draft(Keep.page(rows: [
            Keep.pot, Keep.row("一", "早上浇", wrong), Keep.row("二", "晚上浇", wrong), Keep.row("三", "中午浇", wrong),
        ], clash: Keep.clash.replacing("留两根主秆，结的果子多一半", with: "编的一句")))
        let check = KeepCheck(Self.writing()), (sent, faults) = check.run(whole), asked = KeepCheck.redo(sent, faults, ["800 克"])
        #expect(faults.count == 4 && asked.contains("1. 一：早上浇") && !asked.contains("花盆：") && asked.contains("800 克在材料里找不到"), "\(asked)")
        let again = #"{"改":[{"行":1,"句":"早上浇，晚上不浇","出处":\#(Keep.cite("9903", "never at night", "晚上绝不浇"))},{"行":"第 2 行","删":"是"}],"拿去用":"盆要大"}"#
        let (draft, left) = check.run(KeepCheck.redone(sent, faults, try #require(KeepFields(reply: again))))
        #expect(left.isEmpty && draft.sections.map { $0.rows[0].text } == ["口径 30 厘米起", "早上浇，晚上不浇"] && draft.clashes.isEmpty, "\(draft)")
        #expect(draft.sections[1].rows[0].label == "一", "没重写名字的照原来的")
    }

    @Test("「拿去用」在库里的写法认得回来，里头带着代码块的也行；用户改得认不出的当一段普通的字") func handy() throws {
        for (title, note, text) in [("清单", "照着勾", "一\n\n二"), ("清单", "", "```\n代码\n```"), ("交代单", "发给 AI", "第一行\n- 第二行")] {
            let back = try #require(KnowledgePage.handed(KnowledgePage.handed(title, note, text)))
            #expect(back.title == title && back.note == note && back.text == text, "\(back)")
        }
        #expect(KnowledgePage.handed("他自己写的一段") == nil)
    }

    // MARK: - 收藏里又有几条相关的

    @Test("整理以后又存了讲同一件事的：打开那一页算一回，写得出是哪几条；整理以前存的、不相干的、废纸篓里的不算") func tellsMore() async throws {
        let clock = TestClock(), ready = try await SemanticSearchTests.Ready.start(concepts: ["番茄": 0, "侧枝": 0, "搬家": 1], clock: clock)
        defer { ready.stop() }
        let library = ready.agent.agent.library
        func save(_ id: String, _ text: String) async throws {
            clock.advance(seconds: 60)
            try await KnowledgeLibraryTests.keep(library, id, text)
        }
        try await save("9901", "阳台种番茄，盆要大")
        try await save("9902", "番茄侧枝早点打")
        clock.advance(seconds: 60)
        var plan = KeepPlan(heads: ["x/9901"])
        plan.told = "一份种番茄的做法。"
        plan.uses = [.init(id: "u1", text: "在阳台上种番茄", makes: "做法", note: "", suggested: true, page: "种番茄", trunk: "种菜")]
        try await library.openKeep(try await library.hearKeep([1], topic: nil).id, plan)
        let sheet = try await library.keepSheet(1)
        var draft = KeepDraft(line: "盆要大", sections: [.init(name: "花盆", rows: [.init(text: "盆要大", cites: [.init(key: "x/9901", quote: "盆要大", sense: "")])])])
        draft.sections[0].rows[0].cites[0].kept = QuoteFinder("阳台种番茄，盆要大").kept("盆要大")
        let turn = KeepTurn(form: 1, line: 1, told: plan.told, offered: [], passed: [], picks: .init(picks: [:]), model: "甲")
        let made = try await library.finishKeep(sheet, [.init(use: plan.uses[0], draft: draft, keys: ["x/9901"], left: [])], idea: "", turn)
        let page = try #require(made.pages.first ?? nil)
        func more() async throws -> [Int64]? {
            try WindowAPI.decoder.decode(Knowledge.Topic.self, from: try await ready.agent.get("\(KnowledgeAPI.topic)?id=\(page)").data).rest.more
        }
        #expect(try await more() == nil)
        try await save("9903", "番茄要多晒太阳")
        try await save("9904", "搬家时书装小箱")
        try await save("9905", "番茄怎么留种")
        _ = try await library.trash(.init(ids: [5], trashed: true))
        try await SemanticSearchTests().settled(ready.agent)
        var found: [Int64]?
        for _ in Patience() {
            found = try await more()
            if found != nil { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(found == [3], "\(String(describing: found))")
    }
}
