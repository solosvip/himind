import Foundation
import Shared
import Testing
@testable import Agent

// 存到知识库以后不上网（2026-12-30 用户定）：从拆到写一问都没开上网，一页网页都没打开；查证只拿收藏里的几处互相比，
// 只有一处的由程序写清是谁那一处，以前上网查过的都不动。内容、网址全是编的。
@Suite struct SettleCompareTests {
    typealias Model = SettleModel
    typealias Verdict = SettlePlan.Verdict
    typealias Walk = SettlerTests

    static let today = SettleVerifyTests.today
    static let aloneWhy = "仅小林一处来源"
    /// 以前打开网页核过的一处
    static let manual = Knowledge.Check(url: "https://example.org/manual", says: "水温九十二度最合适", quote: "水温九十二度最合适", on: "2026-11-01",
                                        role: .origin, name: "说明书")
    static let amu = SettleVerifyTests.source("x/2", "阿木", "水温拉到 92，酸味一下就下去了")

    /// 小林说的一句
    static func claim(_ key: VerifyQuestion.Key = .fresh(0), against: [SettleSource] = [], elsewhere: [VerifyQuestion.Elsewhere] = [],
                      mark: Knowledge.Mark? = nil, checked: [Knowledge.Check] = []) -> VerifyQuestion.Claim {
        .init(key: key, text: "水温提到 92 度就不酸了", kind: .method, supports: [SettleVerifyTests.source("x/1", "小林", "88 度全酸，92 度就不酸了")],
              against: against, elsewhere: elsewhere, mark: mark, checked: checked)
    }

    /// 这一句走完一问，AI 照先后答这几份：标成什么（nil 是不动它）、每回问了什么。顺带看一眼：没开上网，也没打开网页
    private static func compare(_ claim: VerifyQuestion.Claim, _ answers: String...) async throws -> (verdict: Verdict?, asks: [String]) {
        let site = try SettleVerifyTests.site(), script = SettleVerifyTests.Script(answers.map { "S1\n" + $0 })
        defer { site.stop() }
        let verifier = Verifier(ask: { try await script.next($0, $1) }, web: site.web, today: today)
        let result = try await verifier.verify(VerifyQuestion([claim], online: false, today: today)), asked = await script.asked
        #expect(asked.allSatisfy { !$0.online } && site.asked.isEmpty)
        return (result.verdicts[claim.key], asked.map(\.question))
    }

    // MARK: - 从头走一遍

    @Test("AI 会上网也不让它上：从拆到写每一问都没开，一页网页都没打开；只有一处这么说的写明是谁那一处，后面不跟「未上网查证」，也没有总评")
    func wholeWay() async throws {
        let run = try await Walk.start(Model(Walk.rules, online: true))
        defer { run.stop() }
        let job = try await Walk.keep(run, "101", [Walk.warm, Walk.finer]), topic = try await Walk.topic(run)
        #expect(run.model.asked == "拆归查写" && run.model.searched == "" && run.site.asked.isEmpty, "\(run.model.asked)，开着上网的：\(run.model.searched)")
        #expect(run.model.asked(.verify).first?.hasPrefix(SettleGuides.verify(online: false)) == true)
        #expect(run.model.asked(.write).first?.hasPrefix(SettleGuides.write(online: false)) == true && !SettleGuides.write(online: false).contains("添 N1"))
        #expect(topic.claims.map(\.why) == [Self.aloneWhy, Self.aloneWhy] && topic.claims.allSatisfy { $0.mark == .single && $0.checked.isEmpty })
        #expect(topic.paragraphs.count == 3 && topic.verdicts == nil && job.state == .done && job.spent?.asks == 4, "\(job)")
    }

    @Test("另一个人也这么说，改成已证实；又有人说得相反，改成有争议，两边都在；照样不上网") func three() async throws {
        let run = try await Walk.start(Model(Walk.rules, online: true))
        defer { run.stop() }
        try await Walk.keep(run, "101", [Walk.warm])
        try await Walk.keep(run, "102", [Walk.hotter], by: Walk.mu)
        let agreed = try #require(try await Walk.topic(run).claims.first)
        #expect(agreed.mark == .confirmed && agreed.why == "两个人都试过" && agreed.supports.count == 2, "\(agreed)")
        try await Walk.keep(run, "103", [Walk.cooler], by: (handle: "zhou", name: "老周"))
        let turned = try #require(try await Walk.topic(run).claims.first)
        let against = turned.supports.filter { $0.relation == .against }.map(\.item)
        #expect(turned.mark == .disputed && turned.supports.count == 3 && against == ["x/103"], "\(turned)")
        #expect(run.model.asked(.verify).count == 3 && run.model.searched == "" && run.site.asked.isEmpty)
    }

