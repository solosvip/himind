import Foundation

/// 沉淀好了一回（后台排着的沉淀那一步交来）：几步要么全成，要么全不成。
/// 碰到用户定过的（改过的字、挪过的、拿掉的），那一步不做、写进 refused，别的照做；指着没有的号、写错了的，整回不收。
extension KnowledgeStore {
    func settle(_ settle: Knowledge.Settle, at: Date) throws -> Knowledge.SettleReply {
        var reply = Knowledge.SettleReply(turn: "", made: [:], refused: [])
        let writes = settle.entry == nil
        let turn = try turn(.ai, at: at, entry: settle.entry, model: settle.model, writes: writes) { turn in
            if let entry = settle.entry, try turn.row(.entries, entry) == nil { throw Rejection(status: 404, message: "没有这个条目：\(entry)") }
            let work = KnowledgeSettling(turn, entry: settle.entry)
            for (index, step) in settle.ops.enumerated() {
                do { try work.run(step) } catch let refusal as KnowledgeTurn.Declined {
                    reply.refused.append(.init(at: index, why: refusal.why))
                } catch let wrong as Rejection {
                    throw Rejection(status: wrong.status, message: "第 \(index + 1) 步（\(step.op.rawValue)）：\(wrong.message)")
                }
            }
            try work.finish()
            reply.made = work.made
        }
        reply.turn = turn.id
        return reply
    }

    /// 等着沉淀的几个条目，先拆出来的在前；同一刻拆出来的照放进来的先后（号是随机的，不能拿来排）。不沉淀的方向、移出去的条目不在里面。
    /// ready 写了现在几点：没归成、先放着的（SettleStuck）也不在里面
    func pending(limit: Int, ready now: Date? = nil) throws -> [Knowledge.Pending] {
        let settling = Dictionary(try directions.list().filter(\.settles).compactMap { file in file.id.map { ($0, file.ref) } },
            uniquingKeysWith: { a, _ in a })
        guard !settling.isEmpty, limit > 0 else { return [] }
        let found = try database.rows("""
            SELECT id, item, direction, title, summary, stake, mine FROM kb_entries e
            WHERE aside_at IS NULL AND removed_at IS NULL AND direction IN (\(Self.marks(settling.count)))
              AND EXISTS (SELECT 1 FROM kb_sayings WHERE entry = e.id AND state = 'pending') \(now == nil ? "" : "AND NOT " + SettleStuck.held("e"))
            ORDER BY made_at, rowid LIMIT ?
            """, settling.keys.map(SQLite.Value.text) + (now.map { [.text(CoreDatabase.timestamp($0))] } ?? []) + [.integer(Int64(limit))])
        let items = try items(found.compactMap { $0[1].integer })
        return try found.compactMap { row in
            guard let id = row[0].text, let item = row[1].integer.flatMap({ items[$0] }), let direction = row[2].text.flatMap({ settling[$0] }) else {
                return nil
            }
            let mine = KnowledgeTable.mine(row[6].text)
            let said = try database.rows("""
                SELECT id, text, kind, origin, who, quotes FROM kb_sayings WHERE entry = ? AND state = 'pending' ORDER BY position
                """, [.text(id)]).compactMap { row -> Knowledge.Pending.Said? in
                guard let id = row[0].text, let text = row[1].text, let kind = row[2].text.flatMap(Knowledge.Kind.init(rawValue:)) else { return nil }
                return .init(id: id, text: text, kind: kind, from: row[3].text.flatMap(Knowledge.Origin.init(rawValue:)), who: row[4].text,
                             quotes: (Self.read([KeptQuote].self, row[5]) ?? []).map(\.text))
            }
            return .init(entry: id, title: mine["title"] ?? row[3].text ?? "", summary: mine["summary"] ?? row[4].text ?? "",
                stake: mine["stake"] ?? row[5].text,
                         direction: direction, item: item, claims: said)
        }
    }

    /// 这几条收藏里还等着归的条目，各是什么时候改的。先放着的也在里面
    func settlingEntries(of items: [Int64]) throws -> [(item: Int64, entry: String, seen: String)] {
        let settling = try directions.list().filter(\.settles).compactMap(\.id)
        return try database.rows(Self.settlingOfItems, [Self.json(items), Self.json(settling)]).compactMap { row in
            guard let item = row[0].integer, let entry = row[1].text, let seen = row[2].text else { return nil }
            return (item, entry, seen)
        }
    }

