import Foundation

// 用户挪、并、分、拿掉、放进来。拿掉都是记个日子，东西还在库里，退回时放得回来；
// 一样东西走了，引它的几段记成要重写，空了的面、空了的主题跟着收掉。
extension KnowledgeEditing {
    // MARK: - 挪

    func move(_ change: Change) throws {
        let ids = change.ids ?? change.id.map { [$0] } ?? [], to = try needed(change.to, "挪到哪")
        guard !ids.isEmpty else { throw Rejection(status: 400, message: "没说挪哪一个") }
        let loose = try ids.filter { try turn.home(of: $0).map { $0.kind == .topic && $0.row["parent"] ?? .null == .null } ?? false }
        for id in ids {
            switch KnowledgeID.kind(of: id) {
            case .claim?: try move(claim: id, on: change.page, to: to)
            case .facet?: try move(facet: id, to: try turn.node(to, [.topic], "要放进去的主题").id)
            case .node?: try move(node: id, to: to)
            default: throw Rejection(status: 400, message: "这一项不能移动：\(id)")
            }
        }
        try lead(loose)
    }

    /// 没上树的几页放好了，想放在同一处的一页都没剩：记下来，以后想放在那儿的也跟着放这儿。还剩着的，是他单独挪走了几页，不算
    private func lead(_ pages: [String]) throws {
        guard !pages.isEmpty else { return }
        let loose = KnowledgeLoose(database)
        func words(_ aim: KnowledgeLoose.Aim?) -> String? { if case .words(let words)? = aim { PageNames.key(words) } else { nil } }
        let left = Set(try loose.heaps().compactMap { words($0.aim) })
        for page in pages {
            guard let there = try turn.home(of: page), let wants = words(try loose.aim(there.row["wants"]?.text)), !left.contains(wants) else { continue }
            let mine = KnowledgeTable.mine(there.row["mine"]?.text).merging([KnowledgeTurn.leads: "1"]) { $1 }
            try turn.update(.nodes, there.id, ["mine": KnowledgeTable.json(mine).map(SQLite.Value.text) ?? .null])
        }
    }

    /// 一句说法从 page 那一页挪到一面里；给的是主题，就放进同名的那一面，没有就开一面。别的页上的照旧在
    private func move(claim id: String, on page: String?, to: String) throws {
        let claim = try turn.claim(id), target = try turn.node(to, [.topic, .facet], "要放进去的主题"), place = try place(of: id, on: page)
        let facet = try target.kind == .facet ? target.id : self.facet(in: target.id, named: turn.name(of: place.facet))
        guard facet != place.facet, let from = try turn.topic(ofFacet: place.facet), let there = try turn.topic(ofFacet: facet) else { return }
        try turn.stale(citing: id, onPageOf: place.facet)
        if from != there, let same = try turn.place(of: id, on: there) {
            // 那一页上本来就有它：这一处拿掉就行
            try turn.lift(place, for: same)
        } else {
            try turn.update(.places, place.id, ["facet": .text(facet), "position": turn.last(in: facet), "mine": turn.placed])
            try turn.reconsider(moved: place, to: facet)
        }
        try turn.update(.claims, id, ["updated_at": .text(turn.stamp)])
        try turn.stale(facet: facet)
        try turn.sweep(facet: place.facet, into: facet)
        let text = KnowledgeTurn.brief(KnowledgeTurn.shown(claim.row))
        if from == there { try turn.did(from, .move, "\(text)移动到「\(turn.name(of: facet))」") } else {
            try turn.did(from, .move, "\(text)移动到「\(turn.name(of: there))」")
            try turn.did(there, .move, "从「\(turn.name(of: from))」移入\(text)")
            try turn.sweep(topic: from, into: there)
        }
        for topic in Set([from, there]) { try turn.bump(topic: topic) }
    }

    /// 在哪一页上动的：一条说法放在几页上时照它认；没说的是头一处
    private func place(of claim: String, on page: String?) throws -> KnowledgeTurn.Place {
        guard let place = try turn.place(of: claim, on: page.map { try turn.node($0, [.topic], "主题").id }) else {
            throw Rejection(status: 404, message: "这一页上找不到这条说法，可能已被删除")
        }
        return place
    }

    private func facet(in topic: String, named name: String) throws -> String {
        try turn.child(of: topic, .facet, named: name) ?? turn.grow(.facet, under: topic, name: name)
    }

