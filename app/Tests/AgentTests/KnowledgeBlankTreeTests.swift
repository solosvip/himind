import Foundation
import Shared
import Testing
@testable import Agent

// 知识树还一个主题都没有时（知识库第 08 张）：土里排的是整个收藏，头一次打开那一页照它画出用户自己的收藏；长出头一个主题以后只排拆过的。内容全是编的。
@Suite struct KnowledgeBlankTreeTests {
    typealias Heap = Knowledge.River.Heap
    static let words = "十五克豆子配二百五十克水，滴快了就磨细一点。"

    private let clock = TestClock()
    private let zone = TimeZone(identifier: "Asia/Shanghai") ?? .gmt

    private func library() throws -> Library {
        let root = TestTemp.root.appending(path: "himind-kb-blank-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return try Library(root: root, now: { clock.date }, timeZone: zone)
    }

    private func river(_ library: Library) async throws -> Knowledge.River {
        let (zone, now) = (zone, clock.date)
        return try await library.withKnowledge { try $0.tree(zone, now: now).river }
    }

    /// 存一条编的、照头一个「沉淀到知识树」的方向拆成一份
    private func split(_ library: Library, _ id: String) async throws {
        let direction = try #require(try await library.knowledgeDirections().directions.first(where: \.settles))
        let version = try await library.knowledgeText(of: "x/\(id)").version
        let claim = Knowledge.Split.Claim(text: "滴快了磨细", kind: .method, from: .author, who: nil, quotes: ["滴快了就磨细一点"])
        let entry = Knowledge.Split.Entry(title: "手冲的比例", summary: "比例和磨的粗细", stake: nil, fields: [], body: "", media: nil, quotes: [], claims: [claim])
        _ = try await library.storeSplit(.init(item: "x/\(id)", textVersion: version, direction: direction.id, directionVersion: direction.version,
                                               model: "编的模型", entries: [entry], none: nil))
    }

    @Test("一条都没收时土里是空的；收了没拆的一周一组全空着，废纸篓里的不算；拆过一条就少空一条") func wholeLibrary() async throws {
        let library = try library()
        #expect(try await river(library) == .init(grain: .week, heaps: [], flows: []))

        // 2026-11-10 是星期二：那一周从 11-09 起。中间空一周，照样占一组
        for id in ["101", "102", "103"] { try await KnowledgeLibraryTests.keep(library, id, Self.words) }
        clock.advance(days: 14)
        try await KnowledgeLibraryTests.keep(library, "104", Self.words)
        let kept = [Heap(start: "2026-11-09", items: 3, loose: 3), Heap(start: "2026-11-16", items: 0, loose: 0), Heap(start: "2026-11-23", items: 1, loose: 1)]
        #expect(try await river(library) == .init(grain: .week, heaps: kept, flows: []))

        let gone = try #require(try await library.withKnowledge { try $0.database.rows("SELECT id FROM items WHERE source_id = '103'").first?[0].integer })
        _ = try await library.trash(.init(ids: [gone], trashed: true))
        try await split(library, "101")
        #expect(try await river(library).heaps.first == Heap(start: "2026-11-09", items: 2, loose: 1))
    }

    @Test("收了好几年的照样最多八组，一条不少；长出头一个主题以后只排拆过的") func manyYearsThenGrown() async throws {
        let library = try library()
        for year in 0..<10 {
            try await KnowledgeLibraryTests.keep(library, "20\(year)", Self.words)
            clock.advance(days: 365.25)
        }
        let blank = try await river(library)
        #expect(blank.grain == .year && blank.heaps.count == KnowledgeRiver.most)
        #expect(blank.heaps.map(\.items).reduce(0, +) == 10 && blank.heaps.first?.items == 3, "放不下的几年并进头一组")

        try await split(library, "209")
        let trunk = try #require(try await KnowledgeTreeTests.change(library, .init(op: .create, kind: .trunk, name: "冲煮")).id)
        #expect(try await river(library).heaps.map(\.items).reduce(0, +) == 10, "只有主干、还没有主题：照旧是整个收藏")
        let pending = try #require(try await library.knowledgePending(limit: 1).first)
        let settle = Knowledge.Settle(entry: pending.entry, model: "编的模型", ops: [
            .init(op: .topic, to: trunk, name: "手冲的比例", ref: "$t"),
            .init(op: .facet, topic: "$t", name: "手法", ref: "$f"),
            .init(op: .claim, facet: "$f", said: pending.claims[0].id, text: "滴快了磨细", kind: .method),
        ])
        let now = clock.date
        _ = try await library.withKnowledge { try $0.settle(settle, at: now) }
        let grown = try await river(library)
        #expect(grown.grain == .week && grown.heaps.map(\.items) == [1] && grown.heaps.map(\.loose) == [0])
    }
}
