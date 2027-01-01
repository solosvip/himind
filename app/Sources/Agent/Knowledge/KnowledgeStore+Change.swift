import Foundation

/// 用户改一样东西：一个动作一回，回话里的 turn 拿去就能退。不在了、放错了层、名字空着的，整回不做，说清楚。
extension KnowledgeStore {
    func change(_ change: Knowledge.Change, at: Date) throws -> (reply: Knowledge.Changed, turn: KnowledgeTurn) {
        if change.op == .undo {
            guard let id = change.turn else { throw Rejection(status: 400, message: "没说退回哪一回") }
            let done = try undo(id, at: at)
            return (try reply(done.turn, kept: done.kept), done.turn)
        }
        var made: String?
        let turn = try turn(.user, at: at) { made = try KnowledgeEditing($0).run(change) }
        return (try reply(turn, made: made), turn)
    }

    private func reply(_ turn: KnowledgeTurn, made: String? = nil, kept: [String] = []) throws -> Knowledge.Changed {
        let nodes = turn.touched.filter { $0 != made && KnowledgeID.kind(of: $0) == .node }
        var topics: Set<String> = []
        for chunk in Self.chunks(nodes) {
            for row in try database.rows("SELECT id FROM kb_nodes WHERE kind = 'topic' AND id IN (\(Self.marks(chunk.count)))", chunk.map(SQLite.Value.text)) {
                if let id = row[0].text { topics.insert(id) }
            }
        }
        return .init(turn: turn.id, topics: nodes.filter(topics.contains), id: made, kept: kept.isEmpty ? nil : kept)
    }
}

/// 用户的一个动作怎么落到各行上。挪、并、分、拿掉在 KnowledgeEditing+Moves
final class KnowledgeEditing {
    typealias Change = Knowledge.Change
    typealias Level = Knowledge.Level

    let turn: KnowledgeTurn
    var database: SQLite { turn.database }

    init(_ turn: KnowledgeTurn) { self.turn = turn }

    /// 回新建的那个的号
    func run(_ change: Change) throws -> String? {
        let made = try act(change)
        // 树上多了一处、改了名、挪了地方：没地方放的几页，这下放得下的自己上去
        if Self.reshaping.contains(change.op) || (change.op == .edit && change.field == "name") { try turn.climb() }
        return made
    }

    private static let reshaping: Set<Change.Action> = [.create, .accept, .move, .merge, .divide, .remove]

    private func act(_ change: Change) throws -> String? {
        switch change.op {
        case .edit: try edit(change)
        case .reset: try reset(change)
        case .star: try star(change)
        case .status: try status(change)
        case .move: try move(change)
        case .merge: try merge(change)
        case .apart: try apart(change)
        case .divide: return try divide(change)
        case .create: return try create(change)
        case .order: try order(change)
        case .remove: try remove(change)
        // 一起整理时写的那份是页上的一段，移除就是删掉它
        case .hide where KnowledgeID.kind(of: change.id ?? "") == .paragraph: try remove(change)
        case .hide: try hide(change)
        case .forget: try forget(change)
        case .place: return try place(change)
        case .accept: return try accept(change)
        case .layout: try layOut(change)
        case .undo: break
        }
        return nil
    }

    // MARK: - 改一栏

    private func edit(_ change: Change) throws {
        let id = try needed(change.id, "改哪一个"), field = try needed(change.field, "改哪一栏")
        if id == DirectionFiles.words { return try editWords(field, change) }
        switch KnowledgeID.kind(of: id) {
        case .node?, .facet?: try editNode(id, field, try written(change, empty: field != "name"))
        case .claim? where field == "short": try editRow(id, change, try written(change))
        case .claim?: try editClaim(id, field, try written(change))
        case .paragraph?: try editParagraph(id, field, try written(change))
        case .entry?: try editEntry(id, field, try written(change, empty: field != "title"))
        case .direction?: try editDirection(id, field, change)
        default: throw Rejection(status: 400, message: "这一项不能修改：\(id)")
        }
    }

