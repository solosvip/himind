import CryptoKit
import Foundation
import Testing
@testable import Agent
@testable import Shared

// 知识库第 33 张：树上的说法从「一句只在一处」搬成「说法、放在哪、出处」三张表。搬以前的库、它每一页的样子、从新到旧一回回撤下去是什么样，
// 是拿搬以前的后台（v0.4.882）、编的内容乱改一通录下来的（Samples/knowledge/before-tables-*.json）：搬完要一样。
// 往回撤到「撤回」那一回，以前有一节放不回去；v0.4.922 放得回去了，从那一回往后照新的重录（3 号第 65 回、11 号第 55 回起），前面的没动。
@Suite struct KnowledgeTablesTests {
    /// 库里的一格
    enum Cell: Codable, Equatable {
        case text(String), integer(Int64), null

        init(from decoder: Decoder) throws {
            let box = try decoder.singleValueContainer()
            if box.decodeNil() { self = .null } else if let number = try? box.decode(Int64.self) { self = .integer(number) } else {
                self = .text(try box.decode(String.self))
            }
        }

        func encode(to encoder: Encoder) throws {
            var box = encoder.singleValueContainer()
            switch self {
            case .text(let text): try box.encode(text)
            case .integer(let number): try box.encode(number)
            case .null: try box.encodeNil()
            }
        }

        init(_ value: SQLite.Value) {
            self = value.text.map(Cell.text) ?? value.integer.map(Cell.integer) ?? .null
        }

        var value: SQLite.Value {
            switch self {
            case .text(let text): .text(text)
            case .integer(let number): .integer(number)
            case .null: .null
            }
        }
    }

    struct Kept: Codable {
        struct Table: Codable {
            var name: String
            var columns: [String]
            var rows: [[Cell]]
        }

        /// 一回一回往回撤：撤了哪一回、留着没退的（或者为什么不给撤）、撤完每一页的样子（和上一回一样的不写）
        struct Undone: Codable, Equatable {
            var turn: String
            var said: [String]
            var pages: [String: String]
        }

        /// 录的时候数据库走到第几步
        var step: Int
        var tables: [Table]
        var pages: [String: String]
        var undone: [Undone]
    }

    /// 知识库里看得到的每一页，写成字
    static func pages(_ store: KnowledgeStore) throws -> [String: String] {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .millisecondsSince1970
        func json(_ value: some Encodable) throws -> String { String(decoding: try encoder.encode(value), as: UTF8.self) }
        func ids(_ sql: String) throws -> [String] { try store.database.rows(sql).compactMap { $0[0].text } }
        let zone = try #require(TimeZone(identifier: "Asia/Shanghai"))
        // 录的时候还没有「没上树的一摞」「可能是同一样」：空着才去掉
        func waiting() throws -> String {
            try json(store.waiting(offset: 0, limit: 200)).replacing(",\"stacks\":[]", with: "").replacing(",\"twins\":[]", with: "")
        }
        var pages = ["树": try json(store.tree(zone, now: TestAgent.now)), "待归类": try waiting(),
                     "最近更新": try json(store.recent(offset: 0, limit: 500)), "等着写": try store.unwritten(limit: 200).joined(separator: " ")]
        for id in try ids("SELECT id FROM kb_nodes WHERE kind = 'topic' AND gone_at IS NULL ORDER BY id") {
            pages["主题 " + id] = try json(store.topic(id))
            pages["等着写 " + id] = try store.unwritten(in: id).sorted().joined(separator: " ")
        }
        for id in try ids("SELECT id FROM kb_nodes WHERE kind IN ('trunk', 'branch', 'twig') AND gone_at IS NULL ORDER BY id") {
            pages["分支 " + id] = try json(store.branch(id, rows: 50))
        }
        for id in try ids("SELECT id FROM kb_entries WHERE removed_at IS NULL AND aside_at IS NULL ORDER BY id") {
            pages["条目 " + id] = try json(store.entry(id))
        }
        for row in try store.database.rows("SELECT source, source_id FROM kb_items ORDER BY id") {
            let source = row[0].text ?? "", sourceId = row[1].text ?? "", found = try store.found(source: source, sourceId: sourceId)
            pages["收藏 " + sourceId] = try json(store.grown(source: source, sourceId: sourceId))
            pages["原文 " + sourceId] = try json(store.original(found.item, kept: found.kept, text: nil))
        }
        let gate = try store.readerGate()
        pages["挡着的"] = [gate.items, gate.entries, gate.claims, gate.topics, gate.beside, gate.open, gate.hidden]
            .map { $0.sorted().joined(separator: " ") }.joined(separator: "\n") + "\n" + (try json(gate.under))
        for key in try store.findKeys() {
            guard let doc = try store.findDoc(key) else { continue }
            let words = [doc.topic ?? "", doc.name] + doc.words + doc.pieces.map(\.text) + doc.children.sorted()
            pages["找 \(key.kind) \(key.id)"] = words.joined(separator: "\n")
        }
        pages["归类时看的"] = "\(try store.ground())"
        return pages
    }