    /// 用户放在这儿的：AI 不许再挪
    private func placed(_ row: KnowledgeTable.Row) -> SQLite.Value {
        .text(KnowledgeTable.json(KnowledgeTable.mine(row["mine"]?.text).merging([KnowledgeTurn.place: "1"]) { $1 })!)
    }

    private func move(facet id: String, to topic: String) throws {
        let facet = try turn.node(id, [.facet], "这一面")
        guard let from = facet.row["parent"]?.text, from != topic else { return }
        let name = KnowledgeTurn.name(facet.row)
        try carry(facet.id, facet.row, to: topic)
        try turn.recheck(page: from)
        try turn.recheck(page: topic)
        try turn.did(from, .move, "「\(name)」移动到「\(turn.name(of: topic))」")
        try turn.did(topic, .move, "从「\(turn.name(of: from))」移入「\(name)」")
        try turn.sweep(topic: from, into: topic)
        for topic in [from, topic] { try turn.bump(topic: topic) }
    }

    /// 一面连同它的说法、段落搬到另一个主题；那边有同名的就并进去，那边已经有的说法不放两回
    private func carry(_ id: String, _ row: KnowledgeTable.Row, to topic: String) throws {
        let there = try turn.child(of: topic, .facet, named: KnowledgeTurn.name(row))
        for found in try database.rows("SELECT claim FROM kb_places WHERE facet = ? AND gone_at IS NULL ORDER BY position, id", [.text(id)]) {
            guard let claim = found[0].text, let same = try turn.place(of: claim, on: topic) else { continue }
            for place in try turn.places(of: claim) where place.facet == id { try turn.lift(place, for: same) }
        }
        for found in try database.rows("SELECT id FROM kb_paragraphs WHERE facet = ? ORDER BY position, id", [.text(id)]) {
            guard let paragraph = found[0].text else { continue }
            let last = try database.rows("SELECT COALESCE(MAX(position), -1) + 1 FROM kb_paragraphs WHERE topic = ?", [.text(topic)])[0][0]
            try turn.update(.paragraphs, paragraph, ["topic": .text(topic), "facet": .text(there ?? id), "position": last])
        }
        guard let there else {
            let last = try database.rows("SELECT COALESCE(MAX(position), -1) + 1 FROM kb_nodes WHERE parent = ?", [.text(topic)])[0][0]
            try turn.update(.nodes, id, ["parent": .text(topic), "position": last, "mine": placed(row)])
            return
        }
        var last = try turn.last(in: there).integer ?? 0
        for found in try database.rows("SELECT id FROM kb_places WHERE facet = ? ORDER BY position, id", [.text(id)]) {
            guard let place = found[0].text else { continue }
            try turn.update(.places, place, ["facet": .text(there), "position": .integer(last)])
            last += 1
        }
        try turn.stale(facet: there)
        try turn.update(.nodes, id, ["gone_at": .text(turn.stamp), "gone_to": .text(there)])
    }

    private func move(node id: String, to: String) throws {
        let node = try turn.node(id, [.trunk, .branch, .twig, .topic], "要移动的"), above = try turn.node(to, [.trunk, .branch, .twig, .topic], "要放的地方")
        let name = KnowledgeTurn.name(node.row), there = KnowledgeTurn.name(above.row)
        guard node.kind != .trunk else { throw Rejection(status: 400, message: "主干不能移动") }
        guard node.id != above.id else { throw Rejection(status: 400, message: "不能移动到自己下面") }
        guard node.row["parent"]?.text != above.id else { return }
        if above.kind == .topic {
            // 主题下面只能归主题，那个主题自己要在树上
            guard node.kind == .topic else { throw Rejection(status: 400, message: "主题「\(there)」下面只能放主题") }
            guard try !turn.isInside(above.id, of: node.id) else { throw Rejection(status: 409, message: "「\(there)」在「\(name)」下面，不能反过来放") }
            guard above.row["parent"] ?? .null != .null else { throw Rejection(status: 409, message: "「\(there)」还没有放到知识树上") }
        }
        var kind = node.kind
        if kind != .topic {
            guard above.kind != .twig else { throw Rejection(status: 400, message: "下级分支「\(there)」下面只能放主题") }
            kind = above.kind == .trunk ? .branch : .twig
            guard try kind == .branch || turn.children(of: node.id, .twig).isEmpty else {
                throw Rejection(status: 409, message: "「\(name)」下面有下级分支，不能移动到「\(there)」：分支最多两级")
            }
        }
        let old = try turn.place(of: node.id),
            last = try database.rows("SELECT COALESCE(MAX(position), -1) + 1 FROM kb_nodes WHERE parent = ?", [.text(above.id)])[0][0]
        try turn.update(.nodes, node.id, ["parent": .text(above.id), "kind": .text(kind.rawValue), "position": last, "mine": placed(node.row)])
        let from = old.isEmpty ? "" : "从「\(old.joined(separator: " › "))」"
        if kind == .topic { try turn.did(node.id, .move, from + "移动到「\(turn.place(of: node.id).joined(separator: " › "))」") }
    }

