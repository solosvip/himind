import Foundation
import Testing
@testable import Agent

// 知识树的几条铁规矩，拿随手乱改来试：树不许断；一步步全退回去和改之前一模一样；用户定过的 AI 一处不动；一回里错一步整回不算。内容全是编的。
@Suite struct KnowledgeTreeTests {
    /// 同一个种子出同一串数：查出问题能原样再来一遍
    struct Seeded: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var mixed = state
            mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
            mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
            return mixed ^ (mixed >> 31)
        }
    }

    static let lines = ["磨细一点酸味就少了", "水温提两三度味道更厚", "闷蒸三十秒气才排得出来", "滤纸先用热水冲一遍", "豆子烘得浅就偏酸"]

    /// 三条收藏、各拆两份、都长到树上的一棵小树
    static func tree() async throws -> Library {
        let library = try KnowledgeLibraryTests.library()
        let direction = try #require(try await library.knowledgeDirections().directions.first(where: \.settles))
        for item in 1...3 {
            let text = lines.map { "第\(item)篇：\($0)。" }.joined()
            let key = try await KnowledgeLibraryTests.keep(library, "20\(item)", text)
            let version = try await library.knowledgeText(of: key).version
            let entries = (1...2).map { number in
                Knowledge.Split.Entry(title: "第\(item)篇的第\(number)份", summary: "手冲的几个做法", stake: nil, fields: [], body: "", media: nil, quotes: [],
                                      claims: lines.prefix(3).map { .init(text: $0, kind: .method, from: .author, who: nil, quotes: ["第\(item)篇：\($0)"]) })
            }
            _ = try await library.storeSplit(.init(item: key, textVersion: version, direction: direction.id, directionVersion: direction.version,
                                                   model: "编的模型", entries: entries, none: nil))
        }
        var trunks: [String] = []
        for name in ["冲煮", "器具"] {
            trunks.append(try await change(library, .init(op: .create, kind: .trunk, name: name)).id ?? "")
        }
        for (number, pending) in try await library.knowledgePending(limit: 20).enumerated() {
            let settle = Knowledge.Settle(entry: pending.entry, model: "编的模型", ops: grown(pending, number, trunks[number % 2]))
            _ = try await library.withKnowledge { try $0.settle(settle, at: TestAgent.now) }
        }
        return library
    }

    static func grown(_ pending: Knowledge.Pending, _ number: Int, _ trunk: String) -> [Knowledge.Settle.Step] {
        let said = pending.claims.map(\.id)
        return [
            .init(op: .branch, to: trunk, name: "分支\(number % 3)", ref: "$b"),
            .init(op: .topic, to: "$b", name: "主题\(number)", ref: "$t"),
            .init(op: .facet, topic: "$t", name: "味道", ref: "$f"),
            .init(op: .facet, topic: "$t", name: "手法", ref: "$g"),
            .init(op: .claim, facet: "$f", said: said[0], text: lines[0], kind: .method),
            .init(op: .claim, facet: "$g", said: said[1], text: lines[1], kind: .data, ref: "$d"),
            .init(op: .write, facet: "$f", text: "先磨细。"),
            .init(op: .write, facet: "$g", text: "水温提两三度[^$d]。"),
            .init(op: .line, topic: "$t", text: "酸了先磨细"),
            .init(op: .gap, topic: "$t", text: "还缺水温", why: "没人细说"),
            .init(op: .wait, claims: [said[2]], name: "闷蒸多久", why: "放不准"),
        ]
    }

    @discardableResult
    static func change(_ library: Library, _ change: Knowledge.Change) async throws -> Knowledge.Changed {
        try await library.withKnowledge { try $0.change(change, at: TestAgent.now).reply }
    }

    /// 几张表现在的每一行
    static func snapshot(_ library: Library) async throws -> Set<String> {
        try await library.withKnowledge { store in
            var rows: Set<String> = []
            for table in KnowledgeTable.allCases where table != .directions {
                let columns = table.columns
                for row in try store.database.rows("SELECT \(columns.joined(separator: ", ")) FROM \(table.rawValue)") {
                    rows.insert(table.rawValue + " " + zip(columns, row).map { "\($0)=\($1)" }.joined(separator: " "))
                }
            }
            return rows
        }
    }

    /// 现在树上、库里有哪些号
    static func ids(_ library: Library) async throws -> [String: [String]] {
        let asked = [
            "trunk": "SELECT id FROM kb_nodes WHERE gone_at IS NULL AND kind = 'trunk'",
            "branch": "SELECT id FROM kb_nodes WHERE gone_at IS NULL AND kind IN ('branch', 'twig')",
            "topic": "SELECT id FROM kb_nodes WHERE gone_at IS NULL AND kind = 'topic'",
            "facet": "SELECT id FROM kb_nodes WHERE gone_at IS NULL AND kind = 'facet'",
            "claim": "SELECT id FROM kb_claims WHERE gone_at IS NULL",
            "paragraph": "SELECT id FROM kb_paragraphs WHERE gone_at IS NULL",
            "entry": "SELECT id FROM kb_entries WHERE removed_at IS NULL",
            "saying": "SELECT id FROM kb_sayings",
            "waiting": "SELECT id FROM kb_waiting WHERE done_at IS NULL",
        ]
        return try await library.withKnowledge { store in
            // 照存进去的先后，不照号：号每回是随机的，照号排同一粒种子回回走得不一样，没过了也重现不出来
            try asked.mapValues { try store.database.rows($0 + " ORDER BY rowid").compactMap { $0[0].text } }
        }
    }

    /// 随手挑一个动作、几个对得上或对不上的目标
    static func random(_ ids: [String: [String]], _ step: Int, _ luck: inout Seeded) -> Knowledge.Change {
        func one(_ kinds: String...) -> String? { kinds.flatMap { ids[$0] ?? [] }.randomElement(using: &luck) }
        let text = "改过第\(step)回"
        switch Int.random(in: 0..<13, using: &luck) {
        case 0:
            let id = one("topic", "branch", "claim", "paragraph", "entry", "trunk", "facet") ?? ""
            let field = switch KnowledgeID.kind(of: id) {
            case .entry?: ["title", "summary", "body"].randomElement(using: &luck) ?? "title"
            case .claim?, .paragraph?: "text"
            default: "name"
            }
            return .init(op: .edit, id: id, field: field, text: text)
        case 1:
            let id = one("topic", "claim", "entry") ?? ""
            return .init(op: .reset, id: id, field: KnowledgeID.kind(of: id) == .claim ? "text" : KnowledgeID.kind(of: id) == .entry ? "title" : "name")
        case 2:
            // 标星和标写没写过轮着来，不另抽一回：多抽一回，每粒种子往后走的全变了，挑好的几粒就不管用了
            let id = one("topic", "entry"), on = Bool.random(using: &luck)
            guard step.isMultiple(of: 2) else { return .init(op: .star, id: id, on: on) }
            return .init(op: .status, id: id, state: Knowledge.Idea.State.allCases[step % 3], url: "https://example.com/\(step)")
        case 3:
            let what = one("claim", "facet", "topic", "branch") ?? ""
            return .init(op: .move, ids: [what], to: one("topic", "branch", "trunk", "facet"))
        case 4: return .init(op: .merge, ids: one("topic").map { [$0] }, into: one("topic"))
        case 5: return .init(op: .divide, ids: one("facet").map { [$0] }, name: text)
        case 6: return .init(op: .create, to: one("trunk", "branch"), kind: .branch, name: text)
        case 7: return .init(op: .create, to: one("trunk", "branch"), kind: .topic, name: text)
        case 8: return .init(op: .create, to: one("topic", "facet"), text: text, kind: .paragraph)
        case 9: return .init(op: .order, ids: (ids[["topic", "branch", "claim", "trunk"].randomElement(using: &luck) ?? "topic"] ?? []).shuffled(using: &luck))
        case 10: return .init(op: .remove, id: one("claim", "paragraph", "topic", "branch", "entry", "waiting", "saying"))
        case 11: return .init(op: .hide, id: one("entry"), to: one("topic"))
        default: return .init(op: .place, id: one("waiting"), to: one("topic", "branch", "trunk"))
        }
    }

    static func broken(_ library: Library) async throws -> [String] {
        try await library.withKnowledge { try KnowledgeCheck.problems($0.database) }
    }

    @Test("随手乱改几百下：树一下没断过；一步步全退回去，和改之前一模一样；再一步步改回来，又是改完的样子", arguments: [UInt64(7), 2026]) func undoAll(seed: UInt64) async throws {
        let library = try await Self.tree()
        let before = try await Self.snapshot(library)
        #expect(try await Self.broken(library) == [])
        var luck = Seeded(state: seed), turns: [String] = []
        for step in 0..<400 {
            let change = Self.random(try await Self.ids(library), step, &luck)
            do { turns.append(try await Self.change(library, change).turn) } catch is Rejection { continue }
            let broken = try await Self.broken(library)
            try #require(broken == [], "第 \(step) 下（\(change.op.rawValue)）把树弄断了 \(broken)：\(change)")
        }
        #expect(turns.count > 100, "做成的太少，试不出什么")
        let changed = try await Self.snapshot(library)
        var backs: [String] = []
        for turn in turns.reversed() {
            backs.append(try await Self.change(library, .init(op: .undo, turn: turn)).turn)
            let broken = try await Self.broken(library)
            try #require(broken == [], "退回时把树弄断了 \(broken)：\(turn)")
        }
        let after = try await Self.snapshot(library)
        #expect(after.subtracting(before).sorted() == [] && before.subtracting(after).sorted() == [])
        // 防：退的时候删掉的一节、一页还没放回来，要放到它们里面的就当成「后来又改过」留在原处
        for back in backs.reversed() {
            let kept = try await Self.change(library, .init(op: .undo, turn: back)).kept ?? []
            try #require(kept == [], "再改一次时没改回去：\(back)")
        }
        let again = try await Self.snapshot(library)
        #expect(again.subtracting(changed).sorted() == [] && changed.subtracting(again).sorted() == [])
    }

    @Test("撤了再改一次：分出去的一节又在新的那一页；和上一层一起回来的一页还挂在它下面，不挂到更上面去") func redoes() async throws {
        let library = try await Self.tree(), ids = try await Self.ids(library)
        let trunk = try #require(ids["trunk"]?.first), facet = try #require(ids["facet"]?.first)
        func redone(_ turn: String) async throws {
            let changed = try await Self.snapshot(library), back = try await Self.change(library, .init(op: .undo, turn: turn))
            #expect(try await Self.snapshot(library) != changed)
            #expect(try await Self.change(library, .init(op: .undo, turn: back.turn)).kept == nil)
            let again = try await Self.snapshot(library)
            #expect(again.subtracting(changed).sorted() == [] && changed.subtracting(again).sorted() == [])
            #expect(try await Self.broken(library) == [])
        }
        try await redone(Self.change(library, .init(op: .divide, ids: [facet], name: "分出来的一页")).turn)

        // 拿掉过的一页回来，同一回里又在它下面新开一页
        let above = try #require(try await Self.change(library, .init(op: .create, to: trunk, kind: .topic, name: "上面那页")).id)
        try await Self.change(library, .init(op: .remove, id: above))
        try await redone(library.withKnowledge { store in
            try store.turn(.user, at: TestAgent.now) { turn in
                try turn.update(.nodes, above, ["gone_at": .null])
                _ = try turn.grow(.topic, under: above, name: "下面那页")
            }.id
        })
    }

    /// 用户定过的几处现在什么样：改过的字、挪过的位置、拿掉的东西
    static func mine(_ library: Library) async throws -> [String: String] {
        try await library.withKnowledge { store in
            var kept: [String: String] = [:]
            for (table, place) in [
                ("kb_nodes", "parent"), ("kb_claims", "gone_at"), ("kb_places", "facet"), ("kb_paragraphs", "topic"), ("kb_entries", "item"),
            ] {
                for row in try store.database.rows("SELECT id, mine, \(place) FROM \(table) WHERE mine IS NOT NULL") {
                    let fields = KnowledgeTable.mine(row[1].text)
                    let moved = fields[KnowledgeTurn.place] == nil ? "" : "挪到 \(row[2])"
                    kept[row[0].text ?? ""] = fields.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: "；") + moved
                }
            }
            for row in try store.database.rows("SELECT id FROM kb_entries WHERE removed_at IS NOT NULL") { kept["移出 " + (row[0].text ?? "")] = "" }
            return kept
        }
    }

    static func randomStep(_ ids: [String: [String]], _ number: Int, _ luck: inout Seeded) -> Knowledge.Settle.Step {
        func one(_ kinds: String...) -> String? { kinds.flatMap { ids[$0] ?? [] }.randomElement(using: &luck) }
        let text = "AI 第\(number)回写的"
        switch Int.random(in: 0..<11, using: &luck) {
        case 0: return .init(op: .claim, facet: one("facet"), said: one("saying"), text: text, kind: .fact)
        case 1: return .init(op: .support, claim: one("claim"), said: one("saying"), relation: .adds)
        case 2: return .init(op: .check, claim: one("claim"), text: text, mark: .confirmed, why: "查过了", checked: [])
        case 3: return .init(op: .write, facet: one("facet"), text: text)
        case 4: return .init(op: .line, topic: one("topic"), text: text)
        case 5: return .init(op: .move, facet: one("facet"), claim: one("claim"))
        case 6: return .init(op: .topic, to: one("trunk", "branch"), name: text)
        case 7: return .init(op: .gap, topic: one("topic"), text: text, why: "")
        case 8: return .init(op: .remark, said: one("saying"), fault: Bool.random(using: &luck) ? .missing : nil, why: text)
        case 9: return .init(op: .review, text: text, why: "几句都查过了")
        default: return .init(op: .wait, claims: one("saying").map { [$0] }, name: text, why: "放不准")
        }
    }

    @Test("让 AI 乱改几百下：用户改过的字、挪过的位置、移出的条目一处没变，树没断") func userWins() async throws {
        let library = try await Self.tree()
        var luck = Seeded(state: 41)
        // 先让用户改出一批定过的地方
        for step in 0..<200 {
            let change = Self.random(try await Self.ids(library), step, &luck)
            do { try await Self.change(library, change) } catch is Rejection {}
            let broken = try await Self.broken(library)
            try #require(broken == [], "用户第 \(step) 下把树弄断了 \(broken)：\(change)")
        }
        let kept = try await Self.mine(library)
        #expect(kept.count > 10, "定过的地方太少，试不出什么")
        let entries = try #require(try await Self.ids(library)["entry"])
        var done = 0
        for number in 0..<400 {
            let ids = try await Self.ids(library)
            let step = Self.randomStep(ids, number, &luck), entry = try #require(entries.randomElement(using: &luck))
            let settle = Knowledge.Settle(entry: entry, model: "编的模型", ops: [step])
            do {
                _ = try await library.withKnowledge { try $0.settle(settle, at: TestAgent.now) }
                done += 1
            } catch is Rejection { continue }
            let broken = try await Self.broken(library)
            try #require(broken == [], "AI 第 \(number) 回把树弄断了 \(broken)：\(step)")
        }
        #expect(done > 100, "AI 做成的太少，试不出什么")
        let after = try await Self.mine(library)
        for (id, value) in kept { #expect(after[id] == value, "用户定过的被动了：\(id)") }
        #expect(try await Self.broken(library) == [])
    }

    @Test("用户改过的那一段一个字不动：再沉淀时后面添一段 AI 的，以后重写的是这一段；AI 那段删掉了就不再写") func writesBesideUserText() async throws {
        let library = try await Self.tree()
        let entry = try #require(try await Self.ids(library)["entry"]?.first)
        let found = try await library.withKnowledge { try $0.database.rows("SELECT id, facet FROM kb_paragraphs WHERE text = '先磨细。' ORDER BY id LIMIT 1") }
        let own = try #require(found.first?[0].text), facet = try #require(found.first?[1].text)
        try await Self.change(library, .init(op: .edit, id: own, field: "text", text: "我自己写的一段。"))
        let owner = try await library.withKnowledge { try $0.database.rows("SELECT topic FROM kb_paragraphs WHERE id = ?", [.text(own)]) }
        let topic = try #require(owner.first?[0].text)
        let edited = try await library.withKnowledge { try $0.topic(topic) }
        #expect(edited.paragraphs.first { $0.id == own }?.ai == ["text": "先磨细。"], "改过的段带着 AI 原来写的")
        let before = try await Self.snapshot(library)

        func write(_ text: String) async throws -> Knowledge.SettleReply {
            try await library.withKnowledge {
                try $0.settle(.init(entry: entry, model: "编的模型", ops: [.init(op: .write, facet: facet, text: text)]), at: TestAgent.now)
            }
        }
        /// 这一面在着的段：号|AI 写的字|用户的字
        func paragraphs() async throws -> [String] {
            try await library.withKnowledge { store in
                try store.database.rows("SELECT id, text, mine FROM kb_paragraphs WHERE facet = ? AND gone_at IS NULL ORDER BY position, id", [.text(facet)])
                    .map { row in [row[0].text, row[1].text, row[2].text].map { $0 ?? "" }.joined(separator: "|") }
            }
        }
        let first = try await write("AI 的第一版。")
        #expect(first.refused.isEmpty)
        let one = try await paragraphs()
        try #require(one.count == 2)
        #expect(one[0].contains("我自己写的一段。") && one[1].contains("AI 的第一版。"))
        let second = try await write("AI 的第二版。")
        let two = try await paragraphs()
        try #require(two.count == 2)
        #expect(two[0] == one[0], "用户那一段一个字没动")
        #expect(two[1].contains("AI 的第二版。"))
        for turn in [second.turn, first.turn] { try await Self.change(library, .init(op: .undo, turn: turn)) }
        #expect(try await Self.snapshot(library) == before)

        _ = try await write("AI 的第三版。")
        let added = try await paragraphs()
        let ours = try #require(added.last?.split(separator: "|").first)
        try await Self.change(library, .init(op: .remove, id: String(ours)))
        #expect(try await write("AI 的第四版。").refused.count == 1)
        #expect(try await paragraphs().count == 1)
    }

    @Test("分支页、主题列表最近更新的在前；总数里记最近七天树更新了几次，撤回的不算") func newestFirst() async throws {
        let library = try await Self.tree()
        let trunk = try #require(try await Self.ids(library)["trunk"]?.first)
        let zone = try #require(TimeZone(identifier: "Asia/Shanghai"))
        func listed() async throws -> [String] {
            try await library.withKnowledge { try $0.topics(under: trunk, offset: 0, limit: 50).rows.map(\.id) }
        }
        func updates(_ at: Date) async throws -> Int {
            try await library.withKnowledge { try $0.tree(zone, now: at).totals.recent }
        }
        let before = try await listed(), count = try await updates(TestAgent.now)
        try #require(before.count > 1)
        let last = before[before.count - 1]
        let edit = Knowledge.Change(op: .edit, id: last, field: "line", text: "刚改过的一句")
        let turn = try await library.withKnowledge { try $0.change(edit, at: TestAgent.now.addingTimeInterval(60)).reply.turn }
        #expect(try await listed() == [last] + before.dropLast())
        let grouped = try await library.withKnowledge { try $0.branch(trunk, rows: 1).groups.flatMap(\.rows).map(\.id) }
        #expect(grouped.contains(last), "每一组只给一个时，给的是刚改过的那个")
        #expect(try await updates(TestAgent.now.addingTimeInterval(120)) == count + 1)
        #expect(try await updates(TestAgent.now.addingTimeInterval(8 * 86400)) == 0)
        try await Self.change(library, .init(op: .undo, turn: turn))
        #expect(try await updates(TestAgent.now.addingTimeInterval(120)) == count)
    }

    @Test("删掉一个拆解方向：它的条目一起移出，主题记一笔，待归类里等着的先不归；撤回原样") func removesDirection() async throws {
        let library = try await Self.tree()
        let direction = try #require(try await library.knowledgeDirections().directions.first(where: \.settles))
        let before = try await Self.snapshot(library), had = try await Self.ids(library)
        try #require(had["entry"]?.count == 6 && had["waiting"]?.isEmpty == false)
        let turn = try await library.withKnowledge { try $0.change(.init(op: .remove, id: direction.id), at: TestAgent.now).reply.turn }
        let left = try await Self.ids(library)
        #expect(left["entry"] == [] && left["waiting"] == [])
        let (states, noted) = try await library.withKnowledge { store in
            (try store.database.rows("SELECT DISTINCT state FROM kb_sayings ORDER BY state").compactMap { $0[0].text },
             try store.database.rows("SELECT d.text FROM kb_did d JOIN kb_turns t ON t.seq = d.turn WHERE t.id = ?", [.text(turn)])
                .compactMap { $0[0].text })
        }
        #expect(states == ["pending", "settled"], "长在树上的话留着，等着归的退回没归")
        #expect(noted.count == 6 && noted.allSatisfy { $0.hasSuffix("移出知识库") })
        try await Self.change(library, .init(op: .undo, turn: turn))
        #expect(try await Self.snapshot(library) == before)
        #expect(try await library.knowledgeDirections().directions.contains { $0.id == direction.id })
    }

    @Test("一回里有一步错了，前面几步也不留") func allOrNothing() async throws {
        let library = try await Self.tree()
        let before = try await Self.snapshot(library)
        let ids = try await Self.ids(library)
        let trunk = try #require(ids["trunk"]?.first), entry = try #require(ids["entry"]?.first)
        let ops: [Knowledge.Settle.Step] = [.init(op: .topic, to: trunk, name: "先建出来的", ref: "$t"), .init(op: .facet, topic: "$t", name: "一面"),
                                            .init(op: .line, topic: "n0000000000", text: "没有这个主题")]
        let settle = Knowledge.Settle(entry: entry, model: "编的模型", ops: ops)
        await #expect(throws: Rejection.self) { _ = try await library.withKnowledge { try $0.settle(settle, at: TestAgent.now) } }
        #expect(try await Self.snapshot(library) == before)
    }

    @Test("树重新整理：两个主题并成一个、分支挪到别的主干下，旧的号还找得到，说法和来处一句不少") func regrouped() async throws {
        let library = try await Self.tree()
        let ids = try await Self.ids(library)
        let topics = try #require(ids["topic"]), branch = try #require(ids["branch"]?.first), trunk = try #require(ids["trunk"]?.last)
        let kept = topics[0], gone = topics[1]
        var before = 0
        for topic in [kept, gone] { before += try await library.knowledgeTopic(topic).claims.flatMap(\.supports).count }
        try await Self.change(library, .init(op: .merge, ids: [gone], into: kept))
        try await Self.change(library, .init(op: .move, ids: [branch], to: trunk))
        let page = try await library.knowledgeTopic(kept)
        #expect(before > 0 && page.claims.flatMap(\.supports).count == before)
        #expect(try await library.knowledgeTopic(gone).claims.map(\.id) == page.claims.map(\.id), "旧的号照样找得到")
        #expect(try await Self.broken(library) == [])
    }
}