    static func digest(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).prefix(6).map { String(format: "%02x", $0) }.joined()
    }

    /// 从新到旧，一回回撤掉（拆解的那几回不撤：窗口里撤不到）
    static func undone(_ store: KnowledgeStore, _ start: [String: String]) throws -> [Kept.Undone] {
        var last = start, done: [Kept.Undone] = []
        let turns = try store.database.rows("""
            SELECT id FROM kb_turns WHERE undone_at IS NULL AND (kind != 'other' OR hand = 'user') ORDER BY seq DESC
            """).compactMap { $0[0].text }
        for turn in turns {
            // 上一回撤的时候连带撤掉了的
            guard try store.database.rows("SELECT undone_at FROM kb_turns WHERE id = ?", [.text(turn)])[0][0] == .null else { continue }
            var said: [String]
            do { said = try store.change(.init(op: .undo, turn: turn), at: TestAgent.now).reply.kept?.sorted() ?? [] } catch let why as Rejection {
                said = ["没撤：" + why.message]
            }
            if said.isEmpty { said = ["撤了"] }
            let now = try pages(store)
            var changed = now.filter { last[$0.key] != $0.value }.mapValues(digest)
            for gone in last.keys where now[gone] == nil { changed[gone] = "没了" }
            done.append(.init(turn: turn, said: said, pages: changed))
            last = now
        }
        return done
    }

    // MARK: - 搬

    private static let samples = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Samples/knowledge")

    static func kept(_ seed: Int) throws -> Kept {
        try JSONDecoder().decode(Kept.self, from: Data(contentsOf: samples.appending(path: "before-tables-\(seed).json")))
    }

    /// 照录下来的摆一个还没搬的资料库。steps：数据库先走到第几步
    static func old(_ kept: Kept, steps: Int? = nil) throws -> URL {
        let root = TestTemp.root.appending(path: "himind-knowledge-tables-\(UUID().uuidString)"), folder = root.appending(path: "数据库")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let database = try SQLite(path: folder.appending(path: CoreDatabase.fileName).path)
        for step in CoreDatabase.migrations.prefix(kept.step) { try database.script(step) }
        try database.transaction {
            for table in kept.tables.reversed() { try database.execute("DELETE FROM \(table.name)") }
            for table in kept.tables {
                let marks = table.columns.map { _ in "?" }.joined(separator: ", ")
                let insert = "INSERT INTO \(table.name) (\(table.columns.joined(separator: ", "))) VALUES (\(marks))"
                for row in table.rows { try database.execute(insert, row.map(\.value)) }
            }
            // 添一条时它照收藏上标的来，这里照录下来的放回去
            for table in kept.tables where table.name == "kb_items" {
                let id = table.columns.firstIndex(of: "id")!, withheld = table.columns.firstIndex(of: "withheld")!
                for row in table.rows { try database.execute("UPDATE kb_items SET withheld = ? WHERE id = ?", [row[withheld].value, row[id].value]) }
            }
            // 拆解方向的文件用录的时候那份；记成自带的都放过了，应用更新换了说明也不动它
            let builtIn = BuiltInDirections.all.map { "\"\($0.id)\":\"\($0.version)\"" } + ["\"\(DirectionFiles.words)\":\"\(BuiltInDirections.wordsVersion)\""]
            try database.execute("UPDATE settings SET value = ? WHERE key = ?", [
                .text("{\"order\":[\"\(BuiltInDirections.points.id)\"],\"installed\":{\(builtIn.joined(separator: ","))}}"), .text(DirectionFiles.setting),
            ])
        }
        let directions = root.appending(path: DirectionFiles.folderName)
        try FileManager.default.createDirectory(at: directions, withIntermediateDirectories: true)
        let files = try JSONDecoder().decode([String: [String]].self, from: Data(contentsOf: samples.appending(path: "before-tables-directions.json")))
        for (name, lines) in files { try lines.joined(separator: "\n").write(to: directions.appending(path: name + ".md"), atomically: true, encoding: .utf8) }
        for step in CoreDatabase.migrations.prefix(steps ?? kept.step).dropFirst(kept.step) { try database.script(step) }
        try database.script("PRAGMA user_version = \(steps ?? kept.step)")
        return root
    }

    /// 有一页不一样就把现在的样子写出来，照着找
    private static func compare(_ now: [String: String], _ was: [String: String]) {
        for page in Set(now.keys).union(was.keys).sorted() where now[page].map(digest) != was[page] {
            Issue.record("搬完不一样了：\(page)\(was[page] == nil ? "（以前没有）" : "")\n\(now[page] ?? "没有了")")
        }
    }

    @Test("以前的知识库搬过来：每一页的字、先后、标记、依据一样；从新到旧一回回撤，留着哪几样、撤完每一页也一样", arguments: [3, 11])
    func moved(seed: Int) async throws {
        let kept = try Self.kept(seed), library = try Library(root: Self.old(kept))
        try await library.withKnowledge { store in
            #expect(try KnowledgeCheck.problems(store.database) == [])
            #expect(try store.database.rows("SELECT 1 FROM settings WHERE key = ?", [.text(KnowledgeStore.tables)]).isEmpty, "搬完了，不再搬第二回")
            #expect(try store.database.rows("SELECT 1 FROM kb_changes WHERE tab = 'kb_supports'").isEmpty)
            let pages = try Self.pages(store)
            Self.compare(pages, kept.pages)
            let undone = try Self.undone(store, pages)
            #expect(undone.count == kept.undone.count)
            for (at, (now, was)) in zip(undone, kept.undone).enumerated() where now != was {
                let differ = Set(now.pages.keys).union(was.pages.keys).filter { now.pages[$0] != was.pages[$0] }.sorted()
                Issue.record("第 \(at) 回撤的 \(was.turn) 不一样：留着 \(now.said)，以前 \(was.said)；页 \(differ)")
                break
            }
        }
    }

    /// 每一笔现在记着什么
    private static func changes(_ database: SQLite) throws -> [[String]] {
        try database.rows("SELECT turn, n, tab, key, before, after FROM kb_changes ORDER BY turn, n").map { $0.map { "\($0)" } }
    }

    @Test("搬到一半断了：表搬好了、以前的更新还没换完的，换了一半的不算，再开资料库从头接着换，不重不漏") func interrupted() async throws {
        let kept = try Self.kept(3), whole = try Library(root: Self.old(kept)), root = try Self.old(kept, steps: 78)
        do {
            let database = try SQLite(path: root.appending(path: "数据库").appending(path: CoreDatabase.fileName).path)
            let before = try Self.changes(database)
            try database.script("""
                CREATE TRIGGER stop BEFORE UPDATE ON kb_changes WHEN (SELECT COUNT(*) FROM kb_changes WHERE tab = 'kb_places') > 5
                BEGIN SELECT RAISE(ABORT, '断了'); END;
                """)
            #expect(throws: SQLite.Failure.self) { try KnowledgeStore.retable(database) }
            #expect(try Self.changes(database) == before, "换了一半的都退了")
            #expect(try !database.rows("SELECT 1 FROM settings WHERE key = ?", [.text(KnowledgeStore.tables)]).isEmpty)
            try database.script("DROP TRIGGER stop")
        }
        let again = try Library(root: root)
        for table in ["kb_changes", "kb_claims", "kb_places", "kb_sources"] {
            let columns = KnowledgeTable(rawValue: table)?.columns.joined(separator: ", ") ?? "turn, n, tab, key, before, after"
            func rows(_ library: Library) async throws -> [String] {
                try await library.withKnowledge { try $0.database.rows("SELECT \(columns) FROM \(table)").map { "\($0)" }.sorted() }
            }
            let (one, two) = (try await rows(whole), try await rows(again))
            #expect(!one.isEmpty && one == two, "\(table) 和一口气搬完的不一样")
        }
    }

    // MARK: - 一条说法放在两页

    private typealias Write = KnowledgeWriteTests

    /// 「主题0」的一句也放到「主题1」的「味道」里
    private static func twoPages() async throws -> (library: Library, claim: String, first: String, second: String, facet: String) {
        let (library, spot) = try await Write.tree()
        let there = try await library.withKnowledge { store in
            let topic = try #require(store.database.rows("SELECT id FROM kb_nodes WHERE name = '主题1'").first?[0].text)
            return (topic, try #require(store.database.rows("SELECT id FROM kb_nodes WHERE parent = ? AND name = '味道'", [.text(topic)]).first?[0].text))
        }
        let entry = try await library.withKnowledge { try $0.database.rows("SELECT id FROM kb_entries ORDER BY rowid").first?[0].text }
        try await Write.settle(library, [.init(op: .place, facet: there.1, claim: spot.sour)], entry: entry)
        return (library, spot.sour, spot.topic, there.0, there.1)
    }

    /// 这一句在这一页上现在的字；不在是 nil
    private static func text(_ library: Library, _ claim: String, on topic: String) async throws -> String? {
        try await library.knowledgeTopic(topic).claims.first { $0.id == claim }?.text
    }

    private static func waits(_ library: Library, _ topic: String) async throws -> Bool {
        try await library.withKnowledge { try !$0.unwritten(in: topic).isEmpty }
    }

    @Test("一条说法放在两页：两页都有，出处也都带着；改一处两页都变、两页都等着重写；从一页删掉，另一页还在；两页都删了才算没了") func shared() async throws {
        let (library, claim, first, second, facet) = try await Self.twoPages()
        let pages = [try await library.knowledgeTopic(first), try await library.knowledgeTopic(second)]
        let found = try pages.map { page in try #require(page.claims.first { $0.id == claim }) }
        #expect(found[0].text == found[1].text && found[0].supports == found[1].supports && !found[0].supports.isEmpty)
        #expect(found[1].facet == facet && found[0].facet != facet)
        #expect(pages[1].history.first?.text.contains("补充「味道」") == true)
        let sources = pages[1].sources.map(\.key)
        #expect(found[1].supports.allSatisfy { sources.contains($0.item) }, "来源名单里也有它")

        for page in [first, second] {
            let now = try await library.knowledgeTopic(page), cites = now.claims.map { "[^\($0.id)]" }.joined()
            try await Write.settle(library, now.facets.map { .init(op: .write, facet: $0.id, text: "写好了\(cites)。") })
            #expect(try await !Self.waits(library, page))
        }
        try await Write.change(library, .init(op: .edit, id: claim, field: "text", text: "磨细半格就够"))
        for page in [first, second] {
            #expect(try await Self.text(library, claim, on: page) == "磨细半格就够")
            #expect(try await Self.waits(library, page), "引着它的正文要重写")
        }

        let before = try await KnowledgeTreeTests.snapshot(library)
        let gone = try await Write.change(library, .init(op: .remove, id: claim, page: second))
        #expect(gone.topics == [second], "另一页没动")
        #expect(try await Self.text(library, claim, on: second) == nil)
        #expect(try await Self.text(library, claim, on: first) == "磨细半格就够")
        #expect(try await KnowledgeTreeTests.broken(library) == [])
        let last = try await Write.change(library, .init(op: .remove, id: claim, page: first))
        #expect(try await Self.text(library, claim, on: first) == nil)
        let left = try await library.withKnowledge { try $0.database.rows("SELECT gone_at IS NULL FROM kb_claims WHERE id = ?", [.text(claim)])[0][0].integer }
        #expect(left == 0)
        for turn in [last.turn, gone.turn] { try await Write.change(library, .init(op: .undo, turn: turn)) }
        #expect(try await KnowledgeTreeTests.snapshot(library) == before, "一回回撤，两页都原样回来")
    }

    @Test("放在两页的一句：没说哪一页的动头一处；从一页挪到第三页，另一页不动；两页并成一页只留一处，撤了又是两处；用户删过的那一页，AI 不再放") func movesOne() async throws {
        let (library, claim, first, second, facet) = try await Self.twoPages()
        let third = try await library.withKnowledge { try #require($0.database.rows("SELECT id FROM kb_nodes WHERE name = '主题2'").first?[0].text) }
        let start = try await KnowledgeTreeTests.snapshot(library)
        let moved = try await Write.change(library, .init(op: .move, ids: [claim], to: third, page: second))
        #expect(try await Self.text(library, claim, on: third) != nil)
        #expect(try await Self.text(library, claim, on: second) == nil)
        #expect(try await Self.text(library, claim, on: first) != nil, "头一页上的没动")
        try await Write.change(library, .init(op: .undo, turn: moved.turn))
        #expect(try await KnowledgeTreeTests.snapshot(library) == start)

        let merged = try await Write.change(library, .init(op: .merge, ids: [second], into: first))
        #expect(try await library.knowledgeTopic(first).claims.count { $0.id == claim } == 1)
        #expect(try await KnowledgeTreeTests.broken(library) == [])
        try await Write.change(library, .init(op: .undo, turn: merged.turn))
        #expect(try await KnowledgeTreeTests.snapshot(library) == start)

        try await Write.change(library, .init(op: .remove, id: claim, page: second))
        let entry = try await Write.another(library).entry
        let refused = try await Write.settle(library, [.init(op: .place, facet: facet, claim: claim)], entry: entry).refused
        #expect(refused.map(\.why) == ["这一句用户已经从这一页删除"])
        try await Write.change(library, .init(op: .remove, id: claim))
        #expect(try await Self.text(library, claim, on: first) == nil, "没说哪一页的，是头一处")
    }

    @Test("用户和 AI 轮着乱改、一句说法到处放：树一下没断过；一步步全退回去，和改之前一模一样", arguments: [UInt64(5), 23])
    func scattered(seed: UInt64) async throws {
        let library = try await KnowledgeTreeTests.tree(), before = try await KnowledgeTreeTests.snapshot(library)
        let entry = try await library.withKnowledge { try $0.database.rows("SELECT id FROM kb_entries ORDER BY rowid").first?[0].text }
        var luck = KnowledgeTreeTests.Seeded(state: seed), turns: [String] = [], most = 0
        for step in 0..<300 {
            let ids = try await KnowledgeTreeTests.ids(library)
            do {
                if step % 2 == 0 {
                    let facet = ids["facet"]?.randomElement(using: &luck), claim = ids["claim"]?.randomElement(using: &luck)
                    let place = Knowledge.Settle.Step(op: .place, facet: facet, claim: claim)
                    let reply = try await Write.settle(library, [place], entry: entry)
                    if reply.refused.isEmpty { turns.append(reply.turn) }
                } else {
                    var change = KnowledgeTreeTests.random(ids, step, &luck)
                    // 从随便哪一页挪、删：一半说得对，一半说错了页
                    if step % 4 == 1 { change.page = ids["topic"]?.randomElement(using: &luck) }
                    turns.append(try await KnowledgeTreeTests.change(library, change).turn)
                }
            } catch is Rejection { continue }
            let broken = try await KnowledgeTreeTests.broken(library)
            try #require(broken == [], "第 \(step) 下把树弄断了 \(broken)")
            most = max(most, try await library.withKnowledge { store in
                Int(try store.database.rows("""
                    SELECT COUNT(*) FROM (SELECT claim FROM kb_places WHERE gone_at IS NULL GROUP BY claim HAVING COUNT(*) > 1)
                    """)[0][0].integer ?? 0)
            })
        }
        #expect(turns.count > 120 && most > 3, "放在几页上的太少，试不出什么：\(turns.count) 回、最多 \(most) 句")
        for turn in turns.reversed() {
            try await KnowledgeTreeTests.change(library, .init(op: .undo, turn: turn))
            let broken = try await KnowledgeTreeTests.broken(library)
            try #require(broken == [], "退回时把树弄断了 \(broken)：\(turn)")
        }
        let after = try await KnowledgeTreeTests.snapshot(library)
        #expect(after.subtracting(before).sorted() == [] && before.subtracting(after).sorted() == [])
    }
}