    static let settlingOfItems = """
        SELECT k.item_id, e.id, e.updated_at FROM kb_items k JOIN kb_entries e ON e.item = k.id
        WHERE k.item_id IN (SELECT value FROM json_each(?)) AND e.aside_at IS NULL AND e.removed_at IS NULL
          AND e.direction IN (SELECT value FROM json_each(?)) AND EXISTS (SELECT 1 FROM kb_sayings WHERE entry = e.id AND state = 'pending')
        """
}

/// 一回里的几步。临时的名（$1）建出来就换成真的号；用到没建成的那一步，也一起不做
final class KnowledgeSettling {
    typealias Step = Knowledge.Settle.Step

    private let turn: KnowledgeTurn
    /// 归的是哪个条目；没有的是照树上的说法写正文的一回
    private let entry: String?
    private var writes: Bool { entry == nil }
    private(set) var made: [String: String] = [:]
    /// 没做成的几步起的名
    private var missing: Set<String> = []
    /// 这一回新建的主题：更新记录只写一句「新建主题」，不再一面面写
    private var fresh: Set<String> = []
    /// 说法动过的几面、写过的几面：动过没重写的，那一段记成要重写
    private var moved: [String] = []
    private var written: Set<String> = []
    /// 字真的换了的几面，照先后；其中头一回有正文的，和整页头一回有正文的主题
    private var reworded: [String] = []
    private var opened: Set<String> = []
    private var bare: Set<String> = []
    /// 重写以前引着的几句：换了字以后哪一段都没引的，重新轮到写
    private var left: Set<String> = []

    init(_ turn: KnowledgeTurn, entry: String?) { (self.turn, self.entry) = (turn, entry) }

    func run(_ step: Step) throws {
        try turn.database.execute("SAVEPOINT step")
        do {
            let id = try act(step)
            if let ref = step.ref { made[ref] = id }
            try turn.database.execute("RELEASE step")
        } catch {
            try turn.database.execute("ROLLBACK TO step")
            try turn.database.execute("RELEASE step")
            if let ref = step.ref { missing.insert(ref) }
            if let owned = error as? KnowledgeTurn.UserOwned { throw KnowledgeTurn.Declined(why: Self.why(owned)) }
            throw error
        }
    }

    /// 几步都做完了：没重写的几段记成要重写，更新记录补上写过的几面。归类时顺手写的不另说：那一句已经写着补充了哪一面
    func finish() throws {
        for facet in moved where !written.contains(facet) { try turn.stale(facet: facet) }
        for claim in left.sorted() { try turn.reconsider(ifUncited: claim) }
        var topics: [String] = [], first: [String: String] = [:], again: [String: String] = [:]
        for facet in reworded where writes || !moved.contains(facet) {
            guard let topic = try turn.topic(ofFacet: facet), !fresh.contains(topic) else { continue }
            // 「结论」是照别的面定的：跟着它们一起换的，不另说；头一回写出来的要说
            if try reworded.count > 1 && !opened.contains(facet) && turn.row(.nodes, facet)?["name"] == .text(KnowledgePage.verdict) { continue }
            if !topics.contains(topic) { topics.append(topic) }
            let name = "「\(try turn.name(of: facet))」"
            if opened.contains(facet) { first[topic, default: ""] += name } else { again[topic, default: ""] += name }
        }
        for topic in topics {
            if bare.contains(topic) {
                try turn.did(topic, .edit, "写成正文")
                continue
            }
            if let names = first[topic] { try turn.did(topic, .edit, "写成\(names)的正文") }
            if let names = again[topic] { try turn.did(topic, .edit, "重写\(names)") }
        }
    }

    // MARK: - 一步一步