    private func editNode(_ id: String, _ field: String, _ text: String) throws {
        let there = try turn.node(id, Set(Level.allCases), "这一处")
        let fields: Set<String> = switch there.kind {
        case .topic: ["name", "line"]
        case .facet: ["name"]
        case .trunk, .branch, .twig: ["name", "takes", "excludes"]
        }
        guard fields.contains(field) else { throw Rejection(status: 400, message: "这一处没有「\(field)」这一栏") }
        let old = KnowledgeTurn.shown(there.row, field)
        guard old != text else { return }
        try turn.own(.nodes, there.id, field, text, written: there.row[field]?.text)
        switch there.kind {
        case .topic:
            try turn.bump(topic: there.id)
            try field == "name" ? turn.did(there.id, .rename, "「\(old)」改名为「\(text)」") : turn.did(there.id, .edit, "修改简介")
        case .facet:
            try turn.bump(facet: there.id)
            if let topic = there.row["parent"]?.text { try turn.did(topic, .rename, "「\(old)」改名为「\(text)」") }
        default: break
        }
    }

    static let marks: [Knowledge.Mark: String] = [.confirmed: "已证实", .single: "单一来源", .disputed: "有争议", .wrong: "有误", .opinion: "观点"]

    private func editClaim(_ id: String, _ field: String, _ text: String) throws {
        let there = try turn.claim(id), old = KnowledgeTurn.shown(there.row, field)
        guard old != text else { return }
        let said: String
        switch field {
        case "text":
            said = "修改一条说法"
            try unword(id)
        case "kind":
            guard Knowledge.Kind(rawValue: text) != nil else { throw Rejection(status: 400, message: "没有「\(text)」这个类别") }
            said = "\(KnowledgeTurn.brief(KnowledgeTurn.shown(there.row)))归类为「\(text)」"
        case "mark":
            guard let mark = Knowledge.Mark(rawValue: text), let name = Self.marks[mark] else { throw Rejection(status: 400, message: "没有「\(text)」这个标记") }
            said = "\(KnowledgeTurn.brief(KnowledgeTurn.shown(there.row)))标记为\(name)"
        default: throw Rejection(status: 400, message: "说法没有「\(field)」这一栏")
        }
        try turn.own(.claims, id, field, text, written: there.row[field]?.text)
        try field == "kind" ? touch(id) : settled(id)
        try turn.stale(citing: id)
        if field != "kind" { try turn.reconsider(id) }
        for place in try turn.places(of: id) {
            try turn.bump(facet: place.facet)
            if let topic = try turn.topic(ofFacet: place.facet) { try turn.did(topic, .edit, said) }
        }
    }

    private func editParagraph(_ id: String, _ field: String, _ text: String) throws {
        guard field == "text" else { throw Rejection(status: 400, message: "正文只能修改文字") }
        let row = try paragraph(id)
        guard KnowledgeTurn.shown(row) != text else { return }
        try turn.own(.paragraphs, id, "text", text, written: row["text"]?.text)
        try turn.update(.paragraphs, id, ["stale": .integer(0), "updated_at": .text(turn.stamp)])
        try turn.used(text, on: row["topic"]?.text)
        try touched(paragraph: row, .edit, "修改")
    }

    func paragraph(_ id: String) throws -> KnowledgeTable.Row {
        guard let row = try turn.row(.paragraphs, id), row["gone_at"] ?? .null == .null else { throw Rejection(status: 404, message: "找不到这一段，可能已被删除") }
        return row
    }

    func touched(paragraph row: KnowledgeTable.Row, _ what: Knowledge.Recent.Did, _ did: String) throws {
        guard let topic = row["topic"]?.text else { return }
        let facet = row["facet"]?.text, own = row["text"]?.text?.isEmpty ?? true
        if let facet { try turn.bump(facet: facet) } else { try turn.bump(topic: topic) }
        try turn.did(topic, what, own ? did + "自己写的一段" : did + "「\(try facet.map(turn.name(of:)) ?? "")」的正文")
    }

    private func editEntry(_ id: String, _ field: String, _ text: String) throws {
        let row = try entry(id)
        let key: String, written: String?
        if KnowledgeStore.entryFields.contains(field) { (key, written) = (field, row[field]?.text) } else {
            guard !text.contains(where: \.isNewline), text.count <= Knowledge.Field.limit else {
                throw Rejection(status: 400, message: "「\(field)」最多 \(Knowledge.Field.limit) 个字，不能换行")
            }
            (key, written) = (KnowledgeStore.column + field, KnowledgeStore.read([Knowledge.Field].self, row["fields"])?.first { $0.name == field }?.text)
        }
        try turn.own(.entries, id, key, text, written: written)
        try turn.update(.entries, id, ["updated_at": .text(turn.stamp)])
        try turn.regroup(id)
    }

