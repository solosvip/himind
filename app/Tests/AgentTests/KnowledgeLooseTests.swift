import Foundation
import Shared
import Testing
@testable import Agent

// 一页归在另一页下面，和树上没地方放的几页（知识库第 38 张）：照 AI 想放的地方收成一摞，整摞放、单独挪一页、以后的跟过去；
// 可能是同一样的两页，合成一页、说不是。像插件那样存一条，自己读、自己写；内容全是编的。
@Suite struct KnowledgeLooseTests {
    typealias S = StudyTests
    typealias Fact = StudyModel.Fact

    /// 一页三句，够上树
    static func three(_ page: String) -> [Fact] { (1...3).map { Fact(says: "\(page)的第\($0)件事", on: [page], section: "说法") } }

    static let names = ["小林", "老王", "小林的工作室", "阿青", "阿木", "小番茄", "阳台那棵番茄"]
    static let pages: [StudyModel.Page] = [
        .init(name: "小林", what: "写咖啡的人", under: "人"), .init(name: "老王", what: "修车的人", under: "人"),
        .init(name: "小林的工作室", what: "小林烘豆子的地方", under: "小林"), .init(name: "阿青", under: "人"), .init(name: "阿木", under: "人"),
        .init(name: "小番茄", what: "家里种的一棵番茄"), .init(name: "阳台那棵番茄", what: "阳台上的番茄", maybe: "小番茄"),
    ]

    static func start() async throws -> S.Run { try await S.start(.init(names.flatMap(three), pages: pages)) }

    static func keep(_ run: S.Run, _ id: String, _ pages: String...) async throws { try await S.keep(run, id, pages.flatMap { three($0).map(\.says) }) }

    static func waiting(_ run: S.Run) async throws -> Knowledge.Waiting { try await run.library.withKnowledge { try $0.waiting(offset: 0, limit: 50) } }

    @discardableResult
    static func change(_ run: S.Run, _ change: Knowledge.Change) async throws -> Knowledge.Changed {
        let reply = try await run.library.withKnowledge { try $0.change(change, at: TestAgent.now).reply }
        #expect(try await KnowledgeTreeTests.broken(run.library).isEmpty)
        return reply
    }

    /// 这一页在哪：上面几层的名字
    static func place(_ run: S.Run, _ name: String) async throws -> [String] {
        let page = try #require(try await S.page(run, name))
        return (page.path + (page.above ?? [])).map(\.name)
    }