    private func act(_ step: Step) throws -> String? {
        switch step.op {
        case .branch:
            let above = try turn.node(try real(step.to), [.trunk, .branch], "上一层"), kind: Knowledge.Level = above.kind == .trunk ? .branch : .twig
            let name = try named(step.name)
            return try turn.child(of: above.id, kind, named: name) ?? turn.grow(kind, under: above.id, name: name, takes: step.takes, excludes: step.excludes)
        case .topic:
            let above = try turn.node(try real(step.to), [.trunk, .branch, .twig], "上一层"), name = try named(step.name)
            if let there = try turn.child(of: above.id, .topic, named: name) { return there }
            let id = try turn.grow(.topic, under: above.id, name: name)
            fresh.insert(id)
            try turn.did(id, .newTopic, "新建主题")
            return id
        case .facet:
            let topic = try turn.node(try real(step.topic), [.topic], "主题").id, name = try named(step.name)
            if let there = try turn.child(of: topic, .facet, named: name) { return there }
            // 「从哪开始」这样它自己加的一面：用户改了名字的还是那一面，删掉了的不再加
            if step.first == true || KnowledgePage.sections.contains(name), let old = try turn.database.rows("""
                SELECT id, gone_at FROM kb_nodes WHERE parent = ? AND kind = 'facet' AND name = ? ORDER BY gone_at IS NOT NULL LIMIT 1
                """, [.text(topic), .text(name)]).first {
                guard old[1] == .null else { throw KnowledgeTurn.Declined(why: "「\(name)」用户已经删除") }
                return old[0].text
            }
            return try turn.grow(.facet, under: topic, name: name, first: step.first == true)
        case .claim: return try claim(step)
        case .support: return try support(step)
        case .check: return try check(step)
        case .remark:
            let said = try turn.saying(step.said).id
            // 要放上树的那一步没做成（用户刚把那一句删了）：这一笔也不记
            guard let source = try turn.source(of: said)?["id"]?.text else { throw KnowledgeTurn.Declined(why: "这句说法没有归入知识树") }
            try turn.update(.sources, source, ["fault": step.fault.map { .text($0.rawValue) } ?? .null,
                                                "note": step.fault == nil ? .null : .text(step.why ?? "")])
            return said
        case .review:
            guard let entry else { throw Rejection(status: 400, message: "没说是哪个条目的总评") }
            try turn.update(.entries, entry, ["verdict": .text(Self.unmarked(try text(step.text))), "verdict_why": .text(step.why ?? "")])
            return entry
        case .write: return try write(step)
        case .clear: return try clear(step)
        case .unused:
            let place = try place(of: turn.claim(try real(step.claim)).id, on: real(step.topic))
            guard let why = step.why, !why.isEmpty else { throw Rejection(status: 400, message: "没说为什么没写进正文") }
            // 页上还引着的（用户自己写的段里有），就是写进去了
            try turn.update(.places, place.id, ["unused": .text(turn.isCited(place.claim, onPageOf: place.facet) ? "" : why)])
            return place.claim
        case .line:
            let topic = try turn.node(try real(step.topic), [.topic], "主题").id
            try turn.update(.nodes, topic, ["line": .text(Self.unmarked(try text(step.text))), "updated_at": .text(turn.stamp)])
            return topic
        case .brief:
            let facet = try turn.node(try real(step.facet), [.facet], "这一面").id
            try turn.brief(facet, Self.unmarked(try text(step.text)))
            return facet
        case .label:
            let place = try place(of: turn.claim(try real(step.claim)).id, on: real(step.topic))
            try turn.label(place, step.name, step.text.map(Self.unmarked))
            return place.claim
        case .rows:
            let topic = try turn.node(try real(step.topic), [.topic], "主题").id
            if try turn.layOut(topic) { try turn.did(topic, .edit, KnowledgeTurn.laidOut) }
            return topic
        case .reword: return try turn.reword(turn.claim(try real(step.claim)).id, on: real(step.topic), Self.unmarked(try text(step.text)))
        case .gap:
            let topic = try turn.node(try real(step.topic), [.topic], "主题").id, text = try text(step.text)
            let open = try turn.database.rows("SELECT id FROM kb_gaps WHERE topic = ? AND text = ? AND filled_at IS NULL", [.text(topic), .text(text)])
            if let there = open.first?[0].text { return there }
            let id = KnowledgeID.new(.gap)
            let last = try turn.database.rows("SELECT COALESCE(MAX(position), -1) + 1 FROM kb_gaps WHERE topic = ?", [.text(topic)])[0][0]
            try turn.insert(.gaps, ["id": .text(id), "topic": .text(topic), "position": last, "text": .text(text), "why": .text(step.why ?? "")])
            return id
        case .filled:
            guard let gap = try real(step.gap), try turn.row(.gaps, gap) != nil else { throw Rejection(status: 404, message: "没有这一条还缺的") }
            try turn.update(.gaps, gap, ["filled_at": .text(turn.stamp)])
            return gap
        case .relate:
            let topics = try (step.topics ?? []).map { try turn.node(try real($0), [.topic], "主题").id }
            guard topics.count == 2, topics[0] != topics[1] else { throw Rejection(status: 400, message: "相关要写两个不一样的主题") }
            let pair = topics.sorted()
            if try turn.row(.related, pair[0], pair[1]) == nil {
                try turn.insert(.related, ["a": .text(pair[0]), "b": .text(pair[1]), "why": .text(step.why ?? ""), "hand": .text(turn.hand.rawValue)])
            }
            return nil
        case .move:
            let claim = try turn.claim(try real(step.claim)), facet = try turn.node(try real(step.facet), [.facet], "这一面").id
            guard let place = try turn.topic(ofFacet: facet).flatMap({ try turn.place(of: claim.id, on: $0) }) else {
                throw Rejection(status: 400, message: "只能在同一个主题里挪")
            }
            guard place.facet != facet else { return claim.id }
            try turn.update(.places, place.id, ["facet": .text(facet), "position": turn.last(in: facet)])
            try turn.update(.claims, claim.id, ["updated_at": .text(turn.stamp)])
            try touched(place.facet)
            try touched(facet)
            try turn.sweep(facet: place.facet, into: facet)
            return claim.id
        case .place:
            let claim = try turn.claim(try real(step.claim)).id, facet = try turn.node(try real(step.facet), [.facet], "这一面").id
            guard let topic = try turn.topic(ofFacet: facet), try turn.place(of: claim, on: topic) == nil else { return claim }
            try turn.put(claim, in: facet)
            try touched(facet)
            if !fresh.contains(topic) { try turn.did(topic, .add, "补充「\(turn.name(of: facet))」") }
            return claim
        case .order: return try order(step)
        case .wait: return try wait(step)
        case .skip:
            for saying in try sayings(step) { try turn.move(saying, to: "skipped", why: step.why ?? "") }
            return nil
        }
    }

