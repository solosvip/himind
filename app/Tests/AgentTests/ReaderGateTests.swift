import Foundation
import Shared
import Testing
@testable import Agent

// 用户标了「不给其他 AI 看」的收藏（知识库第 07 张）：经 /mcp 的三个工具一处都漏不出来，窗口里照旧全有。内容全是编的。
@Suite struct ReaderGateTests {
    typealias F = KnowledgeFindFixtures
    typealias Open = MCPReaderTests.Open

    /// 一条收藏、长出来的主题里，除了主题名字以外的每一句
    private static func words(_ subject: F.Subject) -> [String] { subject.claims + [subject.line, subject.body] }

    private static func withhold(_ library: Library, _ key: String, _ on: Bool = true) async throws {
        let id = try #require(try await library.extractItem(key))
        let marked = try await library.mark(.init(ids: [id], withheld: on))
        #expect(marked.value.changed == [id])
    }

    /// 三个工具都用一遍，回它们给的全部字
    private static func everything(_ open: Open, topics: [String], item: String, asks: [String]) async throws -> String {
        var all: [String] = [try await open.use("tree").text, try await open.use("read", ["id": .string(item)]).text]
        for topic in topics { all.append(try await open.use("read", ["id": .string(topic)]).text) }
        for ask in asks { all.append(try await open.use("search", ["query": .string(ask)]).text) }
        return all.joined(separator: "\n")
    }

