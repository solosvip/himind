import Foundation
import Shared
import Testing
@testable import Agent

// 其他 AI 经 MCP 看收藏和知识库（知识库第 07 张）：照它们那样往共享端口的 /mcp 发，从头到尾走真的后台。内容全是编的。
@Suite struct MCPReaderTests {
    typealias F = KnowledgeFindFixtures

    /// 开着的后台、和一把能看收藏的密钥
    struct Open {
        let agent: TestAgent
        let readers: ModelSharing
        let key: String

        static func start(on: Bool = true) async throws -> Open {
            let secrets = MemorySecrets()
            let agent = try await TestAgent.start(programSecrets: secrets)
            let readers = ModelSharing(library: agent.agent.library, secrets: secrets, list: .readers)
            let key = try await readers.add(name: "himind").key
            try await readers.turn(on)
            return .init(agent: agent, readers: readers, key: key)
        }

        func ask(_ method: String, _ params: JSONValue = .object([:]), id: JSONValue = .int(1)) async throws -> TestAgent.Reply {
            let json = JSONValue.object(["jsonrpc": .string("2.0"), "id": id, "method": .string(method), "params": params])
            return try await agent.outside("POST", MCPDoor.path, json: json, key: key)
        }

        /// 用一回工具，回它给的字和算不算出错
        func use(_ tool: String, _ arguments: [String: JSONValue] = [:]) async throws -> (text: String, failed: Bool) {
            let reply = try await ask("tools/call", .object(["name": .string(tool), "arguments": .object(arguments)]))
            guard let text = reply.body["result"]["content"].array?.first?["text"].string else {
                throw RawHTTP.Failure(description: "工具没回字：\(reply.body)")
            }
            return (text, reply.body["result"]["isError"] == .bool(true))
        }
    }

    @Test("开关和密钥：没允许时回 403；没带、带错回 401；用本地模型的密钥看不了收藏，看收藏的密钥也用不了模型；网页里发的不收")
    func keys() async throws {
        let open = try await Open.start(on: false)
        defer { open.agent.stop() }
        let off = try await open.ask("tools/list")
        #expect(off.status == 403 && off.body["error"]["code"].string == "reading_off", "\(off.body)")
        try await open.readers.turn(true)
        #expect(try await open.ask("tools/list").status == 200)

        let model = try await open.agent.shareTo().key
        let ping = JSONValue.object(["jsonrpc": .string("2.0"), "id": .int(1), "method": .string("ping")])
        for wrong in [nil, "hm-wrong", model] {
            #expect(try await open.agent.outside("POST", MCPDoor.path, json: ping, key: wrong).status == 401)
        }
        #expect(try await open.agent.outside("GET", "/v1/models", key: open.key).status == 401, "看收藏的密钥用不了模型")
        let page = try await open.agent.outside("POST", MCPDoor.path, json: ping, key: open.key, origin: "https://example.com")
        #expect(page.status == 403, "防：网页拿到密钥也读不走收藏")
    }