    private func claim(_ step: Step) throws -> String {
        let facet = try turn.node(try real(step.facet), [.facet], "这一面").id, said = try step.said == nil ? nil : saying(step.said)
        let words = step.text.map(Self.unmarked)?.trimmingCharacters(in: .whitespacesAndNewlines)
        // 没有哪条收藏这么说的，得有查到的出处
        guard said != nil || (words?.isEmpty == false && step.checked?.isEmpty == false) else { throw Rejection(status: 400, message: "没说是条目里的哪一句，也没写查到的出处") }
        let id = try turn.plant(said, in: facet, text: words?.isEmpty == false ? words : nil, kind: step.kind, mark: step.mark, why: step.why,
            checked: step.checked ?? [])
        try touched(facet)
        if let topic = try turn.topic(ofFacet: facet), !fresh.contains(topic) { try turn.did(topic, .add, "补充「\(turn.name(of: facet))」") }
        return id
    }

    private func support(_ step: Step) throws -> String {
        let claim = try turn.claim(try real(step.claim)), said = try saying(step.said), relation = step.relation ?? .same
        try turn.hold(claim.id, by: said, relation)
        // 又有一条这么说，话没变，不用重写；补了东西的、说得相反的要。放在几页上的，几页都要
        if relation != .same { try turn.reconsider(claim.id) }
        let text = KnowledgeTurn.brief(KnowledgeTurn.shown(claim.row))
        for place in try turn.places(of: claim.id) {
            try relation == .same ? turn.bump(facet: place.facet) : touched(place.facet)
            guard let topic = try turn.topic(ofFacet: place.facet), !fresh.contains(topic) else { continue }
            switch relation {
            case .same: try turn.did(topic, .support, text + "新增一条来源")
            case .adds: try turn.did(topic, .support, text + "新增一条补充")
            case .against: try turn.did(topic, .dispute, text + "出现不同说法")
            }
        }
        return claim.id
    }