    @Test("以前上网查过的：又有人这么说，不再问；有人说反了才问，翻过的那一页给它看，存回去还在；那条收藏的总评不变") func before() async throws {
        let first = try await Walk.start(Model(Walk.rules, online: true), online: true)
        try await Walk.keep(first, "101", [Walk.warm])
        let topic = try await Walk.topic(first), old = try #require(topic.claims.first), verdict = try #require(topic.verdicts?.first)
        #expect(first.model.searched == "查写" && old.mark == .confirmed && old.checked.map(\.url) == [Model.page], "\(first.model.searched) \(old)")
        first.stop(keepLibrary: true)

        let run = try await Walk.start(Model(Walk.rules, online: true), on: first.agent.library)
        defer { run.stop() }
        try await Walk.keep(run, "102", [Walk.hotter], by: Walk.mu)
        #expect(run.model.asked == "拆归", "\(run.model.asked)")
        try await Walk.keep(run, "103", [Walk.cooler], by: (handle: "zhou", name: "老周"))
        let after = try await Walk.topic(run), now = try #require(after.claims.first)
        #expect(now.mark == .disputed && now.checked == old.checked && after.verdicts?.contains(verdict) == true, "\(now) \(after.verdicts ?? [])")
        #expect(run.model.asked(.verify).first?.contains("\n　以前查过的：第三方｜\(Model.site)｜\(Model.page)｜「\(Model.proof)」（") == true)
        #expect(run.model.searched == "" && run.site.asked.isEmpty)
    }

    // MARK: - 说明书和材料

    @Test("不上网那份说明书：怎么上网的几段、「没查」都没有；上网那份照旧都在", arguments: ["上网，查两步", "没查", "搜", "Hugging Face", "没有上网的工具"])
    func guides(word: String) {
        #expect(!SettleGuides.verify(online: false).contains(word) && SettleGuides.verify(online: true).contains(word))
    }