    static func id(_ run: S.Run, _ name: String) async throws -> String { try #require(try await S.page(run, name)).id }

    @Test("树上没有的一处：想放在那儿的几页收成一摞，归在它们下面的跟着走；新增同名的主干，整摞上去，撤掉又回来；主干改了名，以后的照样跟过去")
    func stack() async throws {
        let run = try await Self.start()
        defer { run.agent.stop() }
        try await Self.keep(run, "101", "小林", "老王", "小林的工作室")
        let waiting = try await Self.waiting(run), stack = try #require(waiting.stacks.first)
        #expect(waiting.stacks.count == 1 && stack.name == "人" && stack.why == "现有的主干、分支里没有「人」" && stack.near == nil, "\(waiting.stacks)")
        #expect(stack.pages.map(\.name) == ["小林", "老王"] && stack.pages.map(\.below) == [1, 0] && stack.id == stack.pages[0].id)
        #expect(stack.pages.map(\.line) == ["写咖啡的人", "修车的人"] && stack.pages.map(\.items) == [1, 1] && stack.pages.map(\.path) == [nil, nil])
        func counts() async throws -> [Int] {
            let tree = try await run.library.withKnowledge { try $0.tree(.gmt, now: TestAgent.now) }
            return [tree.waiting, tree.totals.topics]
        }
        #expect(try await counts() == [1, 0])

        let made = try await Self.change(run, .init(op: .create, kind: .trunk, name: "人"))
        #expect(try await Self.waiting(run).stacks.isEmpty)
        #expect(try await counts() == [0, 3])
        #expect(try await Self.place(run, "小林的工作室") == ["人", "小林"])
        let row = try #require(try await run.library.withKnowledge { try $0.branch(made.id ?? "", rows: 6) }.groups.first?.rows.first { $0.name == "小林" })
        #expect(row.below?.map { [$0.name, $0.short] } == [["小林的工作室", "工作室"]] && row.doubts == nil, "\(row)")
        #expect(try await S.recent(run).first?.did.map(\.text) == ["移动到「人」", "移动到「人」", "移动到「人 › 小林」"])

        try await Self.change(run, .init(op: .undo, turn: made.turn))
        #expect(try await Self.waiting(run).stacks == waiting.stacks, "撤掉以后又是那一摞")
        let again = try await Self.change(run, .init(op: .create, kind: .trunk, name: "人"))
        try await Self.change(run, .init(op: .edit, id: again.id, field: "name", text: "人物"))
        try await Self.keep(run, "102", "阿青")
        #expect(try await Self.place(run, "阿青") == ["人物"], "主干改过名，想放在「人」的照样跟过去")
    }

    @Test("放到别处：只挪其中一页的，剩下的还等着；整摞放好了，以后想放在那儿的也跟着去") func elsewhere() async throws {
        let run = try await Self.start()
        defer { run.agent.stop() }
        try await Self.keep(run, "101", "小林", "老王", "小林的工作室")
        let coffee = try #require(try await run.library.withKnowledge { try $0.shape.trunks().first?.id })
        let friends = try #require(try await Self.change(run, .init(op: .create, to: coffee, kind: .branch, name: "熟人")).id)
        try await Self.change(run, .init(op: .move, ids: [Self.id(run, "老王")], to: coffee))
        try await Self.keep(run, "102", "阿青")
        let left = try #require(try await Self.waiting(run).stacks.first)
        #expect(left.pages.map(\.name) == ["小林", "阿青"], "老王单独挪走了，别的不跟：\(left)")

        try await Self.change(run, .init(op: .move, ids: left.pages.map(\.id), to: friends))
        #expect(try await Self.waiting(run).stacks.isEmpty)
        #expect(try await Self.place(run, "小林的工作室") == ["咖啡", "熟人", "小林"])
        try await Self.keep(run, "103", "阿木")
        #expect(try await Self.place(run, "阿木") == ["咖啡", "熟人"], "整摞放过去的，以后的也放那儿")
        #expect(try await Self.place(run, "老王") == ["咖啡"], "用户放的不动")
    }

    @Test("上面那一页删掉了、并掉了：归在它下面的不丢，去它原来在的地方、去并成的那一页；还没上树的照样等着") func parents() async throws {
        let run = try await Self.start()
        defer { run.agent.stop() }
        try await Self.keep(run, "101", "小林", "老王", "小林的工作室")
        let lin = try await Self.id(run, "小林"), wang = try await Self.id(run, "老王"), room = try await Self.id(run, "小林的工作室")
        let gone = try await Self.change(run, .init(op: .remove, id: lin))
        #expect(try await Self.waiting(run).stacks.map { $0.pages.map(\.name) } == [["老王", "小林的工作室"]], "上面那页没了，它自己等着")
        try await Self.change(run, .init(op: .undo, turn: gone.turn))

        let trunk = try #require(try await Self.change(run, .init(op: .create, kind: .trunk, name: "人")).id)
        let removed = try await Self.change(run, .init(op: .remove, id: lin))
        #expect(try await Self.place(run, "小林的工作室") == ["人"])
        try await Self.change(run, .init(op: .undo, turn: removed.turn))
        let merged = try await Self.change(run, .init(op: .merge, ids: [lin], into: wang))
        #expect(try await Self.place(run, "小林的工作室") == ["人", "老王"])
        #expect(try await S.page(run, "老王")?.aliases == ["小林"], "并掉的那页原来的名字，也算一个叫法")
        try await Self.change(run, .init(op: .undo, turn: merged.turn))
        #expect(try await Self.place(run, "小林的工作室") == ["人", "小林"])

        // 放到一个主题下面：不绕圈，分支放不进主题
        for (change, status) in [(Knowledge.Change(op: .move, ids: [lin], to: room), 409), (.init(op: .move, ids: [trunk], to: wang), 400)] {
            await #expect(performing: { _ = try await Self.change(run, change) }, throws: { ($0 as? Rejection)?.status == status })
        }
        try await Self.change(run, .init(op: .move, ids: [room], to: wang))
        #expect(try await Self.place(run, "小林的工作室") == ["人", "老王"])
        #expect(try await S.recent(run).first?.did.map(\.text) == ["从「人 › 小林」移动到「人 › 老王」"])
    }

    @Test("撤回放上树的那一回：后来归在它下面的不跟着掉，去它原来在的那一处；放它的主干也跟着没了的，各回以前在的地方；再撤一次都回去")
    func undone() async throws {
        let run = try await Self.start()
        defer { run.agent.stop() }
        try await Self.keep(run, "101", "小林", "老王")
        let coffee = try #require(try await run.library.withKnowledge { try $0.shape.trunks().first?.id })
        let friends = try #require(try await Self.change(run, .init(op: .create, to: coffee, kind: .branch, name: "熟人")).id)
        let lin = try await Self.id(run, "小林"), wang = try await Self.id(run, "老王")
        let up = try await Self.change(run, .init(op: .move, ids: [lin], to: friends))
        try await Self.keep(run, "102", "小林的工作室")
        try await Self.change(run, .init(op: .move, ids: [wang], to: lin))
        func places() async throws -> [[String]] { [try await Self.place(run, "小林的工作室"), try await Self.place(run, "老王")] }
        let under = Array(repeating: ["咖啡", "熟人", "小林"], count: 2)
        #expect(try await places() == under)

        let down = try await Self.change(run, .init(op: .undo, turn: up.turn))
        #expect(try await Self.waiting(run).stacks.map { $0.pages.map(\.name) } == [["小林"]], "只有它自己回去等着")
        #expect(try await places() == [["咖啡", "熟人"], ["咖啡", "熟人"]])
        try await Self.change(run, .init(op: .undo, turn: down.turn))
        #expect(try await places() == under, "又放回去了，跟着回到它下面")

        // 放它的主干是那一回新添的：主干没了，用户后来挪进来的回原来在的分支；从来没在别处待过的跟着它
        try await Self.change(run, .init(op: .undo, turn: up.turn))
        let made = try await Self.change(run, .init(op: .create, kind: .trunk, name: "人"))
        #expect(try await Self.place(run, "小林") == ["人"])
        try await Self.change(run, .init(op: .move, ids: [wang], to: lin))
        try await Self.change(run, .init(op: .undo, turn: made.turn))
        #expect(try await Self.waiting(run).stacks.map { $0.pages.map(\.name) } == [["小林"]])
        #expect(try await places() == [["咖啡", "熟人"], ["咖啡", "熟人"]])
        #expect(try await run.library.withKnowledge { try $0.shape.trunks().map(\.name) } == ["咖啡"])
    }

    @Test("两页写着互相归在对方下面：不绕圈，收成一摞；放好头一页，另一页跟着上去") func circle() async throws {
        let run = try await Self.start()
        defer { run.agent.stop() }
        try await Self.keep(run, "101", "小林", "老王")
        let lin = try await Self.id(run, "小林"), wang = try await Self.id(run, "老王")
        for (page, above) in [(lin, wang), (wang, lin)] {
            _ = try await run.library.withKnowledge { store in
                try store.turn(.ai, at: TestAgent.now) { try $0.update(.nodes, page, ["wants": .text(above)]) }.id
            }
        }
        let stack = try #require(try await Self.waiting(run).stacks.first), top = try #require(stack.pages.first)
        #expect(stack.name == nil && stack.why == "还没有合适的主干或分支" && stack.pages.count == 1 && top.id == min(lin, wang) && top.below == 1, "\(stack)")
        let coffee = try #require(try await run.library.withKnowledge { try $0.shape.trunks().first?.id })
        try await Self.change(run, .init(op: .move, ids: [top.id], to: coffee))
        #expect(try await Self.waiting(run).stacks.isEmpty)
        #expect(try await Set([Self.place(run, "小林"), Self.place(run, "老王")]) == [["咖啡"], ["咖啡", top.name]])
    }

    @Test("可能是同一样的两页：没点以前都不动，写着凭什么；合成一页，说法、名字、出处都在，撤得回来；说了不是，以后不再提")
    func twins() async throws {
        let run = try await Self.start()
        defer { run.agent.stop() }
        try await Self.keep(run, "101", "小番茄")
        let texts = Self.three("小番茄").map(\.says), others = Self.three("阳台那棵番茄").map(\.says)
        try await S.keep(run, "102", others + ["也有人叫它小番茄"], by: SettlerTests.mu)
        let twin = try #require(try await Self.waiting(run).twins.first), ids = twin.pages.map(\.id)
        #expect(twin.pages.map(\.name) == ["阳台那棵番茄", "小番茄"] && twin.why == StudyModel.looksAlike && twin.pages.map(\.path) == [["咖啡"], ["咖啡"]], "\(twin)")
        #expect(try await run.library.withKnowledge { try $0.waitingCount() } == 1)
        #expect(try await S.texts(run, "小番茄") == texts)

        let before = try await KnowledgeTreeTests.snapshot(run.library)
        let merged = try await Self.change(run, .init(op: .merge, ids: [ids[0]], into: ids[1]))
        let page = try #require(try await S.page(run, "小番茄"))
        #expect(Set(page.claims.map(\.text)) == Set(texts + others) && page.aliases == ["阳台那棵番茄"], "\(page)")
        #expect(Set(page.sources.map(\.key)) == ["x/101", "x/102"])
        #expect(try await Self.waiting(run).twins.isEmpty)
        try await Self.change(run, .init(op: .undo, turn: merged.turn))
        #expect(try await KnowledgeTreeTests.snapshot(run.library) == before)

        let apart = try await Self.change(run, .init(op: .apart, ids: ids))
        #expect(try await Self.waiting(run).twins.isEmpty)
        try await Self.change(run, .init(op: .undo, turn: apart.turn))
        #expect(try await Self.waiting(run).twins.count == 1)
        try await Self.change(run, .init(op: .apart, ids: ids))
        // 后来又有一份说它们是同一样：用户说过不是，不并，也不再提
        run.model.now { kind, _ in
            guard kind == .read else { return .usual }
            return .edits { reply, seen in
                reply.joins = [.object(["留": .string(seen.page("小番茄") ?? "没给它看"), "并进来": .string(seen.page("阳台那棵番茄") ?? "没给它看"),
                                        "凭什么": .string("又看了一遍")])]
            }
        }
        try await S.keep(run, "103", ["小番茄和阳台那棵番茄都浇了水", "阿木的第1件事"])
        #expect(try await S.page(run, "阳台那棵番茄") != nil)
        #expect(try await Self.waiting(run).twins.isEmpty)
    }

    @Test("写在上面那一页里的叫法：重的字去掉；剩一个字、剩英文词的，去掉以后撞了的，写全名") func shorts() {
        func shorts(_ names: [String], under: String...) -> [String] {
            let found = KnowledgeWording.shorts(names.map { ($0, $0) }, under: under)
            return names.map { found[$0] ?? $0 }
        }
        #expect(shorts(["陆小满的过敏和忌口", "陆小满", "满满：幼儿园", "合唱团"], under: "陆小满", "满满") == ["过敏和忌口", "陆小满", "幼儿园", "合唱团"])
        #expect(shorts(["红烧肉（毛氏）", "红烧肉 做法一", "隔离车厢法（1890）"], under: "红烧肉") == ["毛氏", "做法一", "隔离车厢法"])
        #expect(shorts(["小林家河边的店面", "小林、阿木的旧书摊", "小林的猫"], under: "小林") == ["小林家河边的店面", "小林、阿木的旧书摊", "小林的猫"],
                "名字后面直接接着别的字：去掉就念不通")
        #expect(shorts(["Claude Code", "Claude 的脾气", "上海人"], under: "Claude", "上海") == ["Claude Code", "脾气", "上海人"])
        #expect(shorts(["小林的店面", "小林：店面"], under: "小林") == ["小林的店面", "小林：店面"], "都剩「店面」，分不出来")
    }
}