    /// 在哪一页上的那一处；没说哪一页的是头一处
    private func place(of claim: String, on topic: String?) throws -> KnowledgeTurn.Place {
        guard let place = try turn.place(of: claim, on: topic.map { try turn.node($0, [.topic], "主题").id }) else {
            throw Rejection(status: 400, message: "这一页上没有这条说法")
        }
        return place
    }

    private func check(_ step: Step) throws -> String {
        let claim = try turn.claim(try real(step.claim))
        guard let mark = step.mark else { throw Rejection(status: 400, message: "没写标成什么") }
        let old = KnowledgeTurn.shown(claim.row, "mark"), words = step.text.map(Self.unmarked)?.trimmingCharacters(in: .whitespacesAndNewlines)
        var values: KnowledgeTable.Row = ["mark": .text(mark.rawValue), "why": .text(step.why ?? ""), "checked": try KnowledgeStore.json(step.checked ?? []),
                                          "updated_at": .text(turn.stamp)]
        // 用户自己改过字的，改不了：标记说的是改准以后的那句，也一起不动
        if let words, !words.isEmpty { values["text"] = .text(words) }
        let corrected = values["text"].map { $0 != claim.row["text"] } ?? false
        try turn.update(.claims, claim.id, values)
        guard old != mark.rawValue || corrected else { return claim.id }
        try turn.stale(citing: claim.id)
        try turn.reconsider(claim.id)
        let text = KnowledgeTurn.brief(corrected ? words ?? "" : KnowledgeTurn.shown(claim.row))
        for place in try turn.places(of: claim.id) {
            try touched(place.facet)
            guard let topic = try turn.topic(ofFacet: place.facet), !fresh.contains(topic) else { continue }
            if corrected {
                try turn.did(topic, .correct, "更正：" + text)
                continue
            }
            switch mark {
            case .confirmed: try turn.did(topic, .support, text + "已证实")
            case .wrong: try turn.did(topic, .correct, "更正：" + text + "有误")
            case .disputed: try turn.did(topic, .dispute, text + "出现不同说法")
            case .single: try turn.did(topic, .correct, text + "改为单一来源")
            case .opinion: try turn.did(topic, .correct, text + "改为观点")
            }
        }
        return claim.id
    }

    /// 一面只有一段 AI 写的：有了就重写它；两个主题并过来剩下的另一段收掉。
    /// 那一段用户改过的一个字不动，后面另添一段 AI 的，以后重写的是这一段
    private func write(_ step: Step) throws -> String {
        let facet = try turn.node(try real(step.facet), [.facet], "这一面").id, text = try text(step.text)
        guard let topic = try turn.topic(ofFacet: facet) else { throw Rejection(status: 404, message: "这一面没有主题") }
        let cited = KnowledgePage.cited(text)
        for cite in cited {
            guard try turn.place(of: turn.claim(cite).id, on: topic) != nil else {
                throw Rejection(status: 400, message: "引了一句不在这个主题里的说法：\(cite)")
            }
        }
        let there = try turn.database.rows("SELECT id, mine, gone_at, text FROM kb_paragraphs WHERE facet = ? AND text != '' ORDER BY position, id",
            [.text(facet)])
        let live = there.filter { $0[2] == .null }, own = live.filter { KnowledgeTable.mine($0[1].text)["text"] == nil }, free = own.compactMap { $0[0].text }
        let id = free.first ?? KnowledgeID.new(.paragraph), same = own.count == 1 && own[0][3].text == text
        if !written.contains(facet), !same {
            if live.isEmpty { opened.insert(facet) }
            // 只写了「结论」的不算有了正文
            if try !KnowledgePage.sections.contains(turn.name(of: facet)),
               try turn.database.rows("SELECT 1 FROM kb_paragraphs WHERE topic = ? AND gone_at IS NULL LIMIT 1", [.text(topic)]).isEmpty { bare.insert(topic) }
            reworded.append(facet)
        }
        if free.isEmpty {
            guard !there.contains(where: { KnowledgeTable.mine($0[1].text)[KnowledgeTurn.place] != nil }) else {
                throw KnowledgeTurn.Declined(why: "这一段用户删掉了，不再写")
            }
            let last = try turn.database.rows("SELECT COALESCE(MAX(position), -1) + 1 FROM kb_paragraphs WHERE topic = ?", [.text(topic)])[0][0]
            try turn.insert(.paragraphs, ["id": .text(id), "topic": .text(topic), "facet": .text(facet), "position": last, "text": .text(text),
                "updated_at": .text(turn.stamp)])
        } else {
            // 一个字没变的，只把「要重写」去掉
            try turn.update(.paragraphs, id, same ? ["stale": .integer(0)] : ["text": .text(text), "stale": .integer(0), "updated_at": .text(turn.stamp)])
            for other in free.dropFirst() { try turn.update(.paragraphs, other, ["gone_at": .text(turn.stamp)]) }
        }
        for cite in cited { if let place = try turn.place(of: cite, on: topic) { try turn.update(.places, place.id, ["unused": .text("")]) } }
        for old in own { left.formUnion(KnowledgePage.cited(old[3].text ?? "")) }
        if !same { try turn.bump(facet: facet) }
        written.insert(facet)
        return id
    }