    // MARK: - 并、分

    /// 几个主题并进一个：面、段落、还缺的、相关都搬过去，一句不丢；旧的号照样找得到新的地方
    func merge(_ change: Change) throws {
        let into = try turn.node(try needed(change.into, "并进哪个主题"), [.topic], "要并进去的主题").id
        let ids = try (change.ids ?? []).map { try turn.node($0, [.topic], "主题").id }.filter { $0 != into }
        guard !ids.isEmpty else { throw Rejection(status: 400, message: "没说把哪几个主题并进来") }
        for from in ids where try turn.home(of: from)?.id == from {
            let name = try turn.name(of: from)
            try turn.rehang(from, onto: into)
            // 拿掉了的几面也搬过去：以后退回那一回，才有地方放
            for found in try database.rows("SELECT id, gone_at FROM kb_nodes WHERE parent = ? AND kind = 'facet' ORDER BY position, id", [.text(from)]) {
                guard let id = found[0].text, let row = try turn.row(.nodes, id) else { continue }
                if found[1] == .null { try carry(id, row, to: into) } else { try turn.update(.nodes, id, ["parent": .text(into)]) }
            }
            for found in try database.rows("SELECT id FROM kb_paragraphs WHERE topic = ? ORDER BY position, id", [.text(from)]) {
                guard let id = found[0].text else { continue }
                let last = try database.rows("SELECT COALESCE(MAX(position), -1) + 1 FROM kb_paragraphs WHERE topic = ?", [.text(into)])[0][0]
                try turn.update(.paragraphs, id, ["topic": .text(into), "position": last])
            }
            try turn.follow(topic: from, into: into)
            try turn.call(into, name)
            try turn.update(.nodes, from, ["gone_at": .text(turn.stamp), "gone_to": .text(into)])
            try turn.did(into, .merge, "合并「\(name)」")
        }
        try turn.recheck(page: into)
        try turn.bump(topic: into)
    }

    /// 用户说这几页不是同一样：以后不再提
    func apart(_ change: Change) throws {
        let ids = try (change.ids ?? []).map { try turn.node($0, [.topic], "主题").id }
        guard Set(ids).count > 1 else { throw Rejection(status: 400, message: "没说哪两页不是同一样") }
        for id in ids {
            guard let row = try turn.row(.nodes, id) else { continue }
            let known = KnowledgeTurn.apart(row), others = ids.filter { $0 != id && !known.contains($0) }
            let mine = KnowledgeTable.mine(row["mine"]?.text).merging([KnowledgeTurn.apart: (known + others).joined(separator: " ")]) { $1 }
            try turn.update(.nodes, id, ["mine": KnowledgeTable.json(mine).map(SQLite.Value.text) ?? .null])
        }
    }

    /// 几面分出去成一个新主题；没说放哪就放在原来那个旁边
    func divide(_ change: Change) throws -> String {
        let facets = try (change.ids ?? []).map { try turn.node($0, [.facet], "这一面") }, name = try named(change.name)
        guard let from = facets.first?.row["parent"]?.text, facets.allSatisfy({ $0.row["parent"]?.text == from }) else {
            throw Rejection(status: 400, message: facets.isEmpty ? "没说把哪几面分出去" : "一次只能拆分同一个主题里的内容")
        }
        let beside = try turn.row(.nodes, from)?["parent"]?.text
        // 原来那个还没上树的，分出来的也先不上
        let above = try change.to == nil && beside == nil ? nil : turn.node(change.to ?? beside, [.trunk, .branch, .twig, .topic], "要放的地方").id
        guard try turn.child(of: above, .topic, named: name) == nil else { throw Rejection(status: 409, message: "这里已有主题「\(name)」，可以直接移动过去") }
        let id = try turn.grow(.topic, under: above, name: name)
        for facet in facets { try carry(facet.id, facet.row, to: id) }
        try turn.recheck(page: from)
        try turn.recheck(page: id)
        let names = facets.map { "「\(KnowledgeTurn.name($0.row))」" }.joined()
        try turn.did(id, .divide, "由「\(turn.name(of: from))」拆分而来")
        try turn.did(from, .divide, "\(names)拆分为「\(name)」")
        try turn.sweep(topic: from, into: id)
        try turn.bump(topic: from)
        return id
    }

