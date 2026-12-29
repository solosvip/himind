import Foundation
import Shared
import Testing
@testable import Agent

/// 一套（提示词第 16 张）：先拿几条把图画出来、再喂给后面一条去用的，后面那条记着它的前几步。内容全是编的。
@Suite struct PromptStepsTests {
    typealias G = PromptGatherTests
    typealias T = FakeTweets
    typealias Model = PromptModel
    typealias Pick = PromptModel.Pick

    static let captain = "老船长的三视图，深蓝毛衣，纯色底", tower = "雾里的灯塔，红白条纹，远景"
    static let film = "0-5s: 图一的船长站在船头\n5-10s: 图二的灯塔从雾里出现"
    static let post = "先画两张：\n\(captain)\n\(tower)\n再拿它们做片子：\n\(film)"

    static func picks(_ uses: Int...) -> [Pick] {
        [Pick(captain, category: "人像", title: "船长三视图"), Pick(tower, category: "插画", title: "灯塔远景"),
         Pick(film, kind: "video", category: "剧情", title: "雾里归航", more: ["uses": .array(uses.map { .int(Int64($0)) })])]
    }

    static func start(_ picks: [Pick], _ text: String = post) async throws -> (agent: TestAgent, model: Model, item: Int64) {
        let model = Model { _, _ in .picks(picks) }, agent = try await G.start(model)
        let item = try await G.save(agent, [T.tweet("100", text: text)])
        #expect(try await G.gather(agent, item).made == picks.count)
        return (agent, model, item)
    }

    /// 名单里每条的前几步，写题目
    static func steps(_ agent: TestAgent) async throws -> [String: [String]] {
        let list = try await G.list(agent), titles = Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0.title) })
        return Dictionary(uniqueKeysWithValues: list.compactMap { one in one.steps.map { (one.title, $0.map { titles[$0] ?? "没有了" }) } })
    }

    @Test("成品记着前几步，照先后；提示词.md 里写着先做哪几条；重新整理还是它们，换了说法照新的；前一步彻底删了就没有它") func keeps() async throws {
        let (agent, model, item) = try await Self.start(Self.picks(1, 2))
        defer { agent.stop() }
        #expect(try await Self.steps(agent) == ["雾里归航": ["船长三视图", "灯塔远景"]])
        let made = try await G.list(agent), film = try #require(made.first { $0.kind == .video })
        #expect(try G.page(agent, film).contains("\n先做：船长三视图、灯塔远景\n"))

        try await G.gather(agent, item)
        #expect(try await G.list(agent).map(\.id) == made.map(\.id))
        #expect(try await Self.steps(agent) == ["雾里归航": ["船长三视图", "灯塔远景"]])
        model.now { _, _ in .picks(Self.picks(2)) }
        try await G.gather(agent, item)
        #expect(try await Self.steps(agent) == ["雾里归航": ["灯塔远景"]])

        let tower = try #require(made.first { $0.title == "灯塔远景" })
        #expect(try await G.post(agent, PromptAPI.trash, #"{"ids": [\#(tower.id)], "trashed": true}"#).status == 200)
        #expect(try await Self.steps(agent) == ["雾里归航": ["灯塔远景"]], "只是移到废纸篓，放回来还是一套")
        #expect(try await G.post(agent, PromptAPI.purge, #"{"ids": [\#(tower.id)]}"#).status == 200)
        #expect(try await Self.steps(agent).isEmpty)
    }

    @Test("前几步自己还有更前面的，一起排进来，要用的在前；绕回自己的不会没完没了") func chain() throws {
        typealias A = PromptAnswerTests
        let lines = (1...5).map { "第 \($0) 只纸船漂过石桥，水彩" }, text = try A.text(lines.joined(separator: "\n"))
        func steps(_ uses: [Int: [Int]]) throws -> [[Int]] {
            let picks = lines.indices.map { n in Pick(lines[n], more: ["uses": .array((uses[n + 1] ?? []).map { .int(Int64($0)) })]) }
            return PromptFinding.steps(try A.read(picks, of: text).found).map { $0.map { $0 + 1 } }
        }
        #expect(try steps([3: [1, 2], 4: [3], 5: [4, 1]]) == [[], [], [1, 2], [1, 2, 3], [1, 2, 3, 4]])
        #expect(try steps([1: [2], 2: [1]]) == [[2], [1], [], [], []])
    }

    @Test("合集数条数时，收在一套里的前几步不算") func bundles() async throws {
        typealias B = PromptBundleTests
        let film = Pick(Self.film, kind: "video", category: "剧情", title: "雾里归航", more: ["uses": Model.numbers(1)])
        let (agent, _, _) = try await Self.start(B.lines.map { Pick($0, category: "插画") } + [film], B.post + "\n" + Self.film)
        defer { agent.stop() }
        #expect(try await B.names(agent).allSatisfy { $0 == nil }, "防：墙上只剩九张，还收成一个合集")
    }

    @Test("别的 AI 读成品：写着先照哪几条把图做出来，给编号；移到废纸篓的前一步不提") func reads() async throws {
        typealias R = PromptReadingTests
        let open = try await R.start(Model { _, _ in .picks(Self.picks(1, 2)) })
        defer { open.agent.stop() }
        try await R.gather(open, "100", Self.post)
        let made = try await G.list(open.agent)
        func id(_ title: String) throws -> Int64 { try #require(made.first { $0.title == title }).id }
        let film = try id("雾里归航"), captain = try id("船长三视图"), tower = try id("灯塔远景")
        let page = try await open.use("read", ["id": .string("p\(film)")]).text
        #expect(page.contains("要先照这几条把图做出来，再喂给它：船长三视图（编号 p\(captain)）、灯塔远景（编号 p\(tower)）"), "\(page)")
        #expect(try await G.post(open.agent, PromptAPI.trash, #"{"ids": [\#(captain)], "trashed": true}"#).status == 200)
        let after = try await open.use("read", ["id": .string("p\(film)")]).text
        #expect(after.contains("再喂给它：灯塔远景（编号 p\(tower)）") && !after.contains("船长三视图"), "\(after)")
        #expect(try await !open.use("read", ["id": .string("p\(tower)")]).text.contains("再喂给它"))
    }
}
