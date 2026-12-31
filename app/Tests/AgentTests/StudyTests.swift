import Foundation
import Shared
import Testing
@testable import Agent

// 每存一条，自己读一遍，写进知识树（知识库第 15 张）：像插件那样存一条，什么都不点，后台自己读、自己写；用假的模型。内容全是编的。
@Suite struct StudyTests {
    typealias Model = StudyModel
    typealias Fact = StudyModel.Fact
    typealias Walk = SettlerTests

    static let warm = Fact(says: "手冲水温提到 92 度就不酸了", label: "水温", short: "92 度，不酸", event: "改用 92 度")
    static let finer = Fact(says: "两分钟就滴完的磨细一格", section: "粗细"), paper = Fact(says: "滤纸先用热水冲一遍", section: "滤纸")
    /// 又说了一遍、改了、一条讲两样
    static let same = Fact(says: "手冲觉得酸，烧到 92 度就好", old: warm.says)
    static let hotter = Fact(says: "手冲 92 度还是酸，换成 94 度才行", text: "手冲水温要到 94 度才不酸", short: "94 度才不酸", old: warm.says, how: .changed)
    static let both = Fact(says: "小林手冲用的是细嘴壶", on: ["手冲咖啡", "小林"], section: "器具", short: "细嘴壶")
    static let facts = [warm, finer, paper, same, hotter, both]
    static let pages = [Model.Page(name: "手冲咖啡", aliases: ["手冲", "pour over"], what: "用滤纸和热水慢慢冲的一种咖啡"),
                        Model.Page(name: "小林", what: "写咖啡的人", under: "咖啡师")]

    struct Run {
        let agent: TestAgent
        let model: Model
        let clock: TestClock

        var library: Library { agent.agent.library }
        var settler: Settler { agent.agent.settler }
    }

