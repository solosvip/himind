import Foundation
import Shared
import Testing
@testable import Agent

// 相近的项目（GitHub这条线第 10 张）：点开一个 GitHub 项目，列出收着的别的项目里和它最像的几个。项目全是编的；
// 谁和谁像由假向量服务照「概念.json」定（SemanticSearchTests.Ready）：「字幕」「记账」「视频」各占一维，说的一样是 1，两样里有一样相同是 0.71，三样里一样是 0.58。
@Suite struct RelatedProjectsTests {
    typealias G = FakeGitHub
    static let concepts = ["字幕": 0, "记账": 1, "视频": 2]

    struct Desk {
        let ready: SemanticSearchTests.Ready
        var agent: TestAgent { ready.agent }

        static func open() async throws -> Desk {
            Desk(ready: try await SemanticSearchTests.Ready.start(concepts: RelatedProjectsTests.concepts, downloadMedia: false))
        }

        /// 收下几个，编号照先后从 1 起；readme 不写是一句不相干的
        func save(_ projects: [(name: String, line: String)], readme: String = "<p>先装上再说。</p>", from first: Int = 1) async throws {
            for (index, one) in projects.enumerated() {
                let id = String(900_200_000 + first + index)
                let extra: [String: JSONValue] = ["description": .string(one.line), "topics": .array([])]
                let raw = G.project(name: one.name, id: id, readme: G.readme(readme), extra: extra, without: ["cover"])
                #expect(try await agent.post("/v1/collect", G.collect(id: id, raw: raw)).status == 200)
            }
        }

        func settle() async throws { try await SemanticSearchTests().settled(agent) }

        func related(_ id: Int64) async throws -> [WindowAPI.Item] {
            let reply = try await agent.get("\(RelatedAPI.path)?id=\(id)")
            guard reply.status == 200 else { throw RawHTTP.Failure(description: "相近的项目回了 \(reply.status)：\(reply.body)") }
            return try WindowAPI.decoder.decode(WindowAPI.Items.self, from: reply.data).items
        }

        func ids(_ id: Int64) async throws -> [Int64] { try await related(id).map(\.id) }
    }

    @Test("做字幕的互相列得出来，记账的不在里面；最像的在前，不够像的不列，最多四个；回来的就是列表那一行；说明书后面顺口提到的不算")
    func finds() async throws {
        let desk = try await Desk.open()
        defer { desk.ready.stop() }
        try await desk.save([
            ("subtitle-bee", "给视频自动配字幕"), ("caption-fox", "翻译字幕的小工具"), ("sub-otter", "校对字幕的时间轴"),
            ("clip-barn", "管一管攒下来的视频"), ("all-in-one", "剪视频、配字幕、顺手记账"),
        ])
        // 记账的：说明书很长，最后一段提了一句字幕（在第二段以后，不拿来比）
        let long = (0..<3).map { "<p>\($0)" + String(repeating: "每天把花了多少写下来。", count: 40) + "</p>" }.joined() + "<p>以后也许会做字幕。</p>"
        try await desk.save([("penny-jar", "每天记账的小本子")], readme: long, from: 6)
        try await desk.settle()
        let last = try await SemanticSearchTests().passages(desk.agent, 6).filter { $0.media == nil }
        #expect(last.count > 1 && last.last?.text.contains("字幕") == true && last.first?.text.contains("字幕") == false, "考题没摆对：\(last.count) 段")

        #expect(try await desk.ids(2) == [3, 1], "翻译字幕的：校对字幕的最像，配字幕的也像；什么都做的不够像，记账的不相干")
        #expect(try await desk.ids(3) == [2, 1])
        #expect(try await desk.ids(1) == [5, 4, 3, 2], "两样都沾的最像")
        #expect(try await desk.ids(6) == [], "防：说明书最后提了一句字幕，就和做字幕的列在一起")

        let first = try #require(try await desk.related(2).first)
        #expect(first.source == "github" && first.lead == "sub-otter" && first.authorHandle == G.owner)
        #expect(first.summary == "校对字幕的时间轴", "防：窗口拿到的那一行没有一句话")

        try await desk.save([("sub-lynx", "再校对一遍字幕")], from: 7)
        try await desk.settle()
        #expect(try await desk.ids(1) == [5, 7, 4, 3], "够像的有五个，只列最像的四个；一样像的新收的在前")
    }

    @Test("废纸篓里的不列，放回来又列；废纸篓里的那个自己也不找；不是 GitHub 的、没有这一条的回空的")
    func skipsTrash() async throws {
        let desk = try await Desk.open()
        defer { desk.ready.stop() }
        try await desk.save([("caption-fox", "翻译字幕的小工具"), ("sub-otter", "校对字幕的时间轴"), ("sub-lynx", "再校对一遍字幕")])
        _ = try await desk.agent.post("/v1/collect", FakeTweets.collect(root: "500", [FakeTweets.tweet("500", handle: "ann", text: "字幕怎么配才好看")]))
        try await desk.settle()
        #expect(try await desk.ids(1) == [3, 2], "推文说的也是字幕，不在里面")
        func trash(_ on: Bool) async throws {
            _ = try await desk.agent.post(TrashAPI.trash, .object(["ids": .array([.int(3)]), "trashed": .bool(on)]), origin: nil)
        }
        try await trash(true)
        #expect(try await desk.ids(1) == [2], "防：扔掉的还列着，点过去是废纸篓里的")
        #expect(try await desk.ids(3) == [])
        try await trash(false)
        #expect(try await desk.ids(1) == [3, 2])
        #expect(try await desk.ids(4) == [], "推文没有相近的项目")
        #expect(try await desk.ids(99) == [])
        #expect(try await desk.agent.get(RelatedAPI.path).status == 400, "没写编号")
    }

    @Test("只有一个项目、还没算好、关了语义搜索，都回空的；算好了、又打开了就列得出来")
    func emptyUntilReady() async throws {
        let desk = try await Desk.open()
        defer { desk.ready.stop() }
        try await desk.save([("caption-fox", "翻译字幕的小工具")])
        try await desk.settle()
        #expect(try await desk.ids(1) == [], "只有它自己")

        let hold = desk.ready.model.appending(path: "先别回.txt")
        try Data().write(to: hold)
        try await desk.save([("sub-otter", "校对字幕的时间轴")], from: 2)
        #expect(try await desk.ids(1) == [], "第二个还没算好")
        #expect(try await desk.ids(2) == [], "自己还没算好")
        try FileManager.default.removeItem(at: hold)
        try await desk.settle()
        #expect(try await desk.ids(1) == [2])

        try await desk.agent.act(.off)
        #expect(try await desk.ids(1) == [], "关了语义搜索，和按意思搜一个规矩")
        try await desk.agent.act(.on)
        try await SemanticSearchTests().until { try await desk.ids(1) == [2] }
    }

    @Test("三千个项目也只碰每个最前面那一段：照编号和第几段找，不把几个 GB 的向量从头翻一遍")
    func byPlace() throws {
        let folder = TestTemp.root.appending(path: "himind-related-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        _ = try SemanticIndex(folder: folder)
        let file = try #require(FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL }.first { $0.lastPathComponent == SemanticIndex.fileName })
        let database = try SQLite(path: file.path, readOnly: true)
        let sql = "EXPLAIN QUERY PLAN SELECT item_id, vector FROM passages " + SemanticIndex.pickingHeads(3000)
        let plan = try database.rows(sql, (1...3000).map { .integer($0) }).compactMap { $0.last?.text }
        #expect(plan.count == 1 && plan[0].contains("(item_id=? AND seq=?)"), "\(plan)")
    }
}