    func entry(_ id: String) throws -> KnowledgeTable.Row {
        guard let row = try turn.row(.entries, id), row["removed_at"] ?? .null == .null else { throw Rejection(status: 404, message: "找不到这个条目，可能已被删除") }
        return row
    }

    private func editDirection(_ id: String, _ field: String, _ change: Change) throws {
        guard let row = try turn.row(.directions, id) else { throw Rejection(status: 404, message: "找不到这个拆解方向，可能已被删除") }
        var key = field
        let value: SQLite.Value
        switch field {
        case "on", "preset", "settles":
            guard let on = change.on else { throw Rejection(status: 400, message: "没说开还是关") }
            value = .integer(on ? 1 : 0)
        case "name", "body", "icon": value = .text(try written(change))
        case "use":
            value = .text(try written(change))
            guard Knowledge.Direction.Use(rawValue: value.text!) != nil else { throw Rejection(status: 400, message: "没有「\(value.text!)」这种用法") }
        case "when", "when_not", "group":
            let text = try written(change, empty: true)
            value = text.isEmpty && field != "when" ? .null : .text(text)
        default:
            key = DirectionFile.blank + field
            guard row[key] != nil else { throw Rejection(status: 400, message: "拆解方向没有「\(field)」这一栏") }
            let text = try written(change, empty: true)
            value = text.isEmpty ? .null : .text(text)
        }
        try turn.update(.directions, id, [key: value])
        if field == "group" { try turn.regroup(direction: id) }
    }