    /// 新的资料库里先有一根主干「咖啡」，开着「每存一条，自己读一遍」。rest 是用户改完多久才接着写，calm 是刚存的歇多久再读
    static func start(_ model: Model = Model(facts, pages: pages), on: Bool = true, settles: Bool = true, rest: TimeInterval = 0,
                      calm: TimeInterval = 0) async throws -> Run {
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock, localAskers: { id, _ in id == "fake0" ? model : nil }, settlePace: .init(rest: rest, calm: calm))
        let run = Run(agent: agent, model: model, clock: clock)
        for feature in settles ? ["knowledgeSplit", "knowledgeSettle"] : ["knowledgeSplit"] { try await use(run, feature, "fake0") }
        _ = try await run.library.withKnowledge { try $0.change(.init(op: .create, kind: .trunk, name: "咖啡"), at: clock.date).reply }
        if on { try await turn(run, true) }
        return run
    }

    static func use(_ run: Run, _ feature: String, _ model: String) async throws {
        let set = try await run.agent.post(AIModelAPI.use, .object(["feature": .string(feature), "model": .string(model)]), origin: nil)
        #expect(set.status == 200, "\(set.body)")
    }

    static func turn(_ run: Run, _ on: Bool) async throws {
        let state = try await act(run, .init(action: on ? .on : .off))
        #expect(state.on == on, "\(state)")
    }

    /// 窗口点的那几样；回点完以后的样子
    @discardableResult
    static func act(_ run: Run, _ act: Knowledge.StudyAct) async throws -> Knowledge.StudyState {
        let asked = try JSONDecoder().decode(JSONValue.self, from: WindowAPI.encoder.encode(act))
        let reply = try await run.agent.post(KnowledgeAPI.study, asked, origin: nil)
        #expect(reply.status == 200, "\(reply.body)")
        return try WindowAPI.decoder.decode(Knowledge.StudyState.self, from: reply.data)
    }

    static func state(_ run: Run) async throws -> Knowledge.StudyState {
        try WindowAPI.decoder.decode(Knowledge.StudyState.self, from: try await run.agent.get(KnowledgeAPI.study).data)
    }

    /// 存一条，等它读完
    static func keep(_ run: Run, _ id: String, _ says: [String], by: (handle: String, name: String) = Walk.lin) async throws {
        try await save(run, id, says, by: by)
        await settle(run)
    }

    static func save(_ run: Run, _ id: String, _ says: [String], by: (handle: String, name: String) = Walk.lin) async throws {
        let tweet = FakeTweets.tweet(id, handle: by.handle, name: by.name, text: says.joined(separator: "。") + "。")
        _ = try await run.library.collect(try FakeTweets.capture(FakeTweets.collect(root: id, [tweet])))
    }

    static func settle(_ run: Run) async {
        await run.settler.wake()
        await run.settler.idle()
    }

    /// 叫这个名字的那一页，没有是 nil
    static func page(_ run: Run, _ name: String) async throws -> Knowledge.Topic? {
        let id = try run.agent.rows("SELECT id FROM kb_nodes WHERE kind = 'topic' AND gone_at IS NULL AND name = '\(name)'").first?.first?.text
        guard let id else { return nil }
        return try await run.library.knowledgeTopic(id)
    }

    /// 那一页上的几句
    static func texts(_ run: Run, _ name: String) async throws -> [String] { try await page(run, name)?.claims.map(\.text) ?? [] }

    static func names(_ run: Run) throws -> [String] {
        try run.agent.rows("SELECT name FROM kb_nodes WHERE kind = 'topic' AND gone_at IS NULL ORDER BY rowid").compactMap { $0[0].text }
    }

    static func recent(_ run: Run) async throws -> [Knowledge.Recent.Row] { try await run.library.withKnowledge { try $0.recent(offset: 0, limit: 50).rows } }

    /// 撤掉最近那一回
    static func undo(_ run: Run) async throws {
        let last = try #require(try await recent(run).first { $0.canUndo })
        try await run.library.withKnowledge { _ = try $0.undo(last.id, at: TestAgent.now) }
        await settle(run)
    }

    /// 不问 AI，照假模型会写的那样直接写进树（别的检查要一棵这样长出来的树时用）。回头一页的号
    @discardableResult
    static func write(_ library: Library, _ id: String, _ facts: [Fact]) async throws -> String {
        let key = try await KnowledgeLibraryTests.keep(library, id, facts.map(\.says).joined(separator: "。"))
        let item = try #require(try await library.extractItem(key)), source = try await library.studySource(item)
        if try await library.withKnowledge({ try $0.shape.trunks().isEmpty }) {
            _ = try await library.withKnowledge { try $0.change(.init(op: .create, kind: .trunk, name: "咖啡"), at: TestAgent.now).reply }
        }
        let known = try await library.withKnowledge { try $0.names().first { $0.name == "手冲咖啡" }?.page }
        var draft = StudyDraft()
        draft.show(try await library.knowledgePast(pages: known.map { [$0] } ?? [], best: []))
        var answer = StudyAnswer()
        if known == nil { answer.things = [.init(id: "新1", name: "手冲咖啡", what: "用滤纸和热水慢慢冲的一种咖啡", under: "咖啡")] }
        answer.claims = facts.enumerated().map { index, fact in
            let spot = StudyAnswer.Spot(page: known == nil ? "新1" : "t1", section: fact.section, short: fact.short)
            return .init(id: "a\(index)", text: fact.says, since: fact.since, quote: fact.says, spots: [spot])
        }
        draft.take(answer, QuoteFinder(source.quotable), saved: source.saved)
        let written = draft, from = KnowledgeStore.Studied(item: item, author: "小林", text: source.quotable)
        return try await library.withKnowledge { store in
            _ = try store.study(written, from: from, model: "编的模型", at: TestAgent.now) { _ in }
            return try store.names().first { $0.name == "手冲咖啡" }?.page ?? ""
        }
    }

    static func outcomes(_ run: Run) throws -> [String] {
        try run.agent.rows("SELECT outcome FROM kb_studied ORDER BY item").compactMap { $0[0].text }
    }

    static func report(_ run: Run) throws -> Library.StudyReport {
        let row = try #require(try run.agent.rows("SELECT report FROM kb_studied ORDER BY item DESC LIMIT 1").first)
        return try #require(KnowledgeStore.read(Library.StudyReport.self, row[0]))
    }

    /// 走一步，看完，再撤回去：和这一步以前一模一样，树没断过，也不再自己读一遍
    static func step(_ run: Run, _ id: String, _ facts: [Fact], by: (handle: String, name: String) = Walk.mu,
                     _ look: () async throws -> Void) async throws {
        let before = try await KnowledgeTreeTests.snapshot(run.library)
        try await keep(run, id, facts.map(\.says), by: by)
        #expect(try await KnowledgeTreeTests.broken(run.library).isEmpty)
        try await look()
        let asked = run.model.asked
        try await undo(run)
        #expect(try await KnowledgeTreeTests.broken(run.library).isEmpty)
        let after = try await KnowledgeTreeTests.snapshot(run.library)
        #expect(after == before, "多了 \(after.subtracting(before))，少了 \(before.subtracting(after))")
        #expect(run.model.asked == asked, "撤了的不再读")
    }

    // MARK: - 走一遍

    @Test("新开一页、补进已有的页、改旧的、一条放进两页，各走一遍；每一份收藏下面是它自己的原话；撤掉以后和原来一模一样")
    func wholeWay() async throws {
        let run = try await Self.start()
        defer { run.agent.stop() }
        try await Self.keep(run, "101", [Self.warm, Self.finer, Self.paper].map(\.says))
        #expect(run.model.asked == "读", "\(run.model.asked)")
        #expect(try Self.outcomes(run) == ["read"])
        let first = try #require(try await Self.page(run, "手冲咖啡"))
        #expect(first.path.map(\.name) == ["咖啡"] && first.facets.map(\.name) == ["水温", "粗细", "滤纸"], "\(first.path) \(first.facets)")
        #expect(first.claims.map(\.text) == [Self.warm, Self.finer, Self.paper].map(\.says))
        #expect(first.claims.allSatisfy { $0.mark == .single && $0.why == "仅小林一处来源" }, "\(first.claims.map(\.why))")
        let support = try #require(first.claims.first?.supports.first)
        #expect(support.item == "x/101" && support.quotes.map(\.text) == [Self.warm.says] && support.onTree == true && support.from == .author, "\(support)")
        let placed = try run.agent.rows("SELECT label, short, event FROM kb_places ORDER BY rowid LIMIT 1")
        #expect(placed == [[.text("水温"), .text("92 度，不酸"), .text("改用 92 度")]])
        #expect(try run.agent.rows("SELECT name, said FROM kb_aliases ORDER BY rowid") == [[.text("手冲"), .integer(1)], [.text("pour over"), .integer(0)]],
                "没有材料这么叫过的记一笔")
        let told = try #require(try await Self.recent(run).first)
        #expect(told.item?.key == "x/101" && told.entry == nil && told.did.map(\.text) == ["新建这一页，3 句"], "\(told)")

        try await Self.step(run, "102", [Self.same]) {
            let claim = try #require(try await Self.page(run, "手冲咖啡")?.claims.first)
            #expect(claim.mark == .confirmed && claim.supports.map(\.item) == ["x/101", "x/102"], "\(claim)")
            #expect(claim.supports.map { $0.quotes.map(\.text) } == [[Self.warm.says], [Self.same.says]], "各有各的原话")
            #expect(claim.why.contains("小林") && claim.why.contains("阿木"), "\(claim.why)")
            #expect(try await Self.recent(run).first?.did.map(\.text) == ["「\(Self.warm.says)」又有一处这么说"])
        }
        try await Self.step(run, "103", [Self.hotter]) {
            let claims = try #require(try await Self.page(run, "手冲咖啡")).claims
            #expect(claims.count == 3 && !claims.contains { $0.text == Self.warm.says }, "旧的划掉了：\(claims.map(\.text))")
            let new = try #require(claims.first { $0.text == Self.hotter.text })
            #expect(new.supports.map { $0.quotes.map(\.text) } == [[Self.hotter.says], [Self.warm.says]], "这一份在头一个，旧的那份还在下面，各有各的原话")
            #expect(new.supports.map(\.relation) == [.same, .adds] && new.mark == .single && new.why == "仅阿木一处来源", "旧的那份没这么说，不算两处：\(new)")
            #expect(try run.agent.rows("SELECT state, until, became, because FROM kb_claims WHERE text = '\(Self.warm.says)'")
                    == [[.text("changed"), .text("2026-11-09"), .text(new.id), .text("新的这份说了")]])
            #expect(try run.agent.rows("SELECT label, short FROM kb_places WHERE claim = '\(new.id)'") == [[.text("水温"), .text("94 度才不酸")]], "小名字照旧")
            #expect(try await Self.recent(run).first?.did.map(\.text) == ["改了「水温」：94 度才不酸"])
        }
        try await Self.step(run, "104", [Self.both]) {
            let one = try #require(try await Self.page(run, "小林"))
            #expect(one.path.isEmpty && one.claims.map(\.text) == [Self.both.says], "只有一句，没有「咖啡师」这一处：先不上树")
            #expect(try await Self.page(run, "手冲咖啡")?.claims.count == 4)
            #expect(try run.agent.rows("SELECT COUNT(*) FROM kb_claims WHERE text = '\(Self.both.says)'") == [[.integer(1)]], "一句话只有一份")
        }
        #expect(run.model.asked == "读读读跟读", "旧的改了，多看一遍靠着它的：\(run.model.asked)")
    }

    @Test("一份材料让它看出库里两页是同一样：合成一页，名字、别的叫法、说法都跟过去；撤掉以后还是两页") func joins() async throws {
        let press = Fact(says: "法压壶泡四分钟", on: ["法压壶"], section: "时间"), filter = Fact(says: "法式滤压壶要用粗粉", on: ["法式滤压壶"], section: "粗细")
        let told = Fact(says: "法压壶就是法式滤压壶", on: ["法压壶"], section: "叫法")
        let model = Model([press, filter, told]) { kind, nth in
            guard kind == .read, nth == 3 else { return .usual }
            return .edits { reply, seen in
                reply.joins = [.object(["留": .string(seen.page("法压壶") ?? "没给它看"), "并进来": .string(seen.page("法式滤压壶") ?? "没给它看"),
                                        "凭什么": .string("原文说是同一样")])]
            }
        }
        let run = try await Self.start(model)
        defer { run.agent.stop() }
        try await Self.keep(run, "101", [press.says])
        try await Self.keep(run, "102", [filter.says], by: Walk.mu)
        #expect(try Self.names(run) == ["法压壶", "法式滤压壶"])
        try await Self.step(run, "103", [told]) {
            #expect(try Self.names(run) == ["法压壶"])
            let page = try #require(try await Self.page(run, "法压壶"))
            #expect(Set(page.claims.map(\.text)) == [press.says, filter.says, told.says] && page.facets.count == 3, "\(page.claims)")
            #expect(try run.agent.rows("SELECT name FROM kb_aliases WHERE gone_at IS NULL AND name = '法式滤压壶'").count == 1)
            #expect(try await Self.recent(run).first?.did.first?.text == "合并「法式滤压壶」")
        }
    }

    @Test("归在别的页下面的：够三条才上树，跟着挂在那一页底下；树上的数、主干那一页都连它一起数") func under() async throws {
        let peel = (1...3).map { Fact(says: "陈皮手冲的第\($0)条做法", on: ["陈皮手冲"], section: "做法") }
        let run = try await Self.start(Model(Self.facts + peel, pages: Self.pages + [.init(name: "陈皮手冲", under: "手冲咖啡")]))
        defer { run.agent.stop() }
        func tree() async throws -> Knowledge.Tree { try await run.library.withKnowledge { try $0.tree(.gmt, now: TestAgent.now) } }
        try await Self.keep(run, "101", [Self.warm.says, Self.finer.says])
        #expect(try await tree().trunks.first?.topics == 0, "两条，先不上树")
        #expect(try await KnowledgeFindTests.find(run.agent, "磨细一格").claims.count == 1, "照样搜得到")
        try await Self.keep(run, "102", [Self.paper.says, "手冲咖啡的另一篇"] + peel.map(\.says))
        let shown = try await tree(), trunk = try #require(shown.trunks.first)
        #expect(trunk.topics == 2, "\(trunk)")
        let peelPage = try #require(try await Self.page(run, "陈皮手冲")), brewPage = try #require(try await Self.page(run, "手冲咖啡"))
        #expect(peelPage.path.map(\.name) == ["咖啡"] && peelPage.above?.map(\.name) == ["手冲咖啡"] && peelPage.below == nil)
        #expect(brewPage.above == nil && brewPage.below?.map(\.name) == ["陈皮手冲"])
        let branch = try await run.library.withKnowledge { try $0.branch(trunk.id, rows: 6) }
        #expect(branch.groups.flatMap(\.rows).map { [$0.name] + ($0.below ?? []).map(\.name) } == [["手冲咖啡", "陈皮手冲"]], "归在它下面的写在那一行里：\(branch.groups)")
        #expect(branch.groups.map(\.topics) == [1] && branch.node.topics == 2)
        #expect(try await KnowledgeTreeTests.broken(run.library).isEmpty)
    }

    // MARK: - 核对

    @Test("原话对不上的那一条不收，别的照收，记着丢了哪几条、为什么；退回去的那一问写着哪里不对") func wrongQuote() async throws {
        let made = Fact(says: "编出来的一句", on: ["手冲咖啡"])
        let model = Model(Self.facts) { _, _ in
            .edits { reply, seen in
                let page = reply.claims.first?["放在"].array?.first?["页"].string ?? ""
                reply.claims.append(Model.said("a9", made, [Model.spot(page, made)]))
            }
        }
        let run = try await Self.start(model)
        defer { run.agent.stop() }
        try await Self.keep(run, "101", [Self.warm.says])
        #expect(run.model.asked == "读读" && run.model.asked(.read).last?.contains("说法 a9 的原话在这份里找不到，要一字不差地抄这份里连着的一小段") == true)
        let again = try #require(run.model.asked(.read).last?.components(separatedBy: "\n<上一回>\n").last)
        #expect(again.contains("编出来的一句") && !again.contains(Self.warm.says), "只带不对的那一条：\(again)")
        #expect(try await Self.page(run, "手冲咖啡")?.claims.map(\.text) == [Self.warm.says])
        #expect(try Self.report(run).dropped == ["「编出来的一句」：原话在原文中找不到"])
    }

    @Test("新开的一样和库里的一页重名：退回去、把那一页给它看；改了的照改，还是这么写的，名字后面加上括号", arguments: [true, false])
    func namesake(fixed: Bool) async throws {
        let model = Model(Self.facts) { kind, nth in
            guard kind == .read, nth == 2 || (nth == 3 && !fixed) else { return .usual }
            return .edits { reply, _ in
                reply.things = [Model.thing("新1", .init(name: "手冲咖啡", what: "一家店"))]
                reply.claims = [Model.said("a1", Self.paper, [Model.spot("新1", Self.paper)])]
            }
        }
        let run = try await Self.start(model)
        defer { run.agent.stop() }
        try await Self.keep(run, "101", [Self.warm.says])
        try await Self.keep(run, "102", [Self.paper.says, "手冲咖啡"], by: Walk.mu)
        #expect(run.model.asked == "读读读" && run.model.asked(.read).last?.contains("新1 用的「手冲咖啡」已经是 t1「手冲咖啡」") == true, "\(run.model.asked)")
        #expect(try Self.names(run) == (fixed ? ["手冲咖啡"] : ["手冲咖啡", "手冲咖啡（咖啡）"]))
        #expect(try await Self.page(run, "手冲咖啡")?.claims.count == (fixed ? 2 : 1))
    }

    @Test("一条不对：只换那一条；它把收下过的又写了一遍，照原来的") func onlyWrong() async throws {
        let model = Model(Self.facts) { kind, nth in
            guard kind == .read else { return .usual }
            return .edits { reply, seen in
                let page = reply.claims.first?["放在"].array?.first?["页"].string ?? ""
                let warm = Fact(says: Self.warm.says, text: nth == 1 ? "收下过的那一句" : "又换了个说法", on: Self.warm.on)
                let paper = Fact(says: nth == 1 ? "原文里没有的话" : Self.paper.says, text: "改好的那一句", on: Self.paper.on)
                reply.claims = [Model.said("a1", warm, [Model.spot(page, warm)]), Model.said("a2", paper, [Model.spot(page, paper)])]
            }
        }
        let run = try await Self.start(model)
        defer { run.agent.stop() }
        try await Self.keep(run, "101", [Self.warm.says, Self.paper.says])
        #expect(run.model.asked == "读读", "\(run.model.asked)")
        #expect(try await Set(Self.page(run, "手冲咖啡")?.claims.map(\.text) ?? []) == ["收下过的那一句", "改好的那一句"])
        #expect(try Self.report(run).dropped == nil)
    }

    @Test("重名的说是同一样：只回一格「合并」，那几条都进了库里那一页，不另开一页") func joined() async throws {
        let model = Model(Self.facts) { kind, nth in
            guard kind == .read, nth > 1 else { return .usual }
            return .edits { reply, _ in
                reply.things = nth == 2 ? [Model.thing("新1", .init(name: "手冲咖啡", what: "一种冲法"))] : []
                reply.claims = nth == 2 ? [Model.said("a1", Self.paper, [Model.spot("新1", Self.paper)])] : []
                reply.joins = nth == 2 ? [] : [.object(["留": .string("t1"), "并进来": .string("新1"), "凭什么": .string("说的是一回事")])]
            }
        }
        let run = try await Self.start(model)
        defer { run.agent.stop() }
        try await Self.keep(run, "101", [Self.warm.says])
        try await Self.keep(run, "102", [Self.paper.says, "手冲咖啡"], by: Walk.mu)
        let names = try Self.names(run)
        #expect(run.model.asked == "读读读" && names == ["手冲咖啡"], "\(run.model.asked) \(names)")
        #expect(try await Set(Self.page(run, "手冲咖啡")?.claims.map(\.text) ?? []) == [Self.warm.says, Self.paper.says])
    }

    @Test("原文是外文、头一遍没找着的旧说法：拿新写的几条再找一遍，给它看，该划的划") func glances() async throws {
        let moved = Fact(says: "Keep the router out of the metal box", text: "路由器从弱电箱里拿出来了", on: ["家里的网"], section: "摆放",
                         old: "路由器别塞进弱电箱里", how: .ended)
        let run = try await Self.start(Model([moved]), on: false, settles: false)
        defer { run.agent.stop() }
        // 建库时自己归：先不给沉淀选模型，不然它也抢着归一遍
        let ids = try await KnowledgeFindFixtures.build(run.library, [KnowledgeFindFixtures.subjects[14]])
        run.clock.advance(seconds: 5)
        // 先存、再开、最后选模型：它一能动手，就有这一条等着读。中间空出一下，它会抢先去写那一页、换那一页的排法
        try await Self.save(run, "101", [moved.says])
        try await Self.turn(run, true)
        try await Self.use(run, "knowledgeSettle", "fake0")
        await Self.settle(run)
        #expect(run.model.asked == "读看跟" && run.model.asked(.read).first?.contains(moved.old) == false, "\(run.model.asked)")
        #expect(try await run.library.knowledgeTopic(ids[0]).claims.contains { $0.text == moved.old } == false, "划掉了，页上不列")
        #expect(try run.agent.rows("SELECT state, because FROM kb_claims WHERE text = '\(moved.old)'") == [[.text("ended"), .text("新的这份说了")]])
        let did = try #require(try await Self.recent(run).first).did
        #expect(did.map(\.text) == ["划掉「\(moved.old)」", KnowledgeTurn.laidOut, "新建这一页，1 句"], "改过旧的那几页在前，老页顺手换了排法：\(did)")
    }

    @Test("用户改过字、标过的旧说法，AI 要动也不动，只在旁边提一句有新的说法，新的挨着它另放一条；用户再给个准话，那一句就不提了；撤掉和原来一样")
    func usersOwn() async throws {
        let run = try await Self.start()
        defer { run.agent.stop() }
        try await Self.keep(run, "101", [Self.warm.says])
        let claim = try #require(try await Self.page(run, "手冲咖啡")?.claims.first)
        _ = try await run.library.withKnowledge { try $0.change(.init(op: .edit, id: claim.id, field: "mark", text: "disputed"), at: TestAgent.now).reply }
        try await Self.step(run, "102", [Self.hotter, Self.paper]) {
            let page = try #require(try await Self.page(run, "手冲咖啡")), claims = page.claims
            #expect(Set(claims.map(\.text)) == [Self.warm.says, Self.hotter.text, Self.paper.says], "\(claims.map(\.text))")
            let own = try #require(claims.first { $0.id == claim.id }), new = try #require(claims.first { $0.text == Self.hotter.text })
            #expect(own.mark == .disputed && own.newer == .init(why: "新的这份说了", claim: new.id) && own.over == "x/102" && page.past == nil, "\(own)")
            #expect(new.supports.map(\.item) == ["x/102"] && new.label == own.label && new.was == nil, "旧的那句还在，它的出处不算在新的头上：\(new)")
            #expect(try await Self.recent(run).first?.did.map(\.text) == ["「\(Self.warm.says)」有了新的说法", "新增 1 句"])
        }
        #expect(run.model.asked == "读读", "没真动它，也就没有靠着它要改的")

        try await Self.keep(run, "103", [Self.hotter.says], by: Walk.mu)
        _ = try await run.library.withKnowledge { try $0.change(.init(op: .edit, id: claim.id, field: "mark", text: "opinion"), at: TestAgent.now).reply }
        #expect(try await Self.page(run, "手冲咖啡")?.claims.first { $0.id == claim.id }.map { $0.newer == nil && $0.over == nil } == true)
        #expect(try await KnowledgeTreeTests.broken(run.library).isEmpty)
    }
}
