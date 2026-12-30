import Foundation
import Shared
import Testing
@testable import Agent

// 其他 AI 往里存（知识库第 07 张）：照它们那样往共享端口的 /mcp 发，存网址、存文档、拆进知识库三样各走一遍真的后台。
// 只连本机的假 Instagram，模型是假的。内容全是编的。
@Suite struct SaverToolsTests {
    typealias Open = MCPReaderTests.Open
    typealias F = FakeIns

    /// 开着的后台：允许查阅，saving 写要不要也允许存入
    private static func open(_ site: FakeInsPages? = nil, model: ExtractTests.Model? = nil, saving: Bool = true) async throws -> Open {
        let secrets = MemorySecrets()
        let agent = try await TestAgent.start(localAskers: { id, _ in id == "fake" ? model : nil }, programSecrets: secrets,
                                              insPages: site?.endpoints ?? .nobody)
        let readers = ModelSharing(library: agent.agent.library, secrets: secrets, list: .readers)
        let key = try await readers.add(name: "himind").key
        try await readers.turn(true)
        if saving { try await agent.agent.library.setReadersMaySave(true) }
        if model != nil {
            let set = try await agent.post(AIModelAPI.use, .object(["feature": .string("knowledgeSplit"), "model": .string("fake")]), origin: nil)
            #expect(set.status == 200)
        }
        return .init(agent: agent, readers: readers, key: key)
    }

    private static func tools(_ open: Open) async throws -> [String] {
        (try await open.ask("tools/list").body["result"]["tools"].array ?? []).compactMap { $0["name"].string }
    }

    private static let note: [String: JSONValue] = [
        "title": .string("周末/野餐：带什么"), "text": .string("# 野餐清单\n\n垫子要防潮的那一面朝下。"), "by": .string("编的助手"),
    ]

    @Test("没允许存入：几个存的工具不列出来，硬叫也存不进；设置里打开马上就有，关了马上又没有；只改存入不动查阅")
    func gate() async throws {
        let open = try await Self.open(saving: false)
        defer { open.agent.stop() }
        #expect(try await Self.tools(open) == ["search", "read", "tree"])
        let asked: [(String, [String: JSONValue])] = [
            ("save_link", ["url": .string(InsInboxTests.post)]), ("save_note", Self.note), ("add_to_knowledge", ["ids": .array([.string("x/1")])]),
            ("add_to_page", ["page": .string("手冲咖啡")]),
        ]
        for (tool, arguments) in asked {
            let said = try await open.use(tool, arguments)
            #expect(said.failed && said.text.contains("没有允许其他 AI 存入"), "\(tool)：\(said.text)")
        }
        #expect(try open.agent.items().isEmpty)
        #expect(try await InsInboxTests.waiting(open.agent).isEmpty, "收件箱里也没有")

        func turn(_ change: ReadingAPI.Change) async throws -> ReadingAPI.State {
            try TestAgent.decoded(try await open.agent.send("POST", ReadingAPI.change, body: try JSONEncoder().encode(change), origin: nil))
        }
        #expect(try await turn(.init(saving: true)) == .init(on: true, saving: true))
        #expect(try await Self.tools(open) == ["search", "read", "tree", "save_link", "save_note", "add_to_knowledge", "add_to_page"])
        let list = try await open.ask("tools/list").body["result"]["tools"].array ?? []
        #expect(list.map { $0["annotations"]["readOnlyHint"] == .bool(true) } == [true, true, true, false, false, false, false], "存的不能说成只读：对方会不问用户就用")
        #expect(try await open.ask("initialize").body["result"]["instructions"].string?.contains("用户明确说要存时才存") == true)
        #expect(try await turn(.init(saving: false)) == .init(on: true, saving: false))
        #expect(try await Self.tools(open).count == 3)
        let both = try await open.agent.send("POST", ReadingAPI.change, body: Data("{\"on\":true,\"saving\":true}".utf8), origin: nil)
        #expect(both.status == 400, "一回只改一样")
    }

