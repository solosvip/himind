import Foundation
import Testing
@testable import Agent

// 开场名单（知识库第 36 张）：其他 AI 一接上，说明后面带着库里有什么。内容全是编的。
@Suite struct ReaderRosterTests {
    typealias Page = ReaderRoster.Page

    /// 名单里列着的几个主题
    private static func names(_ text: String) -> [String] {
        (text.components(separatedBy: ReaderRoster.head + "\n").last ?? "").components(separatedBy: "\n").filter { $0.hasPrefix("- ") }
            .flatMap { $0.components(separatedBy: "：").dropFirst().joined(separator: "：").components(separatedBy: "、") }
    }

    @Test("一行一大块，说法多的在前；一句都没有的不列；全列得下就不写还有几个") func lines() {
        let pages = [Page(name: "浇水", block: "n1", blockName: "养花", count: 2), .init(name: "手冲", block: "n2", blockName: "咖啡", count: 5),
                     .init(name: "换盆", block: "n1", blockName: "养花", count: 4), .init(name: "空的", block: "n3", blockName: "没人", count: 0)]
        #expect(ReaderRoster.text(pages, room: 4000) == ReaderRoster.head + "\n- 养花：换盆、浇水\n- 咖啡：手冲")
        #expect(ReaderRoster.text([pages[3]], room: 4000) == nil && ReaderRoster.text(pages, room: 60) == nil, "一个都没有、一个都装不下，就不带名单")
    }

    @Test("主题多到装不下：不超上限，留下的是说法多的，最后写着还有几个没列", arguments: [300, 900, 3000]) func fits(room: Int) throws {
        let pages = (0..<900).map { Page(name: "第 \($0) 号主题👩‍🌾", block: "n\($0 % 40)", blockName: "第 \($0 % 40) 块", count: 900 - $0) }.shuffled()
        let text = try #require(ReaderRoster.text(pages, room: room)), lines = text.components(separatedBy: "\n")
        #expect(text.utf16.count <= room, "\(text.utf16.count)")
        #expect(text.utf16.count > room - 60, "没装满：\(text.utf16.count)")
        let names = Self.names(text)
        #expect(Set(names) == Set((0..<names.count).map { "第 \($0) 号主题👩‍🌾" }), "列的该是说法最多的那几个")
        #expect(lines.last == "（还有 \(900 - names.count) 个没列，用 search 找）")
    }

    @Test("接上就拿得到：说明后面跟着名单；归在别的主题下面的、还没上树的都在；不给其他 AI 看的，名字也不出现；库是空的只有说明")
    func opening() async throws {
        let open = try await MCPReaderTests.Open.start()
        defer { open.agent.stop() }
        func said() async throws -> String { try await open.ask("initialize").body["result"]["instructions"].string ?? "" }
        #expect(try await said() == ReaderTools.guide)

        let library = open.agent.agent.library
        _ = try await StudyTests.write(library, "9700", [StudyTests.warm, StudyTests.finer, StudyTests.paper])
        _ = try await KnowledgeFindFixtures.build(library, Array(KnowledgeFindFixtures.subjects.prefix(3)))
        let whole = try await said()
        #expect(whole.hasPrefix(ReaderTools.guide + "\n\n" + ReaderRoster.head + "\n- ") && whole.utf16.count <= 4096, "\(whole.suffix(300))")
        #expect(Self.names(whole).contains("手冲咖啡") && whole.contains("手冲咖啡发酸"), "\(whole.suffix(300))")
        #expect(!whole.contains(StudyTests.warm.says), "只有名字，没有内容")

        let item = try #require(try await library.extractItem("x/9700"))
        _ = try await library.mark(.init(ids: [item], withheld: true))
        let after = try await said()
        #expect(!Self.names(after).contains("手冲咖啡") && after.contains("手冲咖啡发酸"), "\(after.suffix(300))")
    }

    @Test("还没上树的一页：照 AI 说的大类；和树上哪根枝同名就并进那一行；归在另一页下面的跟着那一页") func untreed() async throws {
        let library = try await KnowledgeTreeTests.tree()
        try await library.withKnowledge { store in
            let trunk = try #require(try store.shape.trunks().first)
            let loose = [("naaaaaaaaaa", "甲页", trunk.name), ("nbbbbbbbbbb", "乙页", "没有的大类"), ("ncccccccccc", "丙页", "nbbbbbbbbbb"), ("ndddddddddd", "丁页", "")]
            for (id, name, wants) in loose {
                try store.database.execute("""
                    INSERT INTO kb_nodes (id, kind, position, name, wants, created_at, updated_at)
                    VALUES (?, 'topic', 1, ?, NULLIF(?, ''), '2026-11-10', '2026-11-10')
                    """, [.text(id), .text(name), .text(wants)])
            }
            let pages = Dictionary(try store.roster().map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
            #expect(pages["甲页"]?.block == trunk.id && pages["乙页"]?.blockName == "没有的大类" && pages["丙页"]?.block == "没有的大类" && pages["丁页"]?.blockName == "还没归类")
        }
    }
}
