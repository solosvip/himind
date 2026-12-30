import Foundation
import Testing
@testable import Agent

// 给其他 AI 的也带上能不能信（知识库第 16 张）：收藏、主题、条目、搜到的几条都写着；用户挡住的那条，它的话不从别处的总评和理由里漏出来。内容全是编的。
@Suite struct ReaderProofTests {
    typealias F = KnowledgeFindFixtures
    typealias Open = MCPReaderTests.Open
    typealias Write = KnowledgeWriteTests

    private static func read(_ open: Open, _ id: String) async throws -> String { try await open.use("read", ["id": .string(id)]).text }

    /// 一个主题，三句都出自 x/9100；头一句 x/401 也说了
    private static func shared(_ library: Library) async throws -> (topic: String, claim: Knowledge.Claim, first: String, second: Knowledge.Pending) {
        let topic = try await F.build(library, [F.subjects[0]])[0], second = try await Write.another(library)
        let claim = try #require(try await library.knowledgeTopic(topic).claims.first { $0.text == F.subjects[0].claims[0] })
        try await Write.settle(library, [.init(op: .support, claim: claim.id, said: second.claims[0].id, relation: .same)], entry: second.entry)
        return (topic, claim, try #require(claim.supports.first?.entry), second)
    }

    @Test("查证过的收藏，原文前面先写总评、有问题的几句、别的各几句、写进了哪个主题；搜到的、条目、主题里也写着；差在哪、翻过的几处是哪种都写明")
    func told() async throws {
        let open = try await Open.start()
        defer { open.agent.stop() }
        let library = open.agent.agent.library, (topic, claim, entry, _) = try await Self.shared(library)
        let before = try await Self.read(open, "x/9100")
        #expect(before.hasPrefix("## 这条收藏能信多少\n\n还没有总评，只有写进知识库的几句。\n\n写进知识库的几句：单一来源 3 句\n\n写进了主题：「手冲咖啡发酸」编号 \(topic)"), "\(before)")
        #expect(before.contains("\n\n## 原文\n\n") && before.contains("闷蒸三十秒让二氧化碳排出来"), "\(before)")
        #expect(try await open.use("search", ["query": .string("咖啡豆磨细")]).text.contains("能信多少") == false, "没查证过的不写")

        let checked = [Knowledge.Check(url: "https://example.org/manual", says: "手册写磨细一格", on: "2026-11-10", role: .origin, name: "冲煮手册"),
                       .init(url: "https://example.net/cups", says: "试了十杯都这样", on: "2026-11-10", role: .third, name: "试味小组"),
                       .init(url: "https://example.net/old", says: "以前查的", on: "2026-11-01")]
        let said = try #require(claim.supports.first?.claim)
        let reply = try await Write.settle(library, [.init(op: .check, claim: claim.id, mark: .confirmed, why: "手册和试味的都这么说", checked: checked),
                                                     .init(op: .remark, said: said, fault: .missing, why: "没说只对浅烘管用"),
                                                     .init(op: .review, text: "大体可信", why: "磨细那句少写了一个条件")], entry: entry)
        #expect(reply.refused.isEmpty, "\(reply.refused)")

        let item = try await Self.read(open, "x/9100"), verdict = "大体可信。磨细那句少写了一个条件"
        #expect(item.hasPrefix("## 这条收藏能信多少\n\n\(verdict)\n\n有问题的几句：\n- 〔有遗漏〕「发酸先把咖啡豆磨细一点」：没说只对浅烘管用　在主题「手冲咖啡发酸」，编号 \(topic)"), "\(item)")
        #expect(item.contains("别的几句：单一来源 2 句"), "\(item)")
        for text in [try await Self.read(open, entry), try await open.use("search", ["query": .string("咖啡豆磨细")]).text] {
            #expect(text.contains("能信多少：\(verdict)"), "\(text)")
        }
        let page = try await Self.read(open, topic)
        for line in ["## 这几条收藏能信多少\n\n- ", "编号 x/9100：\(verdict)", "- 〔已证实，说法 1〕发酸先把咖啡豆磨细一点", "，有遗漏：没说只对浅烘管用　",
                     "查证 · 原始出处「冲煮手册」（2026-11-10）：手册写磨细一格　https://example.org/manual", "查证 · 第三方「试味小组」（2026-11-10）", "查证（2026-11-01）：以前查的"] {
            #expect(page.contains(line), "少了「\(line)」：\(page)")
        }
    }

    @Test("挡住的那条和另一条说了同一句：另一条的总评还在，理由、那句为什么、差在哪、查过的几处都不给，它们是照着两条一起写的；点了给看就都回来")
    func withheld() async throws {
        let open = try await Open.start()
        defer { open.agent.stop() }
        let library = open.agent.agent.library, (topic, claim, entry, second) = try await Self.shared(library)
        let secrets = ["那篇还说要磨到八百目", "比那篇少写了浅烘", "照那篇的说法查的", "手册里提到八百目"]
        let checked = [Knowledge.Check(url: "https://example.org/manual", says: secrets[3], on: "2026-11-10")]
        try await Write.settle(library, [.init(op: .check, claim: claim.id, mark: .confirmed, why: secrets[2], checked: checked),
                                         .init(op: .remark, said: second.claims[0].id, fault: .missing, why: secrets[1]),
                                         .init(op: .review, text: "大体可信", why: secrets[0])], entry: second.entry)
        try await Write.settle(library, [.init(op: .review, text: "别照做", why: "这一篇全是错的")], entry: entry)
        func seen() async throws -> String {
            var all = [try await open.use("search", ["query": .string("磨细一点酸味")]).text]
            for id in ["x/401", second.entry, topic] { all.append(try await Self.read(open, id)) }
            return all.joined(separator: "\n")
        }
        func mark(_ on: Bool) async throws {
            let id = try #require(try await library.extractItem("x/9100"))
            _ = try await library.mark(.init(ids: [id], withheld: on))
        }
        let before = try await seen(), own = ["别照做", "这一篇全是错的"]
        #expect((secrets + own).allSatisfy(before.contains), "没挡以前都看得到（检查自己的准备）：\(before)")

        try await mark(true)
        let after = try await seen()
        for word in secrets + own + ["x/9100"] { #expect(!after.contains(word), "漏了「\(word)」：\(after)") }
        #expect(after.components(separatedBy: "大体可信").count == 5, "总评那半句，四处都还在：\(after)")
        #expect(after.contains("〔有遗漏〕"), "站不站得住照写：\(after)")
        #expect(try await library.knowledgeOriginal(source: "x", sourceId: "401").notes.contains { $0.why == secrets[1] }, "窗口里照旧全有")

        try await mark(false)
        let back = try await seen()
        #expect((secrets + own).allSatisfy(back.contains))
    }

    @Test("照编号读一份知识点：拆出的每一句都在，写着在哪个主题；没长到树上的也写明")
    func sayings() async throws {
        let open = try await Open.start()
        defer { open.agent.stop() }
        let library = open.agent.agent.library, (topic, _, _, second) = try await Self.shared(library), said = second.claims
        try await Write.settle(library, [.init(op: .skip, claims: [said[1].id], why: "谁都知道")], entry: second.entry)
        let page = try await Self.read(open, second.entry)
        #expect(page.contains("""
            ## 拆出的说法

            - \(said[0].text)　在主题「手冲咖啡发酸」，编号 \(topic)
            - \(said[1].text)　没有归入知识树
            - \(said[2].text)　还没有归入知识树
            """), "\(page)")
    }

    @Test("查证一句时，不拿挡住的收藏当参考：它的话会写进别句的理由里")
    func elsewhere() async throws {
        let library = try KnowledgeLibraryTests.library()
        var found: [SemanticSearch.Near] = []
        for id in ["701", "702"] {
            let key = try await KnowledgeLibraryTests.keep(library, id, "编的一条 \(id)：滤纸先冲一遍。")
            found.append(.init(item: try #require(try await library.extractItem(key)), text: "滤纸先冲一遍"))
        }
        _ = try await library.mark(.init(ids: [found[0].item], withheld: true))
        let asked = VerifyQuestion.Claim(key: .fresh(0), text: "滤纸要先冲", kind: .method)
        #expect(try await library.elsewhere(found, besides: asked).map(\.item) == ["x/702"])
    }
}
