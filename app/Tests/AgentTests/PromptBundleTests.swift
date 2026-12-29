import Foundation
import Shared
import Testing
@testable import Agent

/// 一条收藏给了很多条的收成一个合集（提示词第 07 张）：几条算多、叫什么名字、以后变了怎么办。内容全是编的。
@Suite struct PromptBundleTests {
    typealias G = PromptGatherTests
    typealias T = FakeTweets
    typealias Model = PromptModel
    typealias Pick = PromptModel.Pick

    static func line(_ n: Int) -> String { "第 \(n) 只纸船漂过石桥，水彩" }
    static let lines = (1...10).map(line)
    static let post = "十段纸船的提示词 👇 https://t.co/boats\n\(lines.joined(separator: "\n"))\n\(PromptKeepTests.lamp)"

    /// 圈前面几条画图的，外加一条文字的
    static func picks(_ count: Int) -> [Pick] {
        lines.prefix(count).map { Pick($0, category: "插画") } + [Pick(PromptKeepTests.lamp, kind: "text", category: "写作")]
    }

    static func start(_ count: Int) async throws -> (agent: TestAgent, model: Model, item: Int64) {
        let model = Model { _, _ in .picks(picks(count)) }, agent = try await G.start(model)
        let item = try await G.save(agent, [T.tweet("100", text: post)])
        #expect(try await G.gather(agent, item).made == count + 1)
        return (agent, model, item)
    }

    /// 每条在哪个合集里，照名单的先后
    static func names(_ agent: TestAgent) async throws -> [String?] { try await G.list(agent).map(\.collection) }

    @Test("同一类满十条的收成一个，叫收藏自己的题目，网址去掉；别的类、不到十条的不收") func ten() async throws {
        let (agent, _, _) = try await Self.start(10)
        defer { agent.stop() }
        let names = try await Self.names(agent)
        #expect(names == Array(repeating: "十段纸船的提示词", count: 10) + [nil], "\(names)")
        let (few, _, _) = try await Self.start(9)
        defer { few.stop() }
        #expect(try await Self.names(few) == Array(repeating: nil, count: 10))
    }

    @Test("移走几条、放到别的分类，剩下的还在一起；重新整理时再定一回，废纸篓里的也算数，彻底删掉的才不算") func later() async throws {
        let (agent, model, item) = try await Self.start(10)
        defer { agent.stop() }
        let first = try #require(try await G.list(agent).first)
        #expect(try await G.post(agent, PromptAPI.trash, #"{"ids": [\#(first.id)], "trashed": true}"#).status == 200)
        #expect(try await Self.names(agent).compactMap { $0 }.count == 10, "防：移走一条，剩下九条忽然摊得满墙都是")

        try await G.gather(agent, item)
        #expect(try await Self.names(agent).compactMap { $0 }.count == 10, "废纸篓里那一条也算数")

        #expect(try await G.post(agent, PromptAPI.purge, #"{"ids": [\#(first.id)]}"#).status == 200)
        model.now { _, _ in .picks(Array(Self.picks(10).dropFirst())) }
        try await G.gather(agent, item)
        let left = try await G.list(agent)
        #expect(left.count == 10 && left.allSatisfy { $0.collection == nil }, "只剩九条画图的了，不再收着：\(left.map(\.collection))")
    }

    @Test("名字：拿第一行有字的，网址去掉；一整句话的只留头一小句，还太长就截短；一个字都没有的写是谁的") func names() async throws {
        #expect(PromptRecords.headline("🔥🔥\nhttps://t.co/a\n  十段   纸船 \n第二行") == "十段 纸船")
        #expect(PromptRecords.headline("🔥 用 C++ 写的《纸船》（附图）：👇") == "用 C++ 写的《纸船》（附图）", "两头的去掉，正文里的留着")
        #expect(PromptRecords.headline("折纸船以前先问的 10 句话，每句都能单独用，按场景挑一句贴进去，剩下的让它自己想") == "折纸船以前先问的 10 句话", "防：名字是一整句话，占两三行")
        #expect(PromptRecords.headline("收藏吧，100 条纸船提示词（附图）") == "收藏吧，100 条纸船提示词（附图）", "写得下的原样")
        #expect(PromptRecords.headline("收藏吧，这里有整整 100 条折纸船的提示词。照着折就行，连池塘和桥都替你想好了") == "收藏吧，这里有整整 100 条折纸船的提示词", "防：只剩一句招呼")
        #expect(PromptRecords.headline(String(repeating: "长", count: 31)) == String(repeating: "长", count: 29) + "…")
        #expect(PromptRecords.headline(String(repeating: "长", count: 30))?.count == 30)
        #expect(PromptRecords.headline(String(repeating: "长", count: 28) + "【长长长") == String(repeating: "长", count: 28) + "…", "防：停在开着的括号上")
        #expect(PromptRecords.headline("How to fold a paper boat that crosses the whole pond without sinking")
            == "How to fold a paper boat that crosses the whole pond…", "防：英文截在一个词当中")
        #expect(PromptRecords.headline("How to fold a paper boat that floats across the wide pond (with every step drawn)")
            == "How to fold a paper boat that floats across the wide pond", "括号里的补充不要")
        #expect(PromptRecords.headline("Paper Boats 2.5 - how to get 101% of the best boat model ( full folding course)")
            == "Paper Boats 2.5 - how to get 101% of the best boat model", "版本号里的点、太靠前的横线不算停顿")
        #expect(PromptRecords.headline("https://t.co/a\n👇") == nil)
        let model = Model { _, _ in .picks(Self.picks(10)) }, agent = try await G.start(model)
        defer { agent.stop() }
        let item = try await G.save(agent, [T.tweet("100", text: Self.post)])
        try agent.sql("UPDATE items SET lead = '👇' WHERE id = \(item)")
        try await G.gather(agent, item)
        let made = try await G.list(agent)
        #expect(made.first?.collection == "\(made.first?.author ?? "") 的提示词")
    }
}