    // MARK: - 拿掉

    func remove(_ change: Change) throws {
        let id = try needed(change.id, "拿掉哪一个")
        switch KnowledgeID.kind(of: id) {
        case .paragraph?:
            let row = try paragraph(id)
            try turn.update(.paragraphs, id, ["gone_at": .text(turn.stamp), "mine": placed(row)])
            try touched(paragraph: row, .remove, "删除")
        case .claim?:
            let claim = try turn.claim(id), place = try place(of: id, on: change.page), topic = try turn.topic(ofFacet: place.facet)
            try turn.stale(citing: id, onPageOf: place.facet)
            try drop(place)
            try turn.bump(facet: place.facet)
            try turn.sweep(facet: place.facet)
            if let topic { try turn.did(topic, .remove, "删除\(KnowledgeTurn.brief(KnowledgeTurn.shown(claim.row)))") }
        case .facet?:
            let facet = try turn.node(id, [.facet], "这一面")
            try drop(facet: facet.id)
            guard let topic = facet.row["parent"]?.text else { return }
            try turn.recheck(page: topic)
            try turn.did(topic, .remove, "删除「\(KnowledgeTurn.name(facet.row))」")
            try turn.bump(topic: topic)
        case .node?: try drop(node: id)
        case .entry?:
            let row = try entry(id)
            try drop(entry: id, row)
        case .saying?:
            let said = try turn.saying(id)
            guard ["pending", "waiting"].contains(said.row["state"]?.text) else { throw Rejection(status: 409, message: "这一项已经不在待归类中") }
            try turn.move(id, to: "skipped")
        case .waiting?: try drop(waiting: id)
        case .direction?:
            guard try turn.row(.directions, id) != nil else { throw Rejection(status: 404, message: "找不到这个拆解方向，可能已被删除") }
            try drop(entriesOf: id)
            try turn.delete(.directions, key: [id])
        default: throw Rejection(status: 400, message: "这一项不能删除：\(id)")
        }
    }

    /// 一个主题的「相关资源」里不要这一条
    func hide(_ change: Change) throws {
        let id = try needed(change.id, "移除哪一个"), row = try entry(id)
        let topic = try turn.node(try needed(change.to, "从哪个主题移除"), [.topic], "主题").id
        guard try turn.row(.dropped, topic, id) == nil else { return }
        try turn.insert(.dropped, ["topic": .text(topic), "entry": .text(id), "at": .text(turn.stamp)])
        try turn.did(topic, .remove, "从「相关资源」移除\(KnowledgeTurn.brief(KnowledgeTurn.shown(row, "title")))")
    }

    /// 一句说法从一页上拿掉。别的页上还有的，只拿掉这一处；没有了的，这条说法不要了，撑着它的几句也不再归
    private func drop(_ place: KnowledgeTurn.Place) throws {
        guard try turn.places(of: place.claim).count == 1 else { return try turn.lift(place) }
        guard let row = try turn.row(.claims, place.claim) else { return }
        try turn.update(.claims, place.claim, ["gone_at": .text(turn.stamp), "mine": placed(row)])
        for found in try database.rows("SELECT saying FROM kb_sources WHERE claim = ? AND saying IS NOT NULL ORDER BY position, id", [.text(place.claim)]) {
            if let saying = found[0].text { try turn.move(saying, to: "skipped") }
        }
    }