    /// 不装说法的一面没有要写的了：AI 写的那段收掉。面留着：收了面，就和用户删掉的分不开，以后再有也写不进来
    private func clear(_ step: Step) throws -> String {
        let facet = try turn.node(try real(step.facet), [.facet], "这一面").id
        guard try turn.isEmpty(facet) else {
            throw KnowledgeTurn.Declined(why: "这一面里还有说法")
        }
        written.insert(facet)
        var cleared = false
        for row in try turn.database.rows("SELECT id, mine, text FROM kb_paragraphs WHERE facet = ? AND text != '' AND gone_at IS NULL", [.text(facet)]) {
            guard let id = row[0].text, KnowledgeTable.mine(row[1].text)["text"] == nil else { continue }
            try turn.update(.paragraphs, id, ["gone_at": .text(turn.stamp)])
            left.formUnion(KnowledgePage.cited(row[2].text ?? ""))
            cleared = true
        }
        guard cleared, let topic = try turn.topic(ofFacet: facet) else { return facet }
        try turn.bump(facet: facet)
        try turn.did(topic, .edit, "移除「\(turn.name(of: facet))」一节")
        return facet
    }

    /// 写到的几面，在它们原来占着的几个位置上换着坐
    private func order(_ step: Step) throws -> String {
        let topic = try turn.node(try real(step.topic), [.topic], "主题").id, all = try turn.children(of: topic, .facet).map(\.id)
        var wanted = try (step.facets ?? []).map { try turn.node(try real($0), [.facet], "这一面").id }
        guard Set(wanted).count == wanted.count, Set(wanted).isSubset(of: all) else { throw Rejection(status: 400, message: "先后写得不对：几面要都在这个主题里") }
        let moving = Set(wanted)
        for (index, id) in all.map({ moving.contains($0) ? wanted.removeFirst() : $0 }).enumerated() {
            try turn.update(.nodes, id, ["position": .integer(Int64(index))])
        }
        return topic
    }

    // MARK: - 待归类

    private func wait(_ step: Step) throws -> String {
        let said = try sayings(step)
        guard !said.isEmpty else { throw Rejection(status: 400, message: "没说是哪几句") }
        let near = try (step.near ?? []).compactMap { try turn.home(of: try real($0) ?? $0)?.id }
        let name = step.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        var values: KnowledgeTable.Row = ["added_at": .text(turn.stamp)]
        if !name.isEmpty { values["name"] = .text(name) }
        if let why = step.why, !why.isEmpty { values["why"] = .text(why) }
        if let trunk = try step.trunk.flatMap({ try proposal($0, why: step.why ?? "") }) { values["trunk"] = .text(trunk) }
        // 写了是哪一格的放进那一格；没写的，同名的那格还开着就算它
        let open = try real(step.to) ?? turn.database.rows("SELECT id FROM kb_waiting WHERE kind = 'claims' AND name = ? AND done_at IS NULL", [.text(name)])
            .first?[0].text
        let cell: String
        if let open {
            guard let row = try turn.row(.waiting, open), row["kind"]?.text == "claims" else { throw Rejection(status: 404, message: "待归类里没有这一格") }
            guard row["done_at"] ?? .null == .null else { throw KnowledgeTurn.Declined(why: "「\(row["name"]?.text ?? "")」这一格已经处理过了") }
            let kept = KnowledgeStore.read([String].self, row["near"]) ?? []
            values["near"] = try KnowledgeStore.json(kept + near.filter { !kept.contains($0) })
            try turn.update(.waiting, open, values)
            // 换了一根等的：原来那根没格子等了就收掉
            if let old = row["trunk"]?.text, let new = values["trunk"]?.text, old != new { try turn.close(ifEmpty: old) }
            cell = open
        } else {
            guard !name.isEmpty else { throw Rejection(status: 400, message: "待归类的一格没起名字") }
            cell = KnowledgeID.new(.waiting)
            try turn.insert(.waiting, ["why": .text("")].merging(values) { $1 }
                .merging(["id": .text(cell), "kind": .text("claims"), "near": try KnowledgeStore.json(near)]) { $1 })
        }
        for saying in said { try turn.move(saying, to: "waiting", cell: cell) }
        return cell
    }