    @Test("只靠它撑着的主题整个当没有：搜不到、读不到、树上不列；彻底删了、再收进来照样挡；点了给看就都回来；别的主题不动")
    func wholeTopic() async throws {
        let open = try await Open.start()
        defer { open.agent.stop() }
        let library = open.agent.agent.library, subject = F.subjects[0]
        let ids = try await F.build(library, Array(F.subjects.prefix(2)))
        let entry = try #require(try await library.knowledgeTopic(ids[0]).claims.first?.supports.first?.entry)
        let asks = subject.asks + subject.claims
        func seen() async throws -> String { try await Self.everything(open, topics: [ids[0], entry], item: "x/9100", asks: asks) }
        let before = try await seen()
        #expect(Self.words(subject).allSatisfy(before.contains), "没挡以前都看得到（检查自己的准备）")

        func closed(_ when: Comment) async throws {
            let now = try await seen()
            for word in Self.words(subject) + [subject.name, ids[0], entry] { #expect(!now.contains(word), "\(when)：漏了「\(word)」") }
            let tree = try await open.use("tree").text
            #expect(tree.contains("1 个主题") && tree.contains(F.subjects[1].name), "\(when)：\(tree)")
            #expect(try await open.use("read", ["id": .string(ids[1])]).text.contains(F.subjects[1].claims[0]), "\(when)：别的主题照旧")
        }
        try await Self.withhold(library, "x/9100")
        try await closed("挡住")
        #expect(try await library.knowledgeTopic(ids[0]).claims.count == 3, "窗口里照旧全有")

        let id = try #require(try await library.extractItem("x/9100"))
        _ = try await library.trash(.init(ids: [id], trashed: true))
        _ = try await library.purge(.init(ids: [id]))
        try await closed("彻底删了")
        _ = try await KnowledgeLibraryTests.keep(library, "9100", subject.claims.joined(separator: "。"))
        try await closed("再收进来")

        try await Self.withhold(library, "x/9100", false)
        let after = try await seen()
        #expect(Self.words(subject).allSatisfy(after.contains), "给看了就都回来")
    }

    @Test("别人也说了的那句：换成别人的原话，被挡的那条说的别的话、总结、正文都不给；反过来挡后一条，前一条的话照旧")
    func sharedClaim() async throws {
        let open = try await Open.start()
        defer { open.agent.stop() }
        let library = open.agent.agent.library, subject = F.subjects[0], other = "豆子磨得细些酸味就下去了"
        let topic = try await F.build(library, [subject])[0]
        let claim = try #require(try await library.knowledgeTopic(topic).claims.first { $0.text == subject.claims[0] })
        let key = try await KnowledgeLibraryTests.keep(library, "9600", other + "。")
        let version = try await library.knowledgeText(of: key).version
        let direction = try #require(try await library.knowledgeDirections().directions.first(where: \.settles))
        _ = try await library.storeSplit(.init(
            item: key, textVersion: version, direction: direction.id, directionVersion: direction.version, model: "编的模型",
            entries: [.init(title: "另一篇笔记", summary: "说的是同一件事", stake: nil, fields: [], body: "", media: nil, quotes: [],
                            claims: [.init(text: other, kind: .method, from: .author, who: nil, quotes: [other])])], none: nil))
        let pending = try #require(try await library.knowledgePending(limit: 5).first)
        let step = Knowledge.Settle.Step(op: .support, claim: claim.id, said: pending.claims[0].id, relation: .same)
        let reply = try await library.withKnowledge { try $0.settle(.init(entry: pending.entry, model: "编的模型", ops: [step]), at: TestAgent.now) }
        #expect(reply.refused.isEmpty)

        try await Self.withhold(library, "x/9100")
        let seen = try await Self.everything(open, topics: [topic], item: "x/9100", asks: subject.asks + subject.claims)
        for word in Self.words(subject) + ["x/9100"] { #expect(!seen.contains(word), "漏了「\(word)」") }
        let page = try await open.use("read", ["id": .string(topic)]).text
        #expect(page.contains(other) && page.contains("编号 x/9600"), "别人的那句还在：\(page)")

        try await Self.withhold(library, "x/9100", false)
        try await Self.withhold(library, "x/9600")
        let back = try await Self.everything(open, topics: [topic], item: "x/9600", asks: [other])
        #expect(!back.contains(other) && !back.contains("x/9600"), "\(back)")
        #expect(subject.claims.allSatisfy(back.contains), "前一条的话照旧：\(back)")
    }

    @Test("没经过条目、直接从收藏读出来写进树的几句：别的 AI 照样搜得到、读得到；收藏后来标了，连那一页带那几句一处都漏不出来")
    func straightFromItem() async throws {
        let open = try await Open.start()
        defer { open.agent.stop() }
        let library = open.agent.agent.library
        let mine = try await StudyTests.write(library, "9700", [StudyTests.warm, StudyTests.finer]), other = StudyTests.paper
        _ = try await StudyTests.write(library, "9701", [other])
        let asks = [StudyTests.warm.says, StudyTests.finer.says, "手冲"]
        let before = try await Self.everything(open, topics: [mine], item: "x/9700", asks: asks)
        #expect([StudyTests.warm.says, StudyTests.finer.says, other.says].allSatisfy(before.contains), "\(before)")

        try await Self.withhold(library, "x/9700")
        let after = try await Self.everything(open, topics: [mine], item: "x/9700", asks: asks)
        #expect(!after.contains("92 度") && !after.contains("磨细一格") && !after.contains("x/9700"), "\(after)")
        #expect(after.contains(other.says), "别的收藏写进同一页的那句还在")
        try await Self.withhold(library, "x/9701")
        let none = try await Self.everything(open, topics: [mine], item: "x/9701", asks: asks + [other.says])
        #expect(!none.contains(other.says) && !none.contains("慢慢冲的一种咖啡"), "\(none)")
    }

    @Test("标了能撤销；读不读得到马上跟着变；这条标记随列表给窗口，没标的不写")
    func undo() async throws {
        let open = try await Open.start()
        defer { open.agent.stop() }
        let library = open.agent.agent.library
        let key = try await KnowledgeLibraryTests.keep(library, "9500", "编的一条：雨伞晾干再收。")
        let id = try #require(try await library.extractItem(key))
        func readable() async throws -> Bool { try await !open.use("read", ["id": .string(key)]).failed }
        #expect(try await readable())
        let body = JSONValue.object(["ids": .array([.int(id)]), "withheld": .bool(true)])
        let reply = try await open.agent.send("POST", MarkAPI.mark, body: try body.encoded(), origin: nil)
        let step = try #require(reply.body["undo"].int)
        #expect(try await !readable())
        #expect(try await library.lookup([id]).first?.withheld == true)
        _ = try await library.undo(.init(undo: step))
        #expect(try await readable())
        #expect(try await library.lookup([id]).first?.withheld == false)
        let path = try await open.use("read", ["id": .string(key)]).text
        #expect(!path.contains(open.agent.library.path), "防：把资料库在哪告诉了对方，挡住的几条自己翻得到")
    }

    @Test("设置那一块：默认不允许；允许了才给接入说明，里面的地址和密钥真连得上，再要一回还是同一把；关了马上连不上；插件、网页要不到")
    func settings() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let fresh: ReadingAPI.State = try TestAgent.decoded(try await agent.get(ReadingAPI.state))
        #expect(fresh == .init(on: false))
        func turn(_ on: Bool) async throws -> ReadingAPI.State {
            try TestAgent.decoded(try await agent.send("POST", ReadingAPI.change, body: try JSONEncoder().encode(ReadingAPI.Change(on: on)), origin: nil))
        }
        #expect(try await agent.send("POST", ReadingAPI.guide, body: Data(), origin: nil).status == 409, "没允许时不给密钥")
        #expect(try await turn(true).on)
        func guide() async throws -> String {
            let guide: ReadingAPI.Guide = try TestAgent.decoded(try await agent.send("POST", ReadingAPI.guide, body: Data(), origin: nil))
            return guide.text
        }
        let text = try await guide()
        #expect(text.contains("http://127.0.0.1:\(try agent.sharingPort)/mcp"), "\(text)")
        let key = String(try #require(text.firstMatch(of: /hm-[A-Za-z0-9_-]+/)?.0))
        #expect(try await guide() == text, "再要一回是同一把（防：装好的那个 AI 忽然连不上）")
        let ping = JSONValue.object(["jsonrpc": .string("2.0"), "id": .int(1), "method": .string("ping")])
        #expect(try await agent.outside("POST", MCPDoor.path, json: ping, key: key).status == 200)
        for path in ReadingAPI.paths {
            #expect(try await agent.send(path == ReadingAPI.state ? "GET" : "POST", path, body: Data("{\"on\":true}".utf8)).status == 403, "\(path)")
        }
        #expect(try await turn(false).on == false)
        #expect(try await agent.outside("POST", MCPDoor.path, json: ping, key: key).status == 403)
    }
}