    private func drop(facet id: String) throws {
        for found in try database.rows("""
            SELECT c.id FROM kb_places p JOIN kb_claims c ON c.id = p.claim AND c.gone_at IS NULL
            WHERE p.facet = ? AND p.gone_at IS NULL ORDER BY p.position, p.id
            """, [.text(id)]) {
            guard let claim = found[0].text else { continue }
            for place in try turn.places(of: claim) where place.facet == id { try drop(place) }
        }
        for found in try database.rows("SELECT id FROM kb_paragraphs WHERE facet = ? AND gone_at IS NULL", [.text(id)]) {
            if let paragraph = found[0].text { try turn.update(.paragraphs, paragraph, ["gone_at": .text(turn.stamp)]) }
        }
        try turn.update(.nodes, id, ["gone_at": .text(turn.stamp)])
    }

    /// 主题连它的一页一起拿掉；主干、分支要先空出来
    private func drop(node id: String) throws {
        let node = try turn.node(id, [.trunk, .branch, .twig, .topic], "这一处"), name = KnowledgeTurn.name(node.row)
        guard node.kind == .topic else {
            guard try turn.children(of: node.id).isEmpty else { throw Rejection(status: 409, message: "「\(name)」下面还有内容，请先移动或删除") }
            try turn.update(.nodes, node.id, ["gone_at": .text(turn.stamp), "mine": placed(node.row)])
            return
        }
        for facet in try turn.children(of: node.id, .facet) { try drop(facet: facet.id) }
        // 挂在它下面的几个主题，交给上一层
        for page in try turn.children(of: node.id, .topic) { try turn.hang(page.id, under: node.row["parent"]?.text) }
        for found in try database.rows("SELECT id FROM kb_paragraphs WHERE topic = ? AND gone_at IS NULL", [.text(node.id)]) {
            if let paragraph = found[0].text { try turn.update(.paragraphs, paragraph, ["gone_at": .text(turn.stamp)]) }
        }
        try turn.update(.nodes, node.id, ["gone_at": .text(turn.stamp), "mine": placed(node.row)])
        try turn.did(node.id, .remove, "删除主题")
    }

    /// 条目移出知识库：树上的话留着，撑着它的那一处写「已移出知识库」；还没归的几句先不归
    private func drop(entry id: String, _ row: KnowledgeTable.Row) throws {
        try turn.update(.entries, id, ["removed_at": .text(turn.stamp)])
        for found in try database.rows("SELECT id FROM kb_sayings WHERE entry = ? AND state = 'waiting'", [.text(id)]) {
            if let saying = found[0].text { try turn.move(saying, to: "pending") }
        }
        try turn.regroup(id)
        for found in try database.rows("""
            SELECT DISTINCT f.parent FROM kb_sayings s JOIN kb_sources o ON o.saying = s.id JOIN kb_claims c ON c.id = o.claim AND c.gone_at IS NULL
              JOIN kb_places p ON p.claim = c.id AND p.gone_at IS NULL JOIN kb_nodes f ON f.id = p.facet WHERE s.entry = ? AND s.state = 'settled'
            """, [.text(id)]) {
            if let topic = found[0].text { try turn.did(topic, .remove, "\(KnowledgeTurn.brief(KnowledgeTurn.shown(row, "title")))移出知识库") }
        }
    }

    /// 删整个方向时它的条目一起移出：做的事和一份一份 drop(entry:) 一样，只是整批查、整批写
    private func drop(entriesOf direction: String) throws {
        let one = [SQLite.Value.text(direction)], from = "FROM kb_entries e JOIN kb_sayings s ON s.entry = e.id"
        let live = "e.direction = ? AND e.removed_at IS NULL"
        let waiting = try database.rows("SELECT e.id, s.id \(from) WHERE \(live) AND s.state = 'waiting' ORDER BY s.position", one)
        let settled = try database.rows("""
            SELECT DISTINCT e.id, f.parent \(from) JOIN kb_sources o ON o.saying = s.id JOIN kb_claims c ON c.id = o.claim AND c.gone_at IS NULL
              JOIN kb_places p ON p.claim = c.id AND p.gone_at IS NULL JOIN kb_nodes f ON f.id = p.facet WHERE \(live) AND s.state = 'settled'
            """, one)
        let cells = Dictionary(grouping: waiting) { $0[0].text ?? "" }, topics = Dictionary(grouping: settled) { $0[0].text ?? "" }
        for row in try turn.remove(entriesOf: direction) {
            guard let id = row["id"]?.text else { continue }
            for found in cells[id] ?? [] { if let saying = found[1].text { try turn.move(saying, to: "pending") } }
            for found in topics[id] ?? [] {
                if let topic = found[1].text { try turn.did(topic, .remove, "\(KnowledgeTurn.brief(KnowledgeTurn.shown(row, "title")))移出知识库") }
            }
        }
    }

