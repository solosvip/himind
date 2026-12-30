import Foundation
import Testing
@testable import Agent

// 一条收藏的总评：最后一问才写、前面几问定好的列给它看；它没写的，照记号写；一句都没查成的，没有总评。内容全是编的。
@Suite struct SettleReviewTests {
    typealias Said = SettleReview.Said

    @Test("照记号写：有不准的先说几处不准，再是有争议；全查实了才叫可信，有遗漏的写明；只有看法的是个人看法", arguments: [
        ([Said(text: "一", mark: .confirmed), Said(text: "二", mark: .confirmed)], "可信", "已证实 2 句"),
        ([Said(text: "一", mark: .confirmed, fault: .missing), Said(text: "二", mark: .opinion)], "可信，有遗漏", "已证实 1 句，观点 1 句，其中有遗漏 1 句"),
        ([Said(text: "一", mark: .confirmed), Said(text: "二", mark: .single), Said(text: "三")], "部分已证实", "已证实 1 句，单一来源 1 句，未查证 1 句"),
        ([Said(text: "一", mark: .single), Said(text: "二")], "单一来源", "单一来源 1 句，未查证 1 句"),
        ([Said(text: "一", mark: .confirmed), Said(text: "二", mark: .disputed)], "1 处有争议", "已证实 1 句，有争议 1 句"),
        ([Said(text: "一", mark: .confirmed, fault: .outdated), Said(text: "二", mark: .wrong), Said(text: "三", mark: .disputed)], "2 处不准",
         "有争议 1 句，有误 1 句，已过时 1 句"),
        ([Said(text: "一", mark: .opinion)], "个人看法", "观点 1 句"),
        // 和树上一句说得相反：树上那句对，它就不对；树上那句错，它就对
        ([Said(text: "一", mark: .confirmed, relation: .against)], "1 处不准", "有误 1 句"),
        ([Said(text: "一", mark: .wrong, relation: .against)], "可信", "已证实 1 句"),
        ([Said(text: "一", mark: .single, relation: .against)], "1 处有争议", "有争议 1 句"),
    ] as [([Said], String, String)]) func byMarks(said: [Said], text: String, why: String) {
        #expect(SettleReview(said).verdict() == .init(text: text, why: why))
    }

    @Test("一句都没归进树上的、要查的一句都没查成的、不上网时一句都没和别处对上的：没有总评，AI 写了也不算数；有一句成了的、只有看法的，用 AI 写的")
    func blind() {
        let written = VerifyAnswer.Review(text: "大体可信", why: "几句都照着做过")
        for said in [[], [Said(text: "一"), Said(text: "二"), Said(text: "三", mark: .opinion)]] {
            #expect(SettleReview(said).verdict() == nil && SettleReview(said).verdict(written) == nil, "\(said.count) 句")
        }
        #expect(SettleReview([Said(text: "一"), Said(text: "二", mark: .single)]).verdict(written) == written)
        #expect(SettleReview([Said(text: "二", mark: .opinion)]).verdict(written) == written, "只有看法的，没有要查的")

        // 不上网时，单一来源就是没和别处对上过
        let alone = [Said(text: "一", mark: .single), Said(text: "二", mark: .single), Said(text: "三", mark: .opinion)]
        #expect(SettleReview(alone, online: false).verdict() == nil && SettleReview(alone, online: false).verdict(written) == nil)
        #expect(SettleReview(alone + [Said(text: "四", mark: .confirmed)], online: false).verdict(written) == written)
        #expect(SettleReview([Said(text: "一", mark: .disputed)], online: false).verdict()?.text == "1 处有争议")
    }

    @Test("给最后一问看的：一句一行，写着记号、差在哪、和树上哪句相反；从待归类里带上来的别人那句、正要问的不写") func lines() {
        let ground = SettlePlaceTests.ground, pending = SettlePlaceTests.pending(["先冲湿滤纸", "这只壶最好看", "水温 88 度最好", "正要问的"])
        let said = pending.claims, spot = SettlePlan.Spot(topic: .there("nT"), facet: "水温", id: "fT")
        var plan = SettlePlan()
        plan.fresh = [.init(said: said[0], entry: "eNew", spot: spot), .init(said: said[1], entry: "eNew", spot: spot),
                      .init(said: said[3], entry: "eNew", spot: spot), .init(said: ground.cells[0].said[0].said, entry: "eOld", spot: spot)]
        plan.fresh[1].said.kind = .opinion
        plan.holds = [.init(claim: ground.claims[0], said: said[2], relation: .against)]
        let fresh = [0: SettlePlan.Verdict(mark: .confirmed, why: "两个人都试过", remarks: [.init(said: "c1", fault: .missing, note: "没说用热水")])]
        let review = SettleReview(plan, of: "eNew", online: true, fresh: fresh, old: [:], asking: [.fresh(2)])
        #expect(review.lines == ["先冲湿滤纸［已证实］有遗漏：没说用热水", "这只壶最好看［观点］", "水温 88 度最好［和树上一句说得相反，那一句单一来源］"], "\(review.lines)")
    }

    // MARK: - 从头走一遍

    private static let says = (1...8).map { "编的第 \($0) 句冲咖啡的话" }

    private static func run(_ review: @escaping @Sendable (Int) -> String?) async throws -> (verdict: Knowledge.Verdict?, asked: [String]) {
        let model = SettleModel(says.map { .init(says: $0) }, online: true) { kind, nth in
            guard kind == .verify, let said = review(nth) else { return .usual }
            return .says(said)
        }
        let run = try await SettlerTests.start(model, online: true)
        defer { run.stop() }
        try await SettlerTests.keep(run, "101", says)
        return (try await SettlerTests.topic(run).verdicts?.first, model.asked(.verify))
    }

    @Test("八句分两问查：只有最后一问写总评，前面定好的六句列在里头") func lastOne() async throws {
        let (verdict, asked) = try await Self.run { _ in nil }
        try #require(asked.count == 2)
        #expect(!asked[0].contains("\n# 总评\n要写总评的这条收藏") && asked[1].contains("\n# 总评\n要写总评的这条收藏：《"))
        for (index, text) in Self.says.enumerated() { #expect(asked[1].contains("- \(text)［已证实］") == (index < 6), "\(index)") }
        #expect(verdict?.item == "x/101" && verdict?.text == "大体可信" && verdict?.why == "几句都照着做过，没问题")
    }

    @Test("最后一问没写总评的，不为它再问一回，照记号写") func missing() async throws {
        let page = "查过：第三方｜\(SettleModel.site)｜\(SettleModel.page)｜「\(SettleModel.proof)」"
        let (verdict, asked) = try await Self.run { nth in
            nth == 1 ? nil : "S1\n记号：已证实\n为什么：说明书上也这么写\n\(page)\nS2\n记号：单一来源\n为什么：没找到别人试过"
        }
        #expect(asked.count == 2, "退回去问的只有写错的几句")
        #expect(verdict?.text == "部分已证实" && verdict?.why == "已证实 7 句，单一来源 1 句")
    }
}