    @Test("照 MCP 的规矩收发：对版本、列三个只读的工具、通知回 202、不认得的回错、GET 回 405；只有用工具才记一笔")
    func protocolRules() async throws {
        let open = try await Open.start()
        defer { open.agent.stop() }
        for version in MCPDoor.versions {
            let hello = try await open.ask("initialize", .object(["protocolVersion": .string(version)]))
            #expect(hello.body["result"]["protocolVersion"].string == version)
            #expect(hello.body["result"]["instructions"].string == ReaderTools.guide)
        }
        let newer = try await open.ask("initialize", .object(["protocolVersion": .string("2099-01-01")]))
        #expect(newer.body["result"]["protocolVersion"].string == MCPDoor.versions[0], "不认得的版本回最新的那一版")

        let list = try await open.ask("tools/list", id: .string("a"))
        let tools = try #require(list.body["result"]["tools"].array)
        #expect(list.body["id"].string == "a", "编号原样带回去")
        #expect(tools.compactMap { $0["name"].string } == ["search", "read", "tree"])
        #expect(tools.allSatisfy { $0["annotations"]["readOnlyHint"] == .bool(true) && $0["inputSchema"]["type"].string == "object" })

        let note = JSONValue.object(["jsonrpc": .string("2.0"), "method": .string("notifications/initialized")])
        let told = try await open.agent.outside("POST", MCPDoor.path, json: note, key: open.key)
        #expect(told.status == 202 && told.data.isEmpty)
        #expect(try await open.ask("server/discover").body["error"]["code"].int == -32601)
        #expect(try await open.ask("tools/call", .object(["name": .string("delete")])).body["error"]["code"].int == -32602)
        let broken = try await open.agent.outside("POST", MCPDoor.path, json: .string("不是一份请求"), key: open.key)
        #expect(broken.body["error"]["code"].int == -32600)
        let get = try await open.agent.outside("GET", MCPDoor.path, key: open.key)
        #expect(get.status == 405 && get.headers["allow"] == "POST")

        let library = open.agent.agent.library
        #expect(try await library.storedSharing(.readers).programs.first?.requests == 0, "连上、列工具不算用")
        _ = try await open.use("tree")
        #expect(try await library.storedSharing(.readers).programs.first?.requests == 1)
        #expect(try await library.storedSharing(.models).programs.isEmpty, "不记到本地模型那一份里")
    }

    @Test("名单里每条写着哪天发的；原文没写的写「没写日子」（防：写成存下的那天，旧文章看着像新的）") func days() async throws {
        let open = try await Open.start()
        defer { open.agent.stop() }
        for (id, without) in [("blog.example.com/dated", []), ("blog.example.com/plain", ["published"])] {
            let page = FakeWeb.page(url: "https://" + id, title: "旧城墙的修法 " + id.suffix(5), without: without)
            #expect(try await open.agent.post("/v1/collect", FakeWeb.collect(id: id, raw: page)).status == 200)
        }
        let found = try await open.use("search", ["query": .string("旧城墙的修法")]).text.components(separatedBy: "\n")
        func line(after title: String) -> String? { found.firstIndex { $0.hasPrefix("### ") && $0.hasSuffix(title) }.map { found[$0 + 1] } }
        let day = LocalTime.day(Date(timeIntervalSince1970: TimeInterval(FakeWeb.published)), await open.agent.agent.library.timeZone)
        #expect(line(after: "dated")?.contains(" · 发布 \(day) · 存于 2026-11-10") == true, "\(found)")
        #expect(line(after: "plain")?.contains(" · 没写日子 · 存于 2026-11-10") == true, "\(found)")
    }

    @Test("问一句话，主题、说法、收藏都找得到；照列出来的编号读得到主题、条目、收藏，说法带标记、原话和网址；知识树列得全")
    func findsAndReads() async throws {
        let open = try await Open.start()
        defer { open.agent.stop() }
        let ids = try await F.build(open.agent.agent.library, Array(F.subjects.prefix(3)))
        let found = try await open.use("search", ["query": .string("咖啡喝起来太酸")])
        #expect(!found.failed && found.text.contains("## 知识库") && found.text.contains("编号 \(ids[0])"), "\(found.text)")
        let kept = try await open.use("search", ["query": .string("咖啡豆磨细"), "source": .string("X")])
        #expect(kept.text.contains("## 收藏") && kept.text.contains("编号 x/9100"), "\(kept.text)")
        #expect(!kept.text.contains("## 知识库"), "指定了平台就只找收藏")

        let topic = try await open.use("read", ["id": .string(ids[0])])
        #expect(topic.text.hasPrefix("# 手冲咖啡发酸") && topic.text.contains("发酸先把咖啡豆磨细一点"), "\(topic.text)")
        #expect(topic.text.contains("〔单一来源〕") && topic.text.contains("原话「") && topic.text.contains("https://"), "\(topic.text)")
        #expect(!topic.text.contains("[^"), "正文里的脚注要换成看得懂的标记")
        let item = try await open.use("read", ["id": .string("x/9100")])
        #expect(item.text.contains("闷蒸三十秒让二氧化碳排出来"), "\(item.text)")
        let id = try #require(found.text.firstMatch(of: /编号 (e\w+)/)?.1)
        let entry = try await open.use("read", ["id": .string(String(id))])
        #expect(entry.text.contains("拆自") && entry.text.contains("编号 x/9100"), "\(entry.text)")

        let tree = try await open.use("tree")
        #expect(tree.text.contains("3 个主题") && ids.allSatisfy { tree.text.contains("编号 \($0)") }, "\(tree.text)")
    }