    /// 想添的一根主干：同名的已经提过就是它；用户说过不要的、树上已经有的，不再提
    private func proposal(_ trunk: Step.Trunk, why: String) throws -> String? {
        let name = try named(trunk.name)
        guard try turn.child(of: nil, .trunk, named: name) == nil else { return nil }
        let known = try turn.database.rows("SELECT id, done_at, declined FROM kb_waiting WHERE kind = 'trunk' AND name = ?", [.text(name)])
        if let open = known.first(where: { $0[1] == .null })?[0].text { return open }
        guard !known.contains(where: { $0[2].integer == 1 }) else { return nil }
        let id = KnowledgeID.new(.waiting)
        try turn.insert(.waiting, ["id": .text(id), "kind": .text("trunk"), "name": .text(name), "why": .text(why), "near": .text("[]"),
                                   "takes": .text(trunk.takes ?? ""), "excludes": .text(trunk.excludes ?? ""), "added_at": .text(turn.stamp)])
        return id
    }

    // MARK: - 小件

    private func touched(_ facet: String) throws {
        if !moved.contains(facet) { moved.append(facet) }
        try turn.bump(facet: facet)
    }

    /// 临时的名换成真的号
    private func real(_ id: String?) throws -> String? {
        guard let id, id.hasPrefix("$") else { return id }
        if let real = made[id] { return real }
        guard missing.contains(id) else { throw Rejection(status: 400, message: "\(id) 还没建出来") }
        throw KnowledgeTurn.Declined(why: "要用的 \(id) 那一步没做成")
    }

    /// 还能归的一句：等着的、在待归类里的。用户说过不要的、收起来了的不动
    private func saying(_ id: String?) throws -> String {
        let said = try turn.saying(id)
        switch said.row["state"]?.text {
        case "pending", "waiting": return said.id
        case "settled": throw Rejection(status: 409, message: "\(KnowledgeTurn.brief(KnowledgeTurn.shown(said.row)))已经归入知识树")
        default: throw KnowledgeTurn.Declined(why: "\(KnowledgeTurn.brief(KnowledgeTurn.shown(said.row)))已经定了不归入知识树")
        }
    }

    private func sayings(_ step: Step) throws -> [String] { try (step.claims ?? []).map(saying) }

    private func named(_ name: String?) throws -> String {
        let name = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !name.isEmpty else { throw Rejection(status: 400, message: "没起名字") }
        return name
    }

    /// 字里的 [^$2] 换成真的号
    private func text(_ text: String?) throws -> String {
        var text = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !text.isEmpty else { throw Rejection(status: 400, message: "没写字") }
        for ref in KnowledgePage.cited(text) where ref.hasPrefix("$") { text = text.replacingOccurrences(of: "[^\(ref)]", with: "[^\(try real(ref) ?? ref)]") }
        return text
    }

    private static func unmarked(_ text: String) -> String { text.replacingOccurrences(of: #"\[\^[^\]\s]+\]"#, with: "", options: .regularExpression) }

    private static func why(_ owned: KnowledgeTurn.UserOwned) -> String {
        if owned.column == "gone_at" { return "用户已经拿掉了，不动" }
        switch (owned.table, owned.column) {
        case (.nodes, "line"): return "这一句话是用户自己写的，不动"
        case (.paragraphs, _): return "这一段是用户自己写的，不动"
        case (.places, "facet"): return "这一句是用户放在这儿的，不动"
        case (.claims, "mark"), (.claims, "why"): return "这个标记是用户自己定的，不动"
        default: return "这一栏是用户自己定的，不动"
        }
    }
}