    @Test("材料：以前查过的几处也列着；用户自己文件里的话，只跟着他自己的文件撑着的那几句，不漏进别的") func material() {
        let note = VerifyQuestion.Elsewhere(item: "file/8", title: "进货单", author: "", day: "2026-09-01 存下", url: "", text: "冲煮台设成 92 度", local: true)
        let question = VerifyQuestion([Self.claim(.old("s9"), elsewhere: [note], mark: .confirmed, checked: [Self.manual])], online: false, today: Self.today)
        #expect(question.material == """
            今天是 2026-12-23。

            S1 水温提到 92 度就不酸了［做法］
            　C1 撑着它的：《小林的冲煮笔记》，小林，2026-11-02，亲历，https://example.org/notes/1：「88 度全酸，92 度就不酸了」
            　以前查过的：出处｜说明书｜https://example.org/manual｜「水温九十二度最合适」（2026-11-01）
            """, "\(question.material)")
        var own = SettleVerifyTests.mine
        own.elsewhere = [note]
        #expect(VerifyQuestion([own], online: false, today: Self.today).material
            .hasSuffix("\n　别处提到的：D1\n\n# 别处提到的\nD1 《进货单》，2026-09-01 存下：「冲煮台设成 92 度」"))
    }

    @Test("别处的几段整段给它看：末尾只列一次，每句下面写号；装不下的，每句先留最像的那段。上网的照旧截短，跟在每句下面") func heard() {
        func one(_ id: Int, _ size: Int = 300) -> VerifyQuestion.Elsewhere {
            .init(item: "x/\(id)", title: "第 \(id) 条", author: "路人\(id)", day: "2026-11-03", url: "https://example.org/p/\(id)",
                  text: String(repeating: "字", count: size) + "末尾 \(id)。")
        }
        let claims = [Self.claim(elsewhere: [one(1), one(2)]), Self.claim(.fresh(1), elsewhere: [one(2), one(3)])]
        let material = VerifyQuestion(claims, online: false, today: Self.today).material
        #expect(material.contains("\n　别处提到的：D1、D2\nS2 ") && material.contains("\n　别处提到的：D2、D3\n\n# 别处提到的\nD1 《第 1 条》，路人1，"), "\(material)")
        #expect(material.components(separatedBy: "末尾 2。").count == 2, "两句都提到的只列一次，二百字以后的也看得到")

        let many = (0..<3).map { at in Self.claim(.fresh(at), elsewhere: (1...5).map { one(at * 10 + $0, 790) }) }
        let full = VerifyQuestion(many, online: false, today: Self.today)
        #expect(full.elsewhere.map(\.item) == [1, 11, 21, 2, 12, 22, 3, 13, 23, 4, 14, 24].map { "x/\($0)" }, "\(full.elsewhere.map(\.item))")
        #expect(full.material.contains("\n　别处提到的：D1、D4、D7、D10\nS2 "))

        let searched = VerifyQuestion(claims, online: true, today: Self.today).material
        #expect(searched.contains("\n　别处提到的：《第 1 条》，路人1，") && searched.contains("字……」") && !searched.contains("末尾") && !searched.contains("D1"))
    }

    @Test("别处提到的，作者和知识库里的来源写得一样：同一个人发了两条，只算一个人说的；推文没有标题，拿第一行顶上") func sameAuthor() async throws {
        let library = try KnowledgeLibraryTests.library(), first = try await KnowledgeLibraryTests.keep(library, "701", KnowledgeLibraryTests.text)
        let other = try await KnowledgeLibraryTests.keep(library, "702", "滤纸先冲一遍。\n不然有纸味")
        _ = try await library.storeSplit(KnowledgeLibraryTests.split(library, first))
        let kept = try #require(try await library.withKnowledge { try $0.pending(limit: 1) }.first).item
        let found = SemanticSearch.Near(item: try #require(try await library.extractItem(other)), text: "滤纸先冲一遍")
        let heard = try #require(try await library.elsewhere([found], besides: Self.claim()).first)
        #expect(heard.title == "滤纸先冲一遍。" && !kept.author.isEmpty && heard.author == kept.author, "\(heard)")
        #expect(heard.voice == KnowledgeStore.voice(.author, nil, author: kept.author, item: kept.key))
    }

    // MARK: - 记号

    @Test("只有一处这么说的：它标单一来源、没查，还是凭记忆标了别的，都记成单一来源，依据由程序写，不为它多问一回；收藏的就是官网也一样", arguments: [
        "记号：单一来源", "记号：单一来源\n为什么：没有别处可比的", "记号：没查\n为什么：没有上网", "记号：已证实\n为什么：官网也这么写",
        "记号：有误\n为什么：我记得是 90 度\n改成：水温提到 90 度就不酸了", "记号：有争议\n为什么：有人说不行",
    ]) func alone(answer: String) async throws {
        for item in ["x/1", "web/1"] {
            var claim = Self.claim()
            claim.supports[0].item = item
            let (verdict, asks) = try await Self.compare(claim, answer)
            #expect(verdict == Verdict(mark: .single, why: Self.aloneWhy) && asks.count == 1, "\(item)：\(String(describing: verdict))")
        }
        let clearer = try await Self.compare(Self.claim(), "记号：单一来源\n改成：浅烘的豆子，水温提到 92 度就不酸了")
        #expect(clearer.verdict == Verdict(mark: .single, why: Self.aloneWhy, text: "浅烘的豆子，水温提到 92 度就不酸了"), "改清楚了的照收")
    }

    @Test("别的收藏里另一个人也这么说的，写了号和原话就算数，写网址的也认；同一个人的另一条、材料里没有的话都不算，退一回，再不对照单一来源") func elsewhere() async throws {
        func heard(from author: String) -> VerifyQuestion.Claim {
            Self.claim(elsewhere: [.init(item: "x/2", title: "又冲了十杯", author: author, day: "2026-11-03", url: "https://example.org/notes/2",
                                         text: "拉到 92 度就不酸了")])
        }
        let good = "记号：已证实\n为什么：小林和阿木各自试过\n查过：第三方｜D1｜「拉到 92 度就不酸了」"
        for answer in [good, good.swapping("｜D1｜", "｜〔D1〕｜"), good.swapping("｜D1｜", "｜阿木｜https://example.org/notes/2｜")] {
            let counted = try await Self.compare(heard(from: "阿木"), answer)
            #expect(counted.asks.count == 1 && counted.verdict == Verdict(mark: .confirmed, why: "小林和阿木各自试过", checked: [
                .init(url: "https://example.org/notes/2", says: "拉到 92 度就不酸了", quote: "拉到 92 度就不酸了", on: Self.today, role: .third, name: "阿木"),
            ]), "\(answer)\n\(String(describing: counted.verdict))")
        }
        let coded = try await Self.compare(heard(from: "阿木"), good.swapping("小林和阿木各自试过", "小林和 D1 都试过"))
        #expect(coded.verdict?.why == "小林和「阿木那条」都试过", "给用户看的话里不留号")

        let own = try await Self.compare(heard(from: "小林"), good, good)
        #expect(own.asks.count == 2 && own.verdict == Verdict(mark: .single, why: Self.aloneWhy))
        #expect(own.asks.last?.contains("- S1：标了已证实，「查过」里没有另一个不相干的人说的那一处") == true)
        let made = good.swapping("「拉到 92 度就不酸了」", "「滤杯两只 220 元」")
        let fixed = try await Self.compare(heard(from: "阿木"), made, "记号：单一来源")
        #expect(fixed.asks.count == 2 && fixed.verdict == Verdict(mark: .single, why: Self.aloneWhy))
        #expect(fixed.asks.last?.contains("材料里阿木那一处没有「滤杯两只 220 元」这句话") == true)
    }

    @Test("早就证实了的老句子：没比出来的不降；有人说反了，标成什么照它掂量的，翻过的网页留着，上回记着原来那句差在哪的不清") func confirmed() async throws {
        var claim = Self.claim(.old("s9"), against: [Self.amu], mark: .confirmed, checked: [Self.manual])
        (claim.supports[0].fault, claim.supports[0].note) = (.missing, "没说是浅烘的豆子")
        #expect(try await Self.compare(claim, "记号：单一来源").verdict == nil)
        for mark in [Knowledge.Mark.confirmed, .disputed] {
            let (verdict, asks) = try await Self.compare(claim, "记号：\(mark.name)\n为什么：小林用的浅烘，阿木用的深烘")
            #expect(verdict == Verdict(mark: mark, why: "小林用的浅烘，阿木用的深烘", earlier: [Self.manual]) && asks.count == 1, "\(String(describing: verdict))")
        }
    }

    @Test("单一来源的老句子，又来了另一个人：两个人都试过的已证实；其实只算一个来源的写明为什么；没说为什么的不动") func second() async throws {
        var claim = Self.claim(.old("s9"), mark: .single)
        claim.supports.append(Self.amu)
        #expect(try await Self.compare(claim, "记号：已证实\n为什么：小林和阿木各自试过").verdict == Verdict(mark: .confirmed, why: "小林和阿木各自试过"))
        #expect(try await Self.compare(claim, "记号：单一来源\n为什么：两条转的是同一篇测评").verdict == Verdict(mark: .single, why: "两条转的是同一篇测评"))
        #expect(try await Self.compare(claim, "记号：单一来源").verdict == nil)
    }

    @Test("两处转述的是同一个人，或者有一处没写是谁：标成已证实也不收；转述的是两个人的收") func retold() async throws {
        let agreed = "记号：已证实\n为什么：两处都这么说"
        for (first, second, mark) in [("老周", "老周（评论里）", nil), ("老周", "有人", nil), ("网友", "一位用户", nil), ("老周", "小米", .confirmed)]
            as [(String, String, Knowledge.Mark?)] {
            var claim = Self.claim(.old("s9"), mark: .single)
            claim.supports.append(Self.amu)
            for (index, who) in [first, second].enumerated() { (claim.supports[index].from, claim.supports[index].who) = (.relayed, who) }
            #expect(try await Self.compare(claim, agreed, agreed).verdict?.mark == mark, "\(first) \(second)")
        }
    }

    @Test("其中一个人在卖别的东西：他量的数照样算一处，页上不再写着只有一个人说；两个都是卖家的不算") func seller() async throws {
        var claim = Self.claim(.old("s9"), mark: .single), agreed = "记号：已证实\n为什么：小林和阿木各自量过，数对得上"
        claim.supports.append(Self.amu)
        claim.supports[1].stake = "阿木在帖子里卖自己做的冲煮计时器"
        #expect(try await Self.compare(claim, agreed).verdict == Verdict(mark: .confirmed, why: "小林和阿木各自量过，数对得上"))
        claim.supports[0].stake = "小林在卖这款磨豆机"
        #expect(try await Self.compare(claim, agreed).verdict == nil)
        agreed += "\n查过：第三方｜D1｜「拉到 92 度就不酸了」"
        claim.elsewhere = [.init(item: "x/3", title: "又冲了十杯", author: "老周", day: "2026-11-03", url: "https://example.org/notes/3", text: "拉到 92 度就不酸了")]
        #expect(try await Self.compare(claim, agreed).verdict?.mark == .confirmed)
    }
}