    @Test("一个主题给它看的先后：一句话、结论、常见误解、还缺的，再是一节节正文，凭据在最后（防：一回读不完全文的，头几行全是背景，看不到该选什么）")
    func decidesFirst() async throws {
        typealias Section = KnowledgeSectionTests
        let (library, spot, _, _) = try await Section.tree()
        try await Section.Write.settle(library, [
            .init(op: .facet, topic: spot.topic, name: "常见误解", ref: "$1"), .init(op: .write, facet: "$1", text: "- **加盐能去酸**[^\(spot.warm)]：其实只会咸"),
            .init(op: .gap, topic: spot.topic, text: "浅烘的豆子要不要再高几度", why: "几条都没讲"),
        ], after: 1)
        let topic = try await library.knowledgeTopic(spot.topic), text = ReaderPages.topic(topic, timeZone: .gmt).text
        let heads = text.split(separator: "\n").filter { $0.hasPrefix("## ") }.map { String($0.dropFirst(3)) }
        let written = topic.facets.map(\.name).filter { name in !["结论", "常见误解"].contains(name) && heads.contains(name) }
        #expect(Array(heads.prefix(3 + written.count)) == ["结论", "常见误解", "还缺的"] + written && written.contains("味道") && written.last == "有争议", "\(heads)")
        #expect(heads.count == Set(heads).count && heads.contains("每句说法凭什么"), "一节只写一回：\(heads)")
        #expect(text.contains("| 冲出来是酸的 | 水温提两三度") && !text.contains("[^"), "\(text)")
    }

    @Test("看不成的说清楚：没写找什么、日子不对、没有的平台、不认识的编号、废纸篓里的收藏")
    func refusals() async throws {
        let open = try await Open.start()
        defer { open.agent.stop() }
        let library = open.agent.agent.library
        let key = try await KnowledgeLibraryTests.keep(library, "9500", "编的一条：雨伞晾干再收。")
        #expect(try await open.use("read", ["id": .string(key)]).failed == false)
        let asked: [(String, [String: JSONValue], String)] = [
            ("search", [:], "query"),
            ("search", ["from": .string("11/03")], "2026-11-03"),
            ("search", ["from": .string("2026-11-05"), "to": .string("2026-11-01")], "不能晚于"),
            ("search", ["query": .string("伞"), "source": .string("没有的平台")], "只能写"),
            ("read", ["id": .string("9500")], "不认识"),
            ("read", ["id": .string("x/404")], "找不到"),
        ]
        for (tool, arguments, word) in asked {
            let said = try await open.use(tool, arguments)
            #expect(said.failed && said.text.contains(word), "\(tool) \(arguments)：\(said.text)")
        }
        let id = try #require(try await library.extractItem(key))
        _ = try await library.trash(.init(ids: [id], trashed: true))
        #expect(try await open.use("read", ["id": .string(key)]).failed, "扔进废纸篓的读不到")
        #expect(try await open.use("search", ["query": .string("雨伞晾干")]).text.contains("没有找到"), "也搜不到")
    }

    @Test("长的分几回给：接起来一个字不少；从超过全文的地方读说清楚")
    func parts() throws {
        let long = String((0..<ReaderTools.page * 2 + 5).map { Character(String($0 % 10)) })
        var whole = "", from = 0, times = 0
        while times < 5 {
            let part = try ReaderTools.part(of: long, from: from)
            times += 1
            guard let note = part.firstMatch(of: /\n\n（还有 \d+ 个字，from 写 (\d+) 接着读）$/) else {
                whole += part
                break
            }
            whole += part[..<note.range.lowerBound]
            from = try #require(Int(note.1))
        }
        #expect(whole == long && times == 3)
        #expect(throws: Rejection.self) { try ReaderTools.part(of: "短的", from: 9) }
        #expect(try ReaderTools.part(of: "短的", from: 0) == "短的")
    }
}
