import Foundation
import Testing
@testable import Agent

// 读一份收藏交回来的，程序自己收拾、自己把关的几样（知识库第 17 张，头一回真考动过头以后加的）。内容全是编的。
@Suite struct StudyWordsTests {
    typealias Check = StudyCheckTests

    @Test("条件：说的是哪天存下的，不是条件，去掉；别的几截、真的哪段日子照留", arguments: [
        ("2026-03-02 存下的群聊里的情况", ""), ("浅烘的豆子，2026 年 3 月存下的记录", "浅烘的豆子"), ("没写是哪种豆子", ""),
        ("2026-03 到 2026-05 这一段", "2026-03 到 2026-05 这一段"), ("浅烘的豆子；水温不到 90 度的时候", "浅烘的豆子；水温不到 90 度的时候"), ("", ""),
    ]) func conditions(_ text: String, _ left: String) {
        #expect(StudyWords.condition(text) == left)
    }

    @Test("短句：「没写……」那几截去掉，前后的字和标点接得上；整句讲的就是没写的、「没写完」的照留", arguments: [
        ("提到 92 度，没写用的什么豆子", "提到 92 度"), ("提到 92 度（没写是谁试的），不酸", "提到 92 度，不酸"), ("磨细一格；没写是谁，按上下文认作小林；再试一杯", "磨细一格；再试一杯"),
        ("没写要冲几遍", "没写要冲几遍"), ("稿子没写完，先放着", "稿子没写完，先放着"), ("两段注水，闷蒸 30 秒。", "两段注水，闷蒸 30 秒。"),
    ]) func shorts(_ text: String, _ left: String) {
        #expect(StudyWords.short(text) == left)
    }

    @Test("两个日子比先后，照两边都写到的那一截；空着的比不出") func orders() {
        let pairs = [("2026-07-12", "2026-08-01"), ("2026-09", "2026-08-01"), ("2026-07", "2026-07-12"), ("2026", "2025-12-31")]
        #expect(pairs.map { StudyWords.order($0, $1) } == [.orderedAscending, .orderedDescending, .orderedSame, .orderedDescending])
        #expect(StudyWords.order("", "2026") == nil && StudyWords.order(nil, "2026") == nil)
    }

