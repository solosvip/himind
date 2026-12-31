import Foundation
import Testing
@testable import Agent

// 一句话是谁说的，算几处来源（待定 287）：照源头算，不照收藏算；没写是谁的不算；正文里不拿「作者」当说话的人。内容全是编的。
@Suite struct StudyVoiceTests {
    typealias Fact = StudyModel.Fact

    static let zhou = (handle: "zhou", name: "老周"), mi = (handle: "mi", name: "小米")

    /// 又说了一遍同一句，写着是谁说的
    static func again(_ says: String, _ who: String = "") -> Fact { Fact(says: says, who: who, old: StudyTests.warm.says) }

    private static func claim(_ run: StudyTests.Run) async throws -> Knowledge.Claim {
        try #require(try await StudyTests.page(run, "手冲咖啡")?.claims.first { $0.text == StudyTests.warm.says })
    }

    @Test("几个人转述同一个人的话，还是一处：括号里写的是谁转述的、那个人后来才有自己的一页、最后他本人也说了，都一样；另一个人自己这么说，才算已证实")
    func sameSource() async throws {
        let told = Fact(says: StudyTests.warm.says, label: "水温", who: "老周（小林转述）")
        let heard = Self.again("老周讲过，手冲要用 92 度", "老周（阿木转述）"), shop = Fact(says: "老周开了一家豆子店", on: ["老周"], section: "店")
        let himself = Self.again("我冲手冲一直是 92 度"), other = Self.again("试了一个月，手冲 92 度最稳")
        let run = try await StudyTests.start(StudyModel([told, heard, shop, himself, other], pages: StudyTests.pages))
        defer { run.agent.stop() }
        try await StudyTests.keep(run, "101", [told.says])
        #expect(try await Self.claim(run).why == "仅老周一处来源")
        for (id, facts, by) in [("102", [heard, shop], StudyTests.Walk.mu), ("103", [himself], Self.zhou)] {
            try await StudyTests.keep(run, id, facts.map(\.says), by: by)
            let claim = try await Self.claim(run)
            #expect(claim.mark == .single && claim.why == "仅老周一处来源" && claim.supports.last?.item == "x/" + id, "\(claim)")
        }
        let id = try await Self.claim(run).id
        #expect(try run.agent.rows("SELECT who, speaker IS NULL FROM kb_sources WHERE claim = '\(id)' ORDER BY position")
                == [[.text("老周（小林转述）"), .integer(1)], [.text("老周（阿木转述）"), .integer(0)], [.null, .integer(0)]], "头一份那会儿还没有老周这一页")
        try await StudyTests.keep(run, "104", [other.says], by: Self.mi)
        let agreed = try await Self.claim(run)
        #expect(agreed.mark == .confirmed && agreed.why == "老周、小米都这么说" && agreed.supports.count == 4, "\(agreed)")
    }

    @Test("没写是谁说的，几处都算不出是两个人：不标已证实，来源也不写成「仅网友」；来了一个写着名字的，还是一处") func hearsay() async throws {
        let told = Fact(says: StudyTests.warm.says, who: "网友"), second = Self.again("有人试过，手冲 92 度好", "有人"), third = Self.again("手冲我用 92 度")
        let run = try await StudyTests.start(StudyModel([told, second, third], pages: StudyTests.pages))
        defer { run.agent.stop() }
        for (id, fact, by, why, spots) in [("101", told, StudyTests.Walk.lin, "仅一处来源", nil), ("102", second, StudyTests.Walk.mu, "几处都没写是谁说的", 2),
                                           ("103", third, Self.zhou, "仅老周一处写明是谁说的", 3)] as [(String, Fact, (handle: String, name: String), String, Int?)] {
            try await StudyTests.keep(run, id, [fact.says], by: by)
            let claim = try await Self.claim(run)
            #expect(claim.mark == .single && claim.why == why && claim.supports.last?.item == "x/" + id, "\(claim)")
            let page = try run.agent.rows("SELECT f.parent FROM kb_places p JOIN kb_nodes f ON f.id = p.facet WHERE p.claim = '\(claim.id)'")[0][0].text ?? ""
            let rows = try await run.library.pageForTop(page).rows
            #expect(rows.first { $0.id == claim.id }?.spots == spots, "写最上面那几样时，给它看的是几处")
        }
    }

    @Test("交回来的写着「作者认为」：退回去换成名字，说清是哪一条的哪几个字；换不成的照收") func faceless() throws {
        func check(_ text: String, _ short: String = "", _ turned: String = "水温要到 92 度") throws -> StudyCheck {
            try StudyCheckTests.check("""
                {"说法":[{"id":"a1","内容":"\(text)","原话":"滤纸先用热水冲一遍","放在":[{"页":"t1","短句":"\(short)"}]}],
                 "动旧的":[{"id":"c1","怎样":"改成","内容":"\(turned)","原话":"手冲水温提到 92 度就不酸了"}]}
                """)
        }
        #expect(try check("小林认为滤纸要先冲一遍").troubles.isEmpty)
        let text = try check("作者认为滤纸要先冲一遍")
        #expect(text.troubles == ["说法 a1 写着「作者认为」，离开这一份就看不出是谁：换成名字，原文没写是谁的，写「没写是谁」"] && text.kept.claims.count == 1, "\(text.troubles)")
        #expect(try check("滤纸要先冲一遍", "博主建议先冲滤纸").troubles.first?.contains("「博主建议」") == true, "页上那一短句也看")
        #expect(try check("滤纸要先冲一遍", "", "作者说水温要到 92 度").troubles.first?.hasPrefix("c1 改成的那句写着「作者说」") == true)
    }

    @Test("拿「作者」「我」当说话的人的认得出；写了是哪一份的作者、泛泛说作者的、名字里带这两个字的不算", arguments: [
        ("作者认为水要烫一点", "作者认为"), ("据原作者说，豆子放两周", "作者说"), ("豆子放两周，我觉得最好喝", "我觉得"), ("UP主自己试过三种水", "UP主自己试过"),
        ("《冲煮手册》的作者认为水要烫一点", nil), ("作者要在投稿前写明来源", nil), ("作者说明附在稿子后面", nil), ("自我说服没有用", nil), ("小林认为水要烫一点", nil),
        ("这家店是和作者一起开的", "和作者"), ("豆子是作者的朋友送的", "作者的朋友"), ("作者自己烘的豆子", "作者自己"), ("《冲煮手册》的作者自己开店", nil), ("别跟作者们抢", nil),
    ] as [(String, String?)]) func calls(_ text: String, _ found: String?) {
        #expect(Speaker.faceless(in: text) == found)
    }

    @Test("没写是谁的认得出；有名字的、写着是哪份东西的都算有") func unknown() {
        for who in ["", "没写是谁", "网友", "有人", "一位用户", "评论区网友", "某位业内人士", "网友（评论里）", "很多人", "unknown"] { #expect(Speaker.isUnknown(who), "\(who)") }
        for who in ["老周", "老周（评论里）", "某大学的研究", "《冲煮手册》", "有马", "小林的朋友", "@lin"] { #expect(!Speaker.isUnknown(who), "\(who)") }
        #expect(KnowledgeStore.voice(.relayed, "老周（评论里）", author: "小林", item: "x/1") == KnowledgeStore.voice(.author, nil, author: "老周", item: "x/2"))
        #expect(KnowledgeStore.voice(.relayed, "网友", author: "小林", item: "x/1") == "x/1")
    }
}