    @Test("存网址：himind 自己收得到的当场收好、回编号，照编号读得到；再存一回说早就存过；没收成的说为什么")
    func collects() async throws {
        let site = try FakeInsPages.start()
        site.put(F.Taken().mixed())
        let open = try await Self.open(site)
        defer { open.agent.stop(); site.stop() }
        let saved = try await open.use("save_link", ["url": .string(InsInboxTests.post + "?igsh=made-up-share")])
        #expect(!saved.failed && saved.text.hasPrefix("已存入 himind") && saved.text.hasSuffix("编号 ins/\(F.code)"), "\(saved.text)")
        #expect(try InsInboxTests.saved(open.agent) == [F.code])
        #expect(try await !open.use("read", ["id": .string("ins/\(F.code)")]).failed)
        #expect(try await InsInboxTests.waiting(open.agent).isEmpty)

        let again = try await open.use("save_link", ["url": .string(InsInboxTests.post)])
        #expect(!again.failed && again.text.hasPrefix("这一条早就存过了") && again.text.hasSuffix("编号 ins/\(F.code)"), "\(again.text)")
        #expect(try InsInboxTests.saved(open.agent).count == 1)

        let lost = try await open.use("save_link", ["url": .string("https://www.instagram.com/p/MadeUpGone0/")])
        #expect(!lost.failed && lost.text.hasPrefix("没有收成："), "\(lost.text)")
        #expect(try await InsInboxTests.waiting(open.agent).map(\.via) == [.assistant], "没收成的留在收件箱，写着是其他 AI 存的")
    }

    @Test("要在 Chrome 里打开的进收件箱，写着是其他 AI 存的；不是网址的、本机的不收")
    func inbox() async throws {
        let open = try await Self.open()
        defer { open.agent.stop() }
        let page = "https://blog.example.com/picnic"
        let said = try await open.use("save_link", ["url": .string(page)])
        #expect(!said.failed && said.text.contains("收件箱") && said.text.contains("Chrome"), "\(said.text)")
        let waiting = try await InsInboxTests.waiting(open.agent)
        #expect(waiting.map(\.url) == [page] && waiting.map(\.via) == [.assistant])
        for bad in ["", "野餐清单", "file:///etc/hosts", "http://127.0.0.1:8080/", "https://a.example.com 再加一句"] {
            let refused = try await open.use("save_link", ["url": .string(bad)])
            #expect(refused.failed, "\(bad)：\(refused.text)")
        }
        #expect(try await InsInboxTests.waiting(open.agent).count == 1)
    }