    /// 词表里的一张单子：写成「清单、教程、其他」；没有这张就新添一张
    private func editWords(_ name: String, _ change: Change) throws {
        guard !name.contains(where: { $0.isNewline || ":：>#".contains($0) }) else { throw Rejection(status: 400, message: "名称不能包含冒号") }
        let text = try written(change).components(separatedBy: CharacterSet(charactersIn: "、\n")).map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }.joined(separator: "、")
        try turn.update(.directions, DirectionFiles.words, [WordLists.list + name: .text(text)])
    }

    // MARK: - 换回 AI 写的、标星

    private func reset(_ change: Change) throws {
        var id = try needed(change.id, "换回哪一个")
        let field = try needed(change.field, "换回哪一栏"), table: KnowledgeTable, row: KnowledgeTable.Row
        var key = field
        switch KnowledgeID.kind(of: id) {
        case .node?, .facet?:
            let there = try turn.node(id, Set(Level.allCases), "这一处")
            (id, table, row) = (there.id, .nodes, there.row)
        case .claim?: (table, row) = (.claims, try turn.claim(id).row)
        case .paragraph?: (table, row) = (.paragraphs, try paragraph(id))
        case .entry?:
            (table, row) = (.entries, try entry(id))
            if !KnowledgeStore.entryFields.contains(field) { key = KnowledgeStore.column + field }
        case .direction?:
            guard field == "body", let builtIn = BuiltInDirections.all.first(where: { $0.id == id }) else { throw Self.neverWritten }
            try turn.update(.directions, id, ["body": .text(DirectionFile(text: builtIn.text, url: turn.directions.folder)?.body ?? "")])
            return
        default: throw Rejection(status: 400, message: "这一项不能恢复：\(id)")
        }
        guard KnowledgeTable.mine(row["mine"]?.text)[key] != nil else { return }
        let written = key == field ? row[field]?.text : KnowledgeStore.read([Knowledge.Field].self, row["fields"])?.first { $0.name == field }?.text
        guard let written, !written.isEmpty else { throw Self.neverWritten }
        try turn.disown(table, id, key)
        if table == .claims, key == "text" { try unword(id) }
        switch table {
        case .entries:
            try turn.update(.entries, id, ["updated_at": .text(turn.stamp)])
            try turn.regroup(id)
        case .claims:
            try turn.stale(citing: id)
            if field != "kind" { try turn.reconsider(id) }
            for place in try turn.places(of: id) {
                if let topic = try turn.topic(ofFacet: place.facet) { try turn.did(topic, .edit, "\(KnowledgeTurn.brief(written))恢复为 AI 写的内容") }
            }
        case .paragraphs:
            // 用户改着的时候说法可能又变过：那一段记成要重写
            let later = try database.rows("""
                SELECT 1 FROM kb_places p JOIN kb_claims c ON c.id = p.claim AND c.gone_at IS NULL
                WHERE p.facet = ? AND p.gone_at IS NULL AND c.updated_at > ? LIMIT 1
                """, [row["facet"] ?? .null, row["updated_at"] ?? .null])
            if !later.isEmpty { try turn.update(.paragraphs, id, ["stale": .integer(1)]) }
            if let topic = row["topic"]?.text {
                let of = try row["facet"]?.text.map { "「\(try turn.name(of: $0))」的" } ?? "一段"
                try turn.did(topic, .edit, of + "正文恢复为 AI 写的内容")
            }
        default:
            if row["kind"]?.text == Level.topic.rawValue { try turn.did(id, .edit, field == "name" ? "名称恢复为「\(written)」" : "简介恢复为 AI 写的内容") }
        }
    }

    private static let neverWritten = Rejection(status: 409, message: "没有可以恢复的 AI 内容")

    private func star(_ change: Change) throws {
        let id = try needed(change.id, "哪一个")
        guard let on = change.on else { throw Rejection(status: 400, message: "没说标上还是去掉") }
        switch KnowledgeID.kind(of: id) {
        case .node?: try turn.update(.nodes, try turn.node(id, [.topic], "主题").id, ["starred": .integer(on ? 1 : 0)])
        case .entry?:
            _ = try entry(id)
            try turn.update(.entries, id, ["starred": .integer(on ? 1 : 0)])
        default: throw Rejection(status: 400, message: "只有主题和条目能标星")
        }
    }

    /// 选题写没写过。标成哪一种就整个换成哪一种：网址只有已写的留着；还是原来那一种的，日子照第一次标的算
    private func status(_ change: Change) throws {
        let id = try needed(change.id, "哪一个")
        guard KnowledgeID.kind(of: id) == .entry else { throw Rejection(status: 400, message: "只有条目能标记写没写过") }
        guard let state = change.state else { throw Rejection(status: 400, message: "没说标记成什么") }
        let row = try entry(id), new = state == .unwritten ? nil : state.rawValue
        let at: SQLite.Value = new == nil ? .null : row["status"]?.text == new ? row["status_at"] ?? .null : .text(turn.stamp)
        let url = state == .written ? try published(change.url ?? "") : nil
        try turn.update(.entries, id, ["status": new.map(SQLite.Value.text) ?? .null, "status_at": at, "status_url": url.map(SQLite.Value.text) ?? .null])
    }

    /// 发出去的网址：贴的是一整段分享的话，认里面头一个；没写 https:// 的补上
    private func published(_ text: String) throws -> String? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let bare = text.wholeMatch(of: /[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}(:\d+)?([\/?#]\S*)?/) == nil ? nil : "https://" + text
        guard let link = (LinkText.links(in: text).first ?? bare).flatMap(WebLink.init), link.host.contains(".") else {
            throw Rejection(status: 400, message: "这不是一个网址")
        }
        return link.url
    }

    // MARK: - 新建、排先后

    private func create(_ change: Change) throws -> String {
        guard let kind = change.kind else { throw Rejection(status: 400, message: "没说新建什么") }
        switch kind {
        case .trunk: return try add(.trunk, under: nil, change)
        case .branch:
            let above = try turn.node(try needed(change.to, "放在哪"), [.trunk, .branch], "上一层")
            return try add(above.kind == .trunk ? .branch : .twig, under: above.id, change)
        case .topic:
            let id = try add(.topic, under: try turn.node(try needed(change.to, "放在哪"), [.trunk, .branch, .twig], "上一层").id, change)
            try turn.did(id, .newTopic, "新建主题")
            return id
        case .paragraph:
            let to = try turn.node(try needed(change.to, "加在哪个主题"), [.topic, .facet], "主题"), text = try written(change)
            guard let topic = to.kind == .topic ? to.id : to.row["parent"]?.text else { throw Rejection(status: 404, message: "找不到这个主题，可能已被删除") }
            let id = KnowledgeID.new(.paragraph)
            let last = try database.rows("SELECT COALESCE(MAX(position), -1) + 1 FROM kb_paragraphs WHERE topic = ?", [.text(topic)])[0][0]
            let row: KnowledgeTable.Row = ["id": .text(id), "topic": .text(topic), "facet": to.kind == .facet ? .text(to.id) : .null, "position": last,
                "text": .text(""),
                                           "mine": .text(KnowledgeTable.json(["text": text])!), "updated_at": .text(turn.stamp)]
            try turn.insert(.paragraphs, row)
            try turn.used(text, on: topic)
            try touched(paragraph: row, .add, "添加")
            return id
        case .direction:
            let id = KnowledgeID.new(.direction), name = try named(change.name)
            guard try !turn.directions.list().contains(where: { $0.name == name }) else { throw Rejection(status: 409, message: "已有名为「\(name)」的拆解方向") }
            try turn.insert(.directions, [
                "id": .text(id), "name": .text(name), "icon": .text("list"), "when": .text(change.when ?? ""), "use": .text((change.use ?? .read).rawValue),
                "on": .integer(1), "preset": .integer(0), "settles": .integer(0), "body": .text(try written(change)),
            ])
            return id
        }
    }

    private func add(_ kind: Level, under parent: String?, _ change: Change) throws -> String {
        let name = try named(change.name)
        guard try turn.child(of: parent, kind, named: name) == nil else { throw Rejection(status: 409, message: "这里已有「\(name)」") }
        let words = [change.takes, change.excludes].map { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.map { $0?.isEmpty == true ? nil : $0 }
        return try turn.grow(kind, under: parent, name: name, takes: words[0], excludes: words[1])
    }

    /// 只给了几个的，没给的照旧排在后面
    private func order(_ change: Change) throws {
        let ids = change.ids ?? []
        guard let first = ids.first, Set(ids).count == ids.count else { throw Rejection(status: 400, message: "没给新的先后") }
        switch KnowledgeID.kind(of: first) {
        case .direction?:
            let all = try turn.directions.list().compactMap(\.id)
            guard Set(ids).isSubset(of: all) else { throw Rejection(status: 409, message: "内容刚有变动，请重新排序") }
            for (index, id) in (ids + all.filter { !ids.contains($0) }).enumerated() { try turn.update(.directions, id, ["position": .integer(Int64(index))]) }
        case .node?, .facet?:
            let one = try turn.node(first, Set(Level.allCases), "这一处"), parent = one.row["parent"]?.text
            // 没上树的主题也没有上一层，不和几根主干一起排
            let all = try turn.children(of: parent, parent == nil ? one.kind : nil)
            guard Set(ids).isSubset(of: all.map(\.id)) else { throw Rejection(status: 409, message: "内容刚有变动，请重新排序") }
            for (index, id) in (ids + all.map(\.id).filter { !ids.contains($0) }).enumerated() {
                try turn.update(.nodes, id, ["position": .integer(Int64(index))])
            }
        case .paragraph?:
            let topic = try paragraph(first)["topic"] ?? .null
            let all = try database.rows("SELECT id FROM kb_paragraphs WHERE topic = ? AND gone_at IS NULL ORDER BY position, id", [topic]).compactMap {
                $0[0].text
            }
            guard Set(ids).isSubset(of: all) else { throw Rejection(status: 409, message: "只能在同一个主题内排序") }
            for (index, id) in (ids + all.filter { !ids.contains($0) }).enumerated() { try turn.update(.paragraphs, id, ["position": .integer(Int64(index))]) }
        default: throw Rejection(status: 400, message: "这一项不能排序")
        }
    }

    // MARK: - 小件

    func needed(_ value: String?, _ what: String) throws -> String {
        guard let value, !value.isEmpty else { throw Rejection(status: 400, message: "没说" + what) }
        return value
    }

    func written(_ change: Change, empty: Bool = false) throws -> String {
        guard let text = change.text?.trimmingCharacters(in: .whitespacesAndNewlines) else { throw Rejection(status: 400, message: "没说改成什么") }
        guard empty || !text.isEmpty else { throw Rejection(status: 400, message: "内容不能为空") }
        return text
    }

    func named(_ name: String?) throws -> String {
        let name = name?.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces) ?? ""
        guard !name.isEmpty else { throw Rejection(status: 400, message: "名称不能为空") }
        return name
    }
}