    @Test("「到」比「从」早：退回去说一句，再不改就不要「到」；说话的人写成这一份自己的题目，就是没写") func tidied() throws {
        func check(_ since: String, _ until: String, _ who: String) throws -> StudyCheck {
            StudyCheck(try #require(StudyAnswer("""
                {"说法":[{"id":"a1","内容":"冲之前先冲一遍滤纸","条件":"2026-11-02 存下的笔记","从":"\(since)","到":"\(until)","谁说的":"\(who)","原话":"滤纸先用热水冲一遍","放在":[{"页":"t1"}]}]}
                """)), draft: Check.draft, finder: QuoteFinder(Check.text), names: [:], round: .read, title: "小林的冲煮笔记")
        }
        let late = try check("2026-07", "2026-05-01", "《小林的冲煮笔记》"), kept = try #require(late.kept.claims.first)
        #expect(late.troubles == ["说法 a1 的「到」2026-05-01 早于「从」2026-07"], "\(late.troubles)")
        #expect(kept.since == "2026-07" && kept.until.isEmpty && kept.who.isEmpty && kept.holds.isEmpty, "\(kept)")
        let fine = try check("2026-07", "2026-07-20", "老周")
        #expect(fine.troubles.isEmpty && fine.kept.claims.first?.until == "2026-07-20" && fine.kept.claims.first?.who == "老周")
        #expect(try check("", "", "老周（camp.example.org转述）").kept.claims.first?.who == "老周（camp.example.org 转述）", "英文和「转述」之间空一格")
    }

    // MARK: - 跟着改的把关

    @Test("跟着改：抄不出旧句里写着靠什么的，抄来的只是页名、别的叫法的，不动，记一笔；抄得出的照改", arguments: [
        ("水温 90 度", 1), ("90度就够", 1), ("", 0), ("手冲咖啡", 0), ("手冲", 0), ("壶换了", 0),
    ]) func leans(_ words: String, _ count: Int) throws {
        let check = try Check.check(#"{"动旧的":[{"id":"c1","靠着":"\#(words)","怎样":"不算了","为什么":"壶换了"}]}"#, .follow(claims: [0], pages: [0]))
        #expect(check.kept.turned.count == count && check.troubles.isEmpty, "\(check.kept.turned)")
        #expect(check.dropped.count == 1 - count && check.dropped.allSatisfy { $0.hasPrefix("「水温 90 度就够」：要跟着改") }, "\(check.dropped)")
    }

    @Test("页名写在旧句里的：抄来的就是页名不算，比页名多几个字的算（防：靠的正好是这一页讲的那样东西，永远改不动）") func leansPastName() throws {
        var draft = StudyDraft()
        let old = KnowledgeStore.PastClaim(id: "s1", text: "手冲咖啡放在一楼的柜子里", who: [], saved: "2026-01-01", pages: ["n1"])
        draft.show([.init(id: "n1", name: "手冲咖啡", what: "", claims: [old], shelf: [:])])
        for (words, count) in [("手冲咖啡", 0), ("手冲咖啡放在一楼", 1), ("一", 0)] {
            let answer = try #require(StudyAnswer(#"{"动旧的":[{"id":"c1","靠着":"\#(words)","怎样":"不算了"}]}"#))
            let check = StudyCheck(answer, draft: draft, finder: QuoteFinder(""), names: [:], round: .follow(claims: [0], pages: []))
            #expect(check.kept.turned.count == count, "\(words)")
        }
    }

    @Test("已经标了说不准的，不再标一遍；看得出现在怎样了，照改") func alreadyUnsure() throws {
        var draft = Check.draft
        var doubted = StudyAnswer()
        doubted.turned = [.init(id: "c1", how: .unsure, why: "壶换了")]
        draft.take(doubted, QuoteFinder(Check.text), saved: "2026-11-10")
        for (how, count) in [("说不准", 0), ("不算了", 1)] {
            let answer = try #require(StudyAnswer(#"{"动旧的":[{"id":"c1","靠着":"水温 90 度","怎样":"\#(how)"}]}"#))
            let check = StudyCheck(answer, draft: draft, finder: QuoteFinder(""), names: [:], round: .follow(claims: [0], pages: []))
            #expect(check.kept.turned.count == count, "\(how)")
        }
    }

    @Test("这一份刚说过照旧的，再看一眼、跟着改都不许再动它；这一份自己后来又读到变了，照改") func keptThisTime() throws {
        var draft = Check.draft
        let same = #"{"动旧的":[{"id":"c1","怎样":"一样","原话":"手冲水温提到 92 度就不酸了"}]}"#
        draft.take(try Check.check(same).kept, QuoteFinder(Check.text), saved: "2026-11-10")
        #expect(draft.claims[0].isKept)
        let gone = try #require(StudyAnswer(#"{"动旧的":[{"id":"c1","靠着":"水温 90 度","怎样":"不算了"}]}"#))
        for (round, count) in [(StudyCheck.Round.glance, 0), (.follow(claims: [0], pages: []), 0), (.read, 1)] {
            let check = StudyCheck(gone, draft: draft, finder: QuoteFinder(Check.text), names: [:], round: round)
            #expect(check.kept.turned.count == count && check.dropped.count == 1 - count, "\(round)：\(check.dropped)")
        }
    }

    @Test("改成里「从」写「照旧」：换上来的那句日子跟着旧的") func sameDays() throws {
        var draft = StudyDraft()
        let old = KnowledgeStore.PastClaim(id: "s1", text: "水温 90 度就够", since: "2026-03", who: [], saved: "2026-03-05", pages: ["n1"])
        draft.show([.init(id: "n1", name: "手冲咖啡", what: "", claims: [old], shelf: [:])])
        for (from, since) in [("照旧", "2026-03"), ("2026-11", "2026-11")] {
            var draft = draft
            let answer = try #require(StudyAnswer(#"{"动旧的":[{"id":"c1","怎样":"改成","内容":"水温 90 到 92 度","从":"\#(from)","原话":"手冲水温提到 92 度就不酸了"}]}"#))
            let kept = StudyCheck(answer, draft: draft, finder: QuoteFinder(Check.text), names: [:], round: .read).kept
            draft.take(kept, QuoteFinder(Check.text), saved: "2026-11-10")
            #expect(draft.claims.count == 2 && draft.claims[1].said.since == since, "\(draft.claims.last?.said.since ?? "")")
        }
    }

    // MARK: - 到哪天为止

    @Test("旧的那句到哪天为止：照写；就是开始那天的不写；还没到日子就作废的打算，原定的那天也不留着；撤掉都回来") func closes() async throws {
        typealias S = StudyTests
        func plan(_ text: String, _ since: String) -> S.Fact { S.Fact(says: text, section: "器具", since: since) }
        let olds = [plan("手冲改用铁壶", "2026-10-01"), plan("手冲改用玻璃杯", "2026-11-09"), plan("手冲打算换一台磨豆机", "2026-12-01"), plan("手冲记了一本账", "")]
        let ends = zip(olds, ["铁壶已经收起来了", "玻璃杯当天就碎了", "磨豆机决定不换了", "那本账不再记了"]).map { S.Fact(says: $1, section: "器具", old: $0.says, how: .ended) }
        let run = try await S.start(StudyModel(olds + ends, pages: S.pages))
        defer { run.agent.stop() }
        func days() throws -> [[String?]] {
            try olds.map { try run.agent.rows("SELECT state, since, until FROM kb_claims WHERE text = '\($0.says)'").first?.map(\.text) ?? [] }
        }
        try await S.keep(run, "101", olds.map(\.says))
        let before = try days()
        #expect(before.map { $0[1] } == ["2026-10-01", "2026-11-09", "2026-12-01", nil], "\(before)")
        try await S.step(run, "102", ends) {
            let after = try days(), day = "2026-11-09"
            #expect(after == [["ended", "2026-10-01", day], ["ended", day, nil], ["ended", nil, day], ["ended", nil, day]], "\(after)")
        }
        #expect(try days() == before)
    }

    @Test("打算作废了，没写从哪天起、也没写哪天发的：照哪天存的比，原定的那天照样不留（防：作废的打算排在时间线最上面）") func closesBySaved() async throws {
        let library = try KnowledgeLibraryTests.library(), plan = StudyTests.Fact(says: "手冲打算换一台磨豆机", section: "器具", since: "2026-12-01")
        let page = try await StudyTests.write(library, "9701", [plan]), key = try await KnowledgeLibraryTests.keep(library, "9702", "磨豆机决定不换了")
        let item = try #require(try await library.extractItem(key)), past = try await library.knowledgePast(pages: [page], best: [])
        func days(_ saved: String) async throws -> [String?] {
            var draft = StudyDraft(), gone = StudyAnswer()
            draft.show(past)
            gone.turned = [.init(id: "c1", how: .ended, why: "不换了")]
            draft.take(gone, QuoteFinder(""), saved: saved)
            let written = draft, from = KnowledgeStore.Studied(item: item, author: "小林", saved: saved, text: "磨豆机决定不换了")
            return try await library.withKnowledge { store in
                let turn = try #require(try store.study(written, from: from, model: "编的模型", at: TestAgent.now) { _ in })
                let row = try store.database.rows("SELECT state, since, until FROM kb_claims WHERE text = '\(plan.says)'").first?.map(\.text) ?? []
                _ = try store.undo(turn.id, at: TestAgent.now)
                return row
            }
        }
        #expect(try await days("2026-11-10") == ["ended", nil, nil])
        #expect(try await days("2026-12-20") == ["ended", "2026-12-01", nil], "日子已经到了的，留着")
    }

    // MARK: - 常见误解

    /// 一页：有人担心过的、说错了的、后来变了的、谁也没说错的
    static let page: TopQuestion.Page = {
        var page = TopQuestion.Page(id: "n1", name: "手冲发酸", place: "", what: "", voices: 2)
        page.facets = [.init(id: "f1", name: "水温", rows: [
            .init(id: "sA", text: "不少人说水越烫越好，冲到 97 度就苦了", mark: .single), .init(id: "sB", text: "滤纸不用先冲水", mark: .wrong, why: "不冲喝得出纸味"),
            .init(id: "sC", text: "水温提到 92 度就不酸了", mark: .single),
        ])]
        page.struck = [.init(text: "88 度就够", isWrong: false, why: "壶换了"), .init(text: "发酸是豆子不新鲜", isWrong: true, why: "换水温就好了")]
        return page
    }()

    @Test("常见误解：真有人这么说过的、说错了的留下，抄的那一行去掉；抄不出、抄的是后来变了的、谁也没说错的，整条不要", arguments: [
        ("不少人说水越烫越好", true), ("滤纸不用先冲水", true), ("发酸是豆子不新鲜", true), ("88 度就够", false), ("水温提到 92 度就不酸了", false), ("有人说要用铁壶", false), ("越好", false),
    ]) func myths(_ words: String, _ stays: Bool) {
        #expect(TopMyths.kept("- **流传的一句**：其实不是[^S1]\n  凭：「\(words)」", Self.page) == (stays ? "- **流传的一句**：其实不是[^S1]" : ""))
    }

    @Test("常见误解：几条里只留站得住的；没写「凭」的不算；原来写着、交回来一条都站不住的，那一节收掉") func mythsKept() {
        let good = "- **发酸是豆子不新鲜**：换水温就好了[^S3]", bare = "- **水越烫越好**：冲到 97 度就苦了[^S1]", made = "- **要用铁壶**：不用[^S3]\n  凭：「要用铁壶」"
        #expect(TopMyths.kept("\(good)\n  凭：「发酸是豆子不新鲜」\n\n\(made)\n\(bare)", Self.page) == good)
        var page = Self.page
        page.myths = .init(id: "f0", state: .must, text: "- **旧的一条**[^sC]：早就不对了")
        let question = TopQuestion(page, today: "2026-12-23"), reader = TopReader(.read("M0\n\(made)\n\nF1：92 度左右最稳", names: question.names), for: question)
        #expect(reader.body("M0") == nil && reader.isEmptied("M0") && reader.must["M0"] == nil, "\(reader.must)")
        #expect(TopSteps(reader, for: question).steps.first == TopSteps.Step(op: .clear, facet: "f0"))
    }
}