    @Test("存文档：进「文件」，标题里的斜杠、冒号不碍事，文末写着谁整理的、哪天存的；一样的再存一回不多一份；暂存处不留东西")
    func notes() async throws {
        let open = try await Self.open()
        defer { open.agent.stop() }
        let saved = try await open.use("save_note", Self.note)
        #expect(!saved.failed && saved.text.contains("已存入 himind 的「文件」"), "\(saved.text)")
        let key = String(try #require(saved.text.firstMatch(of: /编号 (\S+)$/)?.1))
        let read = try await open.use("read", ["id": .string(key)])
        #expect(read.text.contains("垫子要防潮的那一面朝下") && read.text.contains("由 编的助手 在对话中整理，2026-11-10 存入"), "\(read.text)")
        #expect(try await open.use("search", ["query": .string("垫子要防潮")]).text.contains("编号 \(key)"), "存了马上搜得到")

        let again = try await open.use("save_note", Self.note)
        #expect(!again.failed && again.text.contains("早就存过了") && again.text.hasSuffix("编号 \(key)"), "\(again.text)")
        #expect(try open.agent.items().count == 1)
        let left = (try? FileManager.default.contentsOfDirectory(atPath: open.agent.agent.library.staging.path)) ?? []
        #expect(left.isEmpty, "\(left)")

        for name in ["title", "text", "by"] {
            var lacking = Self.note
            lacking[name] = .string("  ")
            let refused = try await open.use("save_note", lacking)
            #expect(refused.failed && refused.text.contains(name), "\(refused.text)")
        }
        #expect(try open.agent.items().count == 1)
    }

    @Test("标题当文件名：换行、斜杠、冒号换成空格，开头的点去掉，太长的截短，什么都不剩的叫「未命名」")
    func fileNames() {
        #expect(SaverTools.fileName("周末/野餐：a:b\n清单") == "周末 野餐：a b 清单")
        #expect(SaverTools.fileName("../..") == "未命名" || !SaverTools.fileName("../..").contains("/"))
        #expect(SaverTools.fileName("..藏着的") == "藏着的")
        #expect(SaverTools.fileName(" / ") == "未命名")
        #expect(SaverTools.fileName(String(repeating: "👨‍👩‍👧‍👦", count: 80)).utf8.count <= 240)
    }

    @Test("拆进知识库：照写的方向拆、归进去；拆过的不重拆；一次最多 10 条，不给其他 AI 看的、方向写错的、没有的都不拆")
    func splits() async throws {
        let model = ExtractTests.Model()
        let open = try await Self.open(model: model)
        defer { open.agent.stop() }
        let library = open.agent.agent.library
        for id in ["101", "102"] {
            _ = try await open.agent.post("/v1/collect", FakeTweets.collect(root: id, [FakeTweets.tweet(id, text: ExtractTests.text)]))
        }
        await open.agent.downloaded()
        // 头一个是知识点：窗口里叫「长到知识树」，用户照那个说，拼给模型的还是原来的名字
        let first = try #require(try await library.knowledgeDirections().directions.first(where: \.on)), name = first.name
        let label = try #require(first.label)
        func ask(_ ids: [String], _ directions: [String]) async throws -> (text: String, failed: Bool) {
            try await open.use("add_to_knowledge", ["ids": .array(ids.map { .string($0) }), "directions": .array(directions.map { .string($0) })])
        }
        let hidden = try #require(try await library.extractItem("x/102"))
        _ = try await library.mark(.init(ids: [hidden], withheld: true))
        let refusals: [([String], [String], String)] = [
            ([], [name], "1～10"),
            ((0..<11).map { "x/\($0)" }, [name], "1～10"),
            (["x/101"], ["没有的方向"], "只能写：\(label)、"),
            (["x/404"], [name], "找不到"),
            (["x/101", "x/102"], [name], "找不到"),
        ]
        for (ids, directions, word) in refusals {
            let said = try await ask(ids, directions)
            #expect(said.failed && said.text.contains(word), "\(ids) \(directions)：\(said.text)")
        }
        #expect(model.asked.isEmpty, "没答应拆的，一回都不问模型（会花钱）")

        let begun = try await ask(["x/101", "x/101"], [label])
        #expect(!begun.failed && begun.text.contains("开始拆解 1 条") && begun.text.contains(label), "\(begun.text)")
        await open.agent.agent.extractor.idle()
        #expect(model.directions == [name])
        #expect(try await library.extractHad("x/101").map(\.entries) == [1])

        let again = try await ask(["x/101"], [name])
        #expect(!again.failed && again.text.contains("没有重拆"), "\(again.text)")
        await open.agent.agent.extractor.idle()
        #expect(model.directions == [name], "防：再说一遍就再花一回钱")

        // 开着「每存一条，自己读一遍」：长到知识树的那个不用拆，别的照拆
        _ = try await open.agent.post(KnowledgeAPI.study, .object(["action": .string("on")]), origin: nil)
        let own = try await ask(["x/101"], [label]), other = try #require(try await library.knowledgeDirections().offered.first).name
        #expect(own.failed && own.text.contains("himind 会自己读进知识树"), "\(own.text)")
        let split = try await ask(["x/101"], [other])
        #expect(!split.failed && split.text.contains("拆出来的条目在知识库里"), "\(split.text)")
        await open.agent.agent.extractor.idle()
        #expect(model.directions == [name, other])
    }

    @Test("没选拆解模型：说清楚，不排队")
    func noModel() async throws {
        let open = try await Self.open()
        defer { open.agent.stop() }
        _ = try await open.agent.post("/v1/collect", FakeTweets.collect(root: "101", [FakeTweets.tweet("101", text: ExtractTests.text)]))
        let said = try await open.use("add_to_knowledge", ["ids": .array([.string("x/101")])])
        #expect(said.failed && said.text.contains("模型"), "\(said.text)")
        #expect(try await open.agent.agent.library.listedExtracts().isEmpty)
    }
}