    // MARK: - 待归类

    /// 一格不要了：里面几句不上树。想添的主干不添：等着它的几格留着，以后也不再提这个名字
    private func drop(waiting id: String) throws {
        let row = try cell(id)
        if row["kind"]?.text == "trunk" {
            try turn.update(.waiting, id, ["done_at": .text(turn.stamp), "declined": .integer(1)])
            for found in try database.rows("SELECT id FROM kb_waiting WHERE trunk = ? AND done_at IS NULL", [.text(id)]) {
                if let cell = found[0].text { try turn.update(.waiting, cell, ["trunk": .null]) }
            }
        } else {
            for saying in try turn.sayings(in: id) { try turn.move(saying, to: "skipped") }
        }
    }

    private func cell(_ id: String) throws -> KnowledgeTable.Row {
        guard let row = try turn.row(.waiting, id), row["done_at"] ?? .null == .null else { throw Rejection(status: 404, message: "这一项已经不在待归类中") }
        return row
    }

    /// 待归类里的一格（或者一句）放进树上：给的是一面就放进那一面，是主题就开一面，是分支就新建一个主题（写了 name 用它起名）。都由用户放的，AI 不再挪
    func place(_ change: Change) throws -> String? {
        let id = try needed(change.id, "放哪一格"), to = try turn.node(try needed(change.to, "放到哪"), Set(Level.allCases), "要放的地方")
        let said: [String], name: String
        if KnowledgeID.kind(of: id) == .saying {
            // 还在树上的，种的时候会拦（KnowledgeTurn.hold）；树上那句删掉了的放得回去
            let one = try turn.saying(id)
            said = [id]
            name = try one.row["waiting"]?.text.flatMap { try turn.row(.waiting, $0)?["name"]?.text } ?? ""
        } else {
            let row = try cell(id)
            guard row["kind"]?.text == "claims" else { throw Rejection(status: 400, message: "新主干需要先确认，不能移动到别处") }
            (said, name) = (try turn.sayings(in: id), row["name"]?.text ?? "")
        }
        var made: String?
        let facet: String, topic: String
        switch to.kind {
        case .facet: (facet, topic) = (to.id, to.row["parent"]?.text ?? "")
        case .topic: (facet, topic) = (try self.facet(in: to.id, named: name.isEmpty ? StudyDraft.basics : name), to.id)
        case .trunk, .branch, .twig:
            var name = try change.name == nil ? name : named(change.name)
            if name.isEmpty { name = KnowledgeStore.title(KnowledgeTurn.shown(try turn.saying(said[0]).row)) }
            topic = try turn.child(of: to.id, .topic, named: name) ?? turn.grow(.topic, under: to.id, name: name)
            facet = try self.facet(in: topic, named: "概况")
            made = topic
        }
        for saying in said { _ = try turn.plant(saying, in: facet) }
        try turn.stale(facet: facet)
        try turn.bump(facet: facet)
        try made == nil ? turn.did(topic, .add, "补充「\(turn.name(of: facet))」") : turn.did(topic, .newTopic, "新建主题")
        return made
    }

    /// 想添的主干点头：添上这根主干，等着它的几格放回去重新归
    func accept(_ change: Change) throws -> String {
        let id = try needed(change.id, "哪一根主干"), row = try cell(id)
        guard row["kind"]?.text == "trunk" else { throw Rejection(status: 400, message: "这一项不是待确认的主干") }
        let name = try named(change.name ?? row["name"]?.text), takes = change.takes ?? row["takes"]?.text, excludes = change.excludes ?? row["excludes"]?.text
        let trunk = try turn.child(of: nil, .trunk, named: name) ?? turn.grow(.trunk, under: nil, name: name, takes: takes, excludes: excludes)
        for found in try database.rows("SELECT id FROM kb_waiting WHERE trunk = ? AND done_at IS NULL ORDER BY added_at, id", [.text(id)]) {
            guard let cell = found[0].text else { continue }
            for saying in try turn.sayings(in: cell) { try turn.move(saying, to: "pending") }
        }
        // 几格都放空了，这根自己就收了；一格都没有的也收掉
        try turn.close(ifEmpty: id)
        return trunk
    }
}
