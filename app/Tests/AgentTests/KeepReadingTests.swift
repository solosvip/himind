import Foundation
import Shared
import Testing
@testable import Agent

/// 一起整理时 AI 交来的怎么认（知识库第 42 张）：想的、看收藏的、分他另写的话，和「点的是哪几条」怎么记在聊天里。不开后台，内容是编的。
/// 防：表里没有的原因、分类混进去，编号认错，推荐了两件，他的话被悄悄丢掉、改写。
@Suite struct KeepReadingTests {
    private static func fields(_ json: String) throws -> KeepFields { try #require(KeepFields(reply: json)) }

    private static func material(_ id: String, _ title: String, author: String? = nil) -> ReportMaterial {
        .init(source: .init(key: "x/\(id)", kind: .item, title: title, author: author), page: title, full: title)
    }

    private static func desk(_ heads: [String] = ["9901"]) -> KeepDesk {
        var desk = KeepDesk(heads: heads.map { material($0, "阳台种番茄", author: "阿禾") })
        desk.reasons = [(1, "写作参考"), (2, "照着做"), (3, "好工具")]
        desk.marked = [1]
        desk.names = CategoryNames([(1, "种菜"), (2, "吃的")].map { .init(id: $0.0, name: $0.1, initials: "") })
        (desk.placed, desk.placedByAI) = ([2], [2])
        desk.recent = (1...5).map { .init(key: "x/80\($0)", title: "第\($0)条", day: "2026-11-0\($0)", reasons: []) }
        desk.guides = [.init(id: "d1", name: "种植笔记", text: "只留做法")]
        return desk
    }

    // MARK: - 聊天里记的那一句

    @Test("点的是哪几条、补进哪一页，从记下的那一句认得回来；题目里带着顿号、书名号的也分得开；题目太长的断在标点上") func remembersItems() {
        let items = [("x/1", "番茄、黄瓜《一起种》"), ("web/a.example/番茄", "第二条")].map { (key: $0.0, title: $0.1) }
        let place = KeepWords.place(items, page: ("n0000000001", "阳台种番茄"))
        #expect(KeepWords.keys(in: place)?.items == ["x/1", "web/a.example/番茄"] && KeepWords.keys(in: place)?.topic == "n0000000001", "\(place)")
        #expect(KeepWords.title(in: place) == "番茄、黄瓜《一起种》 等 2 条")
        #expect(KeepWords.keys(in: KeepWords.place([items[1]], page: nil))?.topic == nil)
        #expect(KeepWords.keys(in: "随便说了一句") == nil && KeepWords.keys(in: nil) == nil)
        #expect(KeepWords.brief("种番茄最要紧的是盆够大，别的都好说，水和光照跟着天气走就行") == "种番茄最要紧的是盆够大，别的都好说…", "断在标点上")
        #expect(KeepWords.brief("短的不截") == "短的不截" && KeepWords.sentence("讲怎么浇水") == "讲怎么浇水。" && KeepWords.sentence("行吗？") == "行吗？")
    }

    @Test("一格一格取：数当字、一个字符串当一串、写成「是」的都认；给人看的格子里编号换成名字，太长的截短；照抄的格子不换") func readsFields() throws {
        let one = try Self.fields(#"好的：{"话":"x/9901 说\n得对","数":3,"串":"一个","开":"是","长":"一二三四五六"} 完"#).naming([("x/9901", "阿禾")])
        #expect(one.text("话", most: 20) == "阿禾 说 得对" && one.text("话") == "x/9901 说 得对" && one.text("数") == "3")
        #expect(one.texts("串") == ["一个"] && one.flag("开") && !one.flag("没有") && one.text("长", most: 4) == "一二三…")
        #expect(KeepFields(reply: "我写不出来") == nil)
    }

    // MARK: - 头一问

    private static func thought(_ desk: KeepDesk, _ change: (inout [String: JSONValue]) -> Void = { _ in }) throws -> KeepPlan {
        guard case .object(var raw) = try fields(KeepModel.think).raw else { throw KeepTalk.Miss(why: "样例不是一个 JSON") }
        change(&raw)
        return try KeepThinking(desk: desk).read(KeepFields(.object(raw)))
    }

    @Test("原因、分类只认表里有的，重名、多写的不算；一个都认不出来的照现在的；他自己定过的不动") func labels() throws {
        let plan = try Self.thought(Self.desk()) { $0["原因"] = .array(["照着做", "照着做", "瞎编的", "好工具", "写作参考"].map(JSONValue.string)) }
        #expect(plan.reasons == [2, 3] && plan.shelves == [1], "\(plan)")
        let kept = try Self.thought(Self.desk()) { ($0["原因"], $0["分类"]) = (.array([.string("瞎编的")]), .array([])) }
        #expect(kept.reasons == [1] && kept.shelves == [2] && kept.whyGuess.isEmpty && kept.shelfNote.isEmpty, "\(kept)")
        var his = Self.desk()
        (his.isMarkedByUser, his.placedByAI) = (true, [])
        let same = try Self.thought(his)
        #expect(same.reasons == [1] && same.shelves == [2] && same.shelfNote.isEmpty, "\(same)")
        #expect(try Self.thought(Self.desk(["9901", "9902"])).reasons.isEmpty, "几条一起的不定原因、分类")
    }

    @Test("猜他为什么收要摆凭据：只认单子里真有的，条数由 himind 数；凭据不到两条的不写") func guesses() throws {
        func guess(_ proofs: [String]) throws -> String {
            try Self.thought(Self.desk()) {
                ($0["猜"], $0["凭据讲的"], $0["换原因"]) = (.string("你多半在准备阳台种菜。"), .string("讲种菜"), .string("讲的是怎么种"))
                $0["凭据"] = .array(proofs.map(JSONValue.string))
            }.whyGuess
        }
        #expect(try guess(["x/801", "x/803", "x/803", "x/999"]) == "你多半在准备阳台种菜：最近存的 5 条里，讲种菜的有 2 条。「写作参考」去掉了，讲的是怎么种。")
        #expect(try guess(["x/801", "x/999"]) == "「写作参考」去掉了，讲的是怎么种。", "防：编的编号当凭据")
    }

    @Test("以后做什么事：最多四件，只推荐一件；没说推荐的推头一件；照他写的整理办法要真有那一份；说不用写的不推荐；两样都空着退回去再要") func uses() throws {
        func use(_ text: String, _ more: [String: JSONValue] = [:]) -> JSONValue {
            .object(["事": .string(text), "写成": .string("做法"), "写什么": .string("几步")].merging(more) { _, new in new })
        }
        func read(_ uses: [JSONValue], skip: String = "") throws -> KeepPlan {
            try Self.thought(Self.desk()) { ($0["用处"], $0["不用写"]) = (.array(uses), .string(skip)) }
        }
        let on: [String: JSONValue] = ["推荐": .bool(true)]
        let many = try read([use("一", ["照哪份": .string("「种植笔记」")]), use("二", on), use("三", on), use("四", ["照哪份": .string("没有的")]), use("五")])
        #expect(many.uses.map(\.id) == ["u1", "u2", "u3", "u4"] && many.uses.map(\.suggested) == [false, true, false, false], "\(many.uses)")
        #expect(many.uses.map(\.guide) == ["d1", nil, nil, nil] && many.uses[0].asks == ["一"], "没写找什么的，拿这件事自己去找")
        #expect(try read([use("一"), use("二")]).uses.map(\.suggested) == [true, false])
        let skipped = try read([use("一", on)], skip: "一条过去了的消息")
        #expect(skipped.skip == "一条过去了的消息" && !skipped.uses[0].suggested, "\(skipped)")
        #expect(try read([], skip: "只是一句感慨").uses.isEmpty)
        #expect(throws: KeepTalk.Miss.self) { try read([]) }
        #expect(throws: KeepTalk.Miss.self) { try read([.object(["事": .string("一")])]) }
        #expect(throws: KeepTalk.Miss.self) { try Self.thought(Self.desk()) { $0["内容"] = .string(" ") } }
    }

    // MARK: - 第二问

    @Test("给人看的格子里只写了编号后半截的也换成名字；太短的可能是别的数，不换") func namesBareKeys() throws {
        let one = try Self.fields(#"{"话":"跟1987654321098765432对不上，卖了9902份"}"#).naming([("x/1987654321098765432", "阿禾"), ("x/9902", "老周")])
        #expect(one.text("话", most: 40) == "跟阿禾对不上，卖了9902份", "\(one.text("话", most: 40))")
    }

    @Test("看收藏：没见过的编号、认不得的关系不算，重复的只留头一条；说明里的编号换成名字；接到已有的一页认编号也认名字；主干要表里有") func relates() throws {
        let relating = KeepRelating(desk: Self.desk(), found: [("9902", "老周"), ("9903", "Mina")].map {
            .init(key: "x/\($0.0)", title: "番茄", author: $0.1, text: "")
        }, pages: [.init(id: "n0000000001", name: "番茄 浇水", line: "")], trunks: ["种菜"], home: "吃的")
        let use = KeepPlan.Use(id: "u1", text: "种番茄", makes: "做法", note: "")
        func read(_ ties: String, name: String = "阳台种番茄", into: String = "", trunk: String = "种菜") throws -> KeepPlan.Use {
            try relating.read(Self.fields(
                #"{"用处":[{"号":"u9","收藏":[\#(ties)],"还缺":["一","二","三","四"],"页名":"\#(name)","接到":"\#(into)","放在":"\#(trunk)"}]}"#), [use])[0]
        }
        func tie(_ id: String, _ relation: String, _ note: String = "多讲一样") -> String { #"{"编号":"x/\#(id)","关系":"\#(relation)","说":"\#(note)"}"# }
        let one = try read([tie("9902", "相反", "和 x/9903 说反了"), tie("9902", "补充"), tie("9903", "很像"), tie("777", "补充"),
            tie("9901", "补充")].joined(separator: ","))
        #expect(one.ties == [.init(key: "x/9902", relation: .against, note: "和 Mina 说反了")], "\(one.ties)")
        #expect(one.gaps == ["一", "二", "三"] && one.page == "阳台种番茄" && one.trunk == "种菜" && one.topic == nil, "只有一件的，号写错了也是它")
        #expect(try read("", name: "「番茄浇水」").topic == "n0000000001" && read("", into: "n0000000001").page == "番茄 浇水", "同一样东西不能开出两页")
        #expect(try read("", trunk: "没有的").trunk == "吃的")
        #expect(throws: KeepTalk.Miss.self) { try read("", name: "《》") }
        #expect(throws: KeepTalk.Miss.self) { try relating.read(Self.fields(#"{"用处":[]}"#), [use]) }
    }

    // MARK: - 他另写的话

    private static let plan: KeepPlan = {
        var plan = KeepPlan(heads: ["x/9901"])
        plan.uses = ["种番茄", "教人种菜"].enumerated().map { .init(id: "u\($0.offset + 1)", text: $0.element, makes: "做法", note: "", suggested: $0.offset == 0) }
        return plan
    }()

    private static func heard(_ text: String, _ reply: String, plan: KeepPlan = plan, picked: [String] = []) throws -> KeepNote.Read {
        try KeepNote(desk: desk(), plan: plan, picked: picked, text: text).read(fields(reply))
    }

    @Test("他另写的话：想法要是他的原话，被改写了就用他写的整段；什么都没认出来的当吩咐，不悄悄丢掉；原因、分类只认表里的；号不抄错") func hears() throws {
        #expect(try Self.heard("番茄 要多晒", #"{"想法":"番茄要多晒"}"#).idea == "番茄要多晒", "只差空格的算原话")
        #expect(try Self.heard("番茄要多晒。短点。", #"{"想法":"他认为番茄需要充足光照","吩咐":"短点。"}"#) == .init(idea: "番茄要多晒。短点。", order: "短点。"))
        #expect(try Self.heard("嗯嗯随便", "{}").order == "嗯嗯随便")
        let read = try Self.heard("就写第二件，分类是种菜", #"{"就写":["u2（教人种菜）"],"原因":["没有的"],"分类":["种菜"]}"#)
        #expect(read == .init(named: ["u2"], shelves: [1]), "\(read)")
        #expect(try Self.heard("不要了", #"{"不写":"是"}"#).skips)
        let other = try Self.heard("我想写篇文章", #"{"另写":{"事":"写一篇讲种菜的文章"}}"#).other
        #expect(other == .init(id: "own", text: "写一篇讲种菜的文章", makes: "做法", note: "写一篇讲种菜的文章", asks: ["写一篇讲种菜的文章"]), "\(String(describing: other))")
        var old = Self.plan
        old.topic = "n0000000001"
        #expect(try Self.heard("不要了", #"{"不写":true,"就写":["u1"]}"#, plan: old) == .init(order: "不要了"), "补旧页的没有「不用写」「另写」")
        #expect(!KeepNote(desk: Self.desk(), plan: old, picked: [], text: "好").ask().contains("「另写」"))
    }

    @Test("照他的话改要写的：说的是哪件就写哪件；说另一件的，没点的推荐那件不写；说不用写的都不写；改了分类的算他自己动过") func follows() {
        func job(_ use: [String], _ read: KeepNote.Read) -> KeepJob {
            var job = KeepJob(plan: Self.plan, picks: .init(picks: ["use": use, "kind": ["2"]], text: "一句话"))
            job.hear(read, [])
            return job
        }
        let own = KeepPlan.Use(id: "own", text: "写文章", makes: "例子", note: "")
        #expect(job([], .init(order: "短点")).uses.map(\.id) == ["u1"], "没点的照推荐写")
        #expect(job([], .init(named: ["u2"])).uses.map(\.id) == ["u2"] && job([], .init(other: own)).uses.map(\.id) == ["own"])
        #expect(job(["u2"], .init(other: own)).uses.map(\.id) == ["u2", "own"], "他点着的照写")
        #expect(job(["u1"], .init(skips: true)).uses.isEmpty && job(["u1"], .init(skips: true)).passed == ["种番茄", "教人种菜"])
        let moved = job([], .init(shelves: [1])).picks
        #expect(moved.picks["kind"] == ["1"] && moved.touched("kind") && moved.picks["why"] == nil, "一屏上没摆的那块不改")
    }

    @Test("听得出他要存进知识库：换着说法都算；问有没有、问怎么用、说自动存的不算；单子上的编号要带来源，一回最多这么多条") func hearsKeeping() {
        for one in ["番茄那几条存到知识库", "把这条放进知识库里", "整理到知识库", "这篇沉淀进我的知识库吧"] { #expect(AssistantOrder.asksKeeping(one), "\(one)") }
        for one in ["知识库里有讲番茄的吗", "存到知识库以后怎么用？", "以后新收的自动读进知识库", "这条讲了什么"] { #expect(!AssistantOrder.asksKeeping(one), "\(one)") }
        #expect(AssistantOrder(#"{"do":[{"keep":["x/9901","x/9901"],"into":" 阳台种番茄 "}]}"#) == .keep(.init(keys: ["x/9901"], into: "阳台种番茄")))
        let many = (0...AssistantFormAPI.mostItems).map { #""x/\#($0)""# }.joined(separator: ",")
        for (order, why) in [(#""第一条""#, "编号"), (many, "最多整理")] {
            let read = AssistantOrder(#"{"do":[{"keep":[\#(order)]}]}"#)
            if case .broken(let told) = read { #expect(told.contains(why), "\(told)") } else { Issue.record("\(read)") }
        }
    }

    // MARK: - 写完说的那一句

    @Test("写完说的那一句：几件事、几处相反、几行没写、哪一页没写成、哪一页本来就有；只改了原因、分类的也说清") func tells() {
        func page(_ name: String, _ topic: String?, old: Bool = false, rows: Int = 1) -> KeepSaid.Page {
            .init(name: name, draft: .init(line: "", sections: [.init(name: "节", rows: (0..<rows).map { .init(text: "\($0)") })]), isOld: old, topic: topic)
        }
        #expect(KeepSaid().text == "没有写进知识库。")
        var said = KeepSaid(pages: [page("甲", "n0000000001", rows: 3), page("乙", nil, old: true)], failed: [("丙", "模型没有回")], dropped: 2)
        #expect(said.text == "写好了：3 件事。有 2 行和原文对不上，没有写进去。「乙」上已经都有了，没有新的要写。「丙」没有写成：模型没有回。[[n0000000001]]", "\(said.text)")
        said = .init(pages: [page("甲", "n0000000001", old: true)])
        #expect(said.text == "补好了：1 件事。[[n0000000001]]")
    }
}
