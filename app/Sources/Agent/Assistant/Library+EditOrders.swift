import Foundation
import Shared

// 照助手的单子改（助手第 07 张，docs/adr/0028）：认出是哪几条、哪一类，走用户自己点的时候那几步，改以前的样子记进这一句的那一批。
// 回给助手的一段话写着改了哪几处、哪几条没动为什么。标了「不给其他 AI 看」的当没有。
extension Library {
    typealias Filter = AssistantOrder.Filter

    /// 谁叫它改的：聊天里的哪一句、哪个模型
    struct EditBy: Sendable {
        let line: Int64, model: String
        /// 他这一句怎么说的
        let said: String
        /// 他指着的几处；only 是没有另外写话：只动这几处
        var notes: [EditNote] = [], only = false
        /// 他正开着知识库的哪一页
        var topic: String?

        init(_ line: AssistantRecords.Line, _ model: String) {
            (self.line, self.model, said, notes, only) = (line.id, model, line.said, line.notes, !line.notes.isEmpty && line.said.isEmpty)
            topic = KnownSpot(line.place)?.topic
        }
    }

    // MARK: - 列

    /// 照条件挑的收藏，最近存的在前
    func picked(_ filter: Filter) throws -> [Int64] {
        var parts = ["withheld = 0", filter.trashed ? "trashed_at IS NOT NULL AND archived IS NULL" : "trashed_at IS NULL"], values: [SQLite.Value] = []
        if let name = filter.source {
            parts.append("source = ?")
            values.append(.text(try asked(source: name).id))
        }
        if filter.unsorted { parts.append(ItemPages.Scope.unsortedSQL) }
        if let name = filter.category {
            let names = CategoryNames(try database.categories.all())
            let ids = ([nil] + CategoryAPI.own).compactMap { names.find(name, in: $0) }
            guard !ids.isEmpty else { throw unknown(name, names) }
            parts.append("id IN (SELECT item_id FROM item_categories WHERE category_id IN "
                         + "(SELECT id FROM categories WHERE id IN (\(KnowledgeStore.marks(ids.count))) OR parent_id IN (\(KnowledgeStore.marks(ids.count)))))")
            values += (ids + ids).map { .integer($0) }
        }
        if let starred = filter.starred { parts.append("starred = \(starred ? 1 : 0)") }
        if let read = filter.read { parts.append("read_state = '\(read ? "read" : "unread")'") }
        for (day, sign, later) in [(filter.from, ">=", 0.0), (filter.to, "<", 86_400)] {
            guard let day else { continue }
            guard let date = try? Date(day, strategy: Date.ISO8601FormatStyle(timeZone: timeZone).year().month().day()) else {
                throw Rejection.badRequest("日期要写成 2026-11-03 这样")
            }
            parts.append("saved_at \(sign) ?")
            values.append(.text(CoreDatabase.timestamp(date.addingTimeInterval(later))))
        }
        return try database.ids(where: parts.joined(separator: " AND "), values)
    }

    func asked(source name: String) throws -> Source {
        guard let source = sources.first(where: { $0.folder.lowercased() == name.lowercased() || $0.id == name.lowercased() }) else {
            throw Rejection.badRequest("source 只能写：\(sources.map(\.folder).joined(separator: "、"))")
        }
        return source
    }

    func unknown(_ name: String, _ names: CategoryNames) -> Rejection {
        .badRequest("没有「\(name)」这个分类。现有的：\n" + ([nil] + CategoryAPI.own).compactMap { source in
            names.all.contains { $0.source == source } ? "\(CategoryNames.title(source))：\n\(names.listed(in: source))" : nil
        }.joined(separator: "\n") + "\n要新建的，先写一样 {\"category\":\"名字\",\"new\":true}")
    }

    /// 编号写错了：多半是照例子猜的
    static let findFirst = "编号不能猜：拿他说的那几个字 search，照结果里写的编号再改一次，别让他去找编号"

    /// 列收藏：最多写多少条
    static let mostListed = 60

    func listed(_ filter: Filter) throws -> (text: String, seen: [Int64]) {
        let ids = try picked(filter), some = Array(ids.prefix(Self.mostListed)), items = try lookup(some)
        guard !ids.isEmpty else { return ("一条都没有", []) }
        let names = CategoryNames(try database.categories.all()), homes = try database.categories.of(some)
        let lines = items.map { item in
            let place = homes[item.id].map { $0.map(names.path).joined(separator: "、") } ?? "没分类"
            return [Self.named(item), item.authorName, "存于 " + LocalTime.day(item.savedAt, timeZone), place, item.starred ? "标了星" : ""]
                .filter { !$0.isEmpty }.joined(separator: "｜")
        }
        return ("一共 \(ids.count) 条" + (ids.count > some.count ? "，先列最近存的 \(some.count) 条" : "") + "：\n" + lines.joined(separator: "\n"), some)
    }

    /// 有哪些分类、各几条（不连小类）
    func listedCategories() throws -> String {
        let names = CategoryNames(try database.categories.all()), was = try filedNow()
        let sets = ([nil] + CategoryAPI.own).filter { source in names.all.contains { $0.source == source } }
        return (sets.map { "\(CategoryNames.title($0))：\n\(names.listed(in: $0, counts: was.counts))" } + ["没分类的 \(was.unsorted) 条"]).joined(separator: "\n\n")
    }

    /// 现在还有几条没分类、每一类直接放着几条
    func filedNow(_ filter: Filter = .init()) throws -> EditRecords.Was {
        var unsorted = Filter(unsorted: true)
        (unsorted.source, unsorted.from, unsorted.to) = (filter.source, filter.from, filter.to)
        return .init(unsorted: try picked(unsorted).count, counts: try database.categories.counts())
    }

    /// 「编号《题目》」
    static func named(_ item: WindowAPI.Item) -> String { "\(item.source)/\(item.sourceId ?? "")《\(KnowledgeStore.title(item.lead))》" }

    // MARK: - 改收藏

    func edit(_ one: AssistantOrder.Change, by: EditBy) throws -> String {
        var missing: [String] = [], ids: [Int64] = []
        if let filter = one.filter { ids = try picked(filter) } else { (ids, missing) = try named(one.keys, trashed: one.trash == false) }
        guard !ids.isEmpty else { return "一条都没改：" + (missing.isEmpty ? "照这个条件，一条都没有" : "没有 \(missing.joined(separator: "、"))。\(Self.findFirst)") }

        let names = CategoryNames(try database.categories.all()), sets = try Dictionary(grouping: ids) { try database.categories.set(of: $0) }
        var into: [String?: [Int64]] = [:], lost: [String?: [String]] = [:]
        for source in sets.keys {
            for name in one.into {
                if let id = names.find(name, in: source) { into[source, default: []].append(id) } else { lost[source, default: []].append(name) }
            }
        }
        if !one.into.isEmpty, into.isEmpty { throw unknown(one.into[0], names) }
        let everywhere = ["全部", "所有", "*"].contains { one.out.contains($0) }
        if !everywhere, let name = one.out.first(where: { name in sets.keys.allSatisfy { names.find(name, in: $0) == nil } }) { throw unknown(name, names) }
        let reasons = try (one.reasons + one.unreasons).map { name in
            guard let reason = try database.reasons.all().first(where: { $0.name == name }) else {
                throw Rejection.badRequest("没有「\(name)」这个收藏原因。现有的：\(try database.reasons.all().map(\.name).joined(separator: "、"))")
            }
            return (reason, one.reasons.contains(name))
        }

        // 他标注了几处的，那几条接着原来那一处改；没写别的话，没标注的一条都不动
        let mine = ids.filter { id in by.notes.contains { $0.item == id } }, others = by.only ? [] : ids.filter { !mine.contains($0) }
        var touched = Touched(), done: [EditRow] = [], redone: [EditRow] = []
        let batch = try database.together {
            for id in mine {
                guard let note = by.notes.first(where: { $0.item == id }) else { continue }
                for ask in try asks(one, id, into: into, everywhere: everywhere, reasons) {
                    if case .done(let row) = try rework(note, ask, id, why: one.why, by: by, &touched) { redone.append(row) }
                }
            }
            if let note = by.notes.first { redone += try swept(note.batch, by: by, &touched) }
            guard !others.isEmpty else { return by.notes.first?.batch ?? 0 }
            let batch = try editing(by, Self.title(of: one))
            for id in others {
                let edits = try asks(one, id, into: into, everywhere: everywhere, reasons).compactMap { try $0.apply(&touched) }
                for edit in edits { done.append(try noted(edit, id, one.why, batch)) }
                if !edits.isEmpty { touched.items.insert(id) }
            }
            try database.edits.clear(batch)
            return batch
        }
        tell(touched)
        var said: [String] = []
        if let note = by.notes.first, !redone.isEmpty { said.append(try told(redone, note.batch)) }
        if !done.isEmpty { said.append(try told(done, batch)) }
        if said.isEmpty { said.append("一处都没改：本来就是这样的") }
        let left = others.count - Set(done.compactMap(\.item)).count
        if !done.isEmpty, left > 0 { said.append("另外 \(left) 条本来就是这样的，没动。") }
        if by.only, ids.count > mine.count { said.append("有 \(ids.count - mine.count) 条他没有标注，没有动。") }
        if !missing.isEmpty { said.append("没有这几条：\(missing.joined(separator: "、"))") }
        for (source, names) in lost { said.append("\(CategoryNames.title(source))里没有「\(names.joined(separator: "」「"))」，那几条没放进去。") }
        return said.joined(separator: "\n")
    }

    /// 这一条要改的几样
    private func asks(_ one: AssistantOrder.Change, _ id: Int64, into: [String?: [Int64]], everywhere: Bool,
                      _ reasons: [(ReasonAPI.Reason, Bool)]) throws -> [EditAsk] {
        var asks: [EditAsk] = []
        if !one.into.isEmpty || !one.out.isEmpty {
            let source = try database.categories.set(of: id), names = CategoryNames(try database.categories.all()), to = into[source] ?? []
            // 先放的在前
            let homes = try database.categories.homes(of: id).sorted { ($0.value, $0.key) < ($1.value, $1.key) }.map(\.key)
            let out = Set(everywhere ? homes : one.out.compactMap { names.find($0, in: source) })
            let wanted = homes.filter { !out.contains($0) && !to.contains($0) } + to
            asks.append(.init(same: { if case .filed? = $0 { true } else { $0 == nil } }, already: Set(wanted) == Set(homes)) { [self] _ in
                let was = try database.categories.homes(of: id).keys
                let out = was.filter { !wanted.contains($0) }, into = wanted.filter { !was.contains($0) }
                let done = try database.categories.refile(id, out: out, into: into, by: nil, at: now())
                return done.isEmpty ? nil : .filed(done)
            })
        }
        let state = try database.marks.states([id])[id]
        if let star = one.star {
            asks.append(.init(same: { if case .starred? = $0 { true } else { false } }, already: state?.starred == star) { [self] _ in
                try database.marks.mark(.init(ids: [id], starred: star)).isEmpty ? nil : .starred(star)
            })
        }
        if let read = one.read {
            asks.append(.init(same: { if case .read? = $0 { true } else { false } }, already: state?.read == read) { [self] _ in
                try database.marks.mark(.init(ids: [id], read: read)).isEmpty ? nil : .read(read)
            })
        }
        for (reason, add) in reasons {
            let has = try database.reasons.of([id])[id]?.contains(reason.id) ?? false
            asks.append(.init(same: { if case .reason(let one)? = $0 { one.id == reason.id } else { false } }, already: has == add) { [self] _ in
                try database.reasons.mark(.init(id: id, reason: reason.id, add: add), at: now()).flatMap { Edit.reason($0, reason.name) }
            })
        }
        if let trash = one.trash {
            asks.append(.init(same: { if case .stowed? = $0 { true } else { false } }, already: try database.trash.isTrashed(id) == trash) { [self] touched in
                guard let moved = try database.trash.move([id], to: trash ? .trash : .here, at: now()).first,
                      let state = try database.trash.state(id) else { return nil }
                touched.stowed = true
                return .stowed(from: .init(moved.before), to: .init(state))
            })
        }
        return asks
    }

    /// 点名的几条；报告写它用到的那几条。没有的、不给看的另外回
    func named(_ keys: [String], trashed: Bool) throws -> (ids: [Int64], missing: [String]) {
        var ids: [Int64] = [], missing: [String] = []
        for key in keys {
            let found: [Int64]
            if key.hasPrefix("r"), let id = Int64(key.dropFirst()), let row = try database.reports.row(id), !row.trashed {
                let used = Set(ReportText(row.body).keys)
                found = try row.sources.filter { $0.kind == .item && used.contains($0.key) }.compactMap { try editable($0.key, trashed: trashed) }
            } else {
                found = try editable(key, trashed: trashed).map { [$0] } ?? []
            }
            if found.isEmpty { missing.append(key) }
            ids += found.filter { !ids.contains($0) }
        }
        return (ids, missing)
    }

    private func editable(_ key: String, trashed: Bool) throws -> Int64? {
        let parts = key.split(separator: "/", maxSplits: 1).map(String.init)
        guard parts.count == 2, let id = try database.item(source: parts[0], sourceId: parts[1])?.id,
              try database.marks.states([id])[id]?.withheld == false, let state = try database.trash.state(id) else { return nil }
        return trashed || state.trashedAt == nil ? id : nil
    }

    // MARK: - 改分类

    func edit(_ one: AssistantOrder.Shelf, by: EditBy) throws -> String {
        let source = try one.source.flatMap { CategoryAPI.set(of: try asked(source: $0).id) }
        var touched = Touched(categories: true), done: [EditRow] = []
        let batch: Int64
        do {
            batch = try database.together {
                if let batch = try rework(one, in: source, by: by, &done, &touched) { return batch }
                let batch = try editing(by, Self.title(of: one))
                for work in one.work {
                    if let edit = try edit(one.name, source, work, &touched) { done.append(try noted(edit, nil, one.why, batch)) }
                }
                try database.edits.clear(batch)
                return batch
            }
        } catch let problem as ItemCategories.Problem { throw Rejection.badRequest(problem.message) }
        guard !done.isEmpty else { return "没有改：本来就是这样的" }
        tell(touched)
        return try told(done, batch)
    }

    /// 他指着的就是这一类：接着那一处改。只写了标注的，跟着新建的几类也记在那一批里。都不是的回 nil
    private func rework(_ one: AssistantOrder.Shelf, in source: String?, by: EditBy, _ done: inout [EditRow], _ touched: inout Touched) throws -> Int64? {
        let id = try CategoryNames(try database.categories.all()).find(one.name, in: source)
        if let id, let note = try by.notes.first(where: { try isAbout($0, id) }) {
            for work in one.work {
                let same = { [self] (edit: Edit?) in work.isLike(edit) && (edit?.place).flatMap { try? database.categories.now($0) } == id }
                let ask = EditAsk(same: same, already: try isAlready(id, work)) { [self] in try edit(id, source, work, &$0) }
                if case .done(let row) = try rework(note, ask, nil, why: one.why, by: by, &touched) { done.append(row) }
            }
            return note.batch
        }
        guard by.only, let batch = by.notes.first?.batch else { return nil }
        for work in one.work {
            if let edit = try edit(one.name, source, work, &touched) { done.append(try added(edit, nil, why: one.why, for: nil, in: batch, by: by)) }
        }
        return batch
    }

    /// 他指着的那一处说的是不是这一类
    private func isAbout(_ note: EditNote, _ category: Int64) throws -> Bool {
        guard note.item == nil, let place = try database.edits.row(note.row)?.edit?.place else { return false }
        return try database.categories.now(place) == category
    }

    private func isAlready(_ id: Int64, _ work: AssistantOrder.Shelf.Work) throws -> Bool {
        let one = try database.categories.one(id)
        return switch work {
        case .rename(let new): new == one.name
        case .note(let new): new == one.note ?? ""
        case .make, .move, .merge, .remove: false
        }
    }

    private func known(_ name: String, in source: String?) throws -> Int64 {
        let names = CategoryNames(try database.categories.all())
        guard let id = names.find(name, in: source) else { throw unknown(name, names) }
        return id
    }

    private func edit(_ name: String, _ source: String?, _ work: AssistantOrder.Shelf.Work, _ touched: inout Touched) throws -> Edit? {
        guard case .make(let under, let note) = work else { return try edit(try known(name, in: source), source, work, &touched) }
        let shelves = database.categories, names = CategoryNames(try shelves.all())
        if let id = names.find(name, in: source) { throw Rejection.badRequest("已经有「\(names.path(id))」这个分类了，直接用它") }
        // 「户外 › 露营」这样写的，前面那一截就是大类
        let parts = name.split(separator: /\s*[›>]\s*/).map(String.init), upper = under ?? (parts.count > 1 ? parts[0] : nil)
        let up = try upper.map { try known($0, in: source) }
        let made = try shelves.create(parts.last ?? name, under: up, in: source, at: now())
        if let note { _ = try shelves.setNote(made.id, to: String(note.prefix(CategoryAPI.maxNote))) }
        return .made(try shelves.place(made.id), nil)
    }

    private func edit(_ id: Int64, _ source: String?, _ work: AssistantOrder.Shelf.Work, _ touched: inout Touched) throws -> Edit? {
        let shelves = database.categories, place = try shelves.place(id), one = try shelves.one(id)
        switch work {
        case .make: return nil
        case .rename(let new):
            guard new != one.name else { return nil }
            return .renamed(place, to: try shelves.rename(id, to: new).name)
        case .note(let note):
            let new = note.isEmpty ? nil : String(note.prefix(CategoryAPI.maxNote))
            guard new != one.note else { return nil }
            _ = try shelves.setNote(id, to: new)
            return .noted(place, from: one.note, to: new)
        case .move(let under): return try shelves.moving(id, under: under.isEmpty ? nil : try known(under, in: source)).map(Edit.moved)
        case .merge(let other):
            let merged = try shelves.merge(id, into: try known(other, in: source), at: now())
            touched.items.formUnion(merged.snapshot.members.keys)
            for child in merged.snapshot.children { touched.items.formUnion(child.members.keys) }
            return .merged(merged)
        case .remove(let children):
            let snapshot = try shelves.snapshot(id, children: children)
            touched.items.formUnion(try shelves.remove(id, children: children))
            return .removed(place, snapshot)
        }
    }

    // MARK: - 撤哪一批

    func edit(_ one: AssistantOrder.Undo, by: EditBy? = nil) throws -> String {
        let name = "b\(one.batch)"
        guard let made = try database.edits.batch(one.batch) else { throw Rejection.badRequest("没有 \(name) 这一批改动") }
        let rows = try counted(in: one.batch)
        var picked: [Int64]?
        if !one.only.isEmpty {
            let ids = try one.only.flatMap { key -> [Int64] in
                if let nth = Int(key) { return rows.indices.contains(nth - 1) ? [rows[nth - 1].id] : [] }
                guard let item = try editable(key, trashed: true) else { return [] }
                return rows.filter { $0.item == item }.map(\.id)
            }
            guard !ids.isEmpty else { throw Rejection.badRequest("\(name) 里没有这几处。先 read \(name) 看它改了哪几处") }
            picked = ids
        }
        // 每日检查列的，他说不用改
        let isSheet = try !one.redo && one.batch == database.edits.sheet()
        let waiting = isSheet ? rows.filter { $0.state == .undone && picked?.contains($0.id) == true }.map(\.id) : []
        if !waiting.isEmpty { _ = try decline(.init(batch: one.batch, rows: waiting, on: true)) }
        if !waiting.isEmpty, waiting.count == picked?.count { return "记下了，这 \(waiting.count) 处不改，以后也不再列" }
        // 他标注了几处的：没写是哪几处就是那几处；没写别的话，没标注的不动
        let notes = (by?.notes ?? []).filter { $0.batch == one.batch }, before = Set(rows.filter { $0.state == .done }.map(\.id))
        var kept = Set(try unpicked(notes, picked, redo: one.redo, by)), others = picked
        if !notes.isEmpty { others = by?.only == true ? [] : (picked ?? []).filter { id in !notes.contains { $0.row == id } } }
        if others?.isEmpty != true {
            let asked = EditAPI.Asked(batch: one.batch, rows: others)
            kept.formUnion(try (one.redo ? redoEdits(asked) : undoEdits(asked)).kept)
            if one.redo, let by, made.line != by.line { try credit(rows, to: by) }
        }
        let count = before.symmetricDifference(try database.edits.rows(of: one.batch).filter { $0.state == .done }.map(\.id)).count
        var left = kept.isEmpty ? "" : "\n有 \(kept.count) 处后来又改过，没有动：\n" + (try told(rows.filter { kept.contains($0.id) }))
        let onSheet = try one.batch == database.edits.sheet(), title = onSheet ? "单子上" : "《\(made.title)》"
        if one.redo, onSheet, case let rest = try self.waiting(on: one.batch).count, rest > 0 { left += "\n单子上还有 \(rest) 处没有改" }
        return (count == 0 ? "一处都没有变" : one.redo ? "\(title)改好了 \(count) 处" : "\(title)撤回了 \(count) 处") + left
    }

    /// 照单子又改好的几处记在这一句名下：聊天里撤得回去。was 是改以前的几处
    private func credit(_ was: [EditRow], to by: EditBy) throws {
        let was = Dictionary(uniqueKeysWithValues: was.map { ($0.id, $0) }), noted = Set(try database.edits.redos(by: by.line).map(\.change))
        guard let batch = was.values.first?.batch else { return }
        // 新建的分类在放进去的前面，撤的时候倒着来
        for row in try database.edits.rows(of: batch) where row.state == .done && !noted.contains(row.id) {
            guard let old = was[row.id], old.state != .done else { continue }
            let before = EditRedo.Was(edit: old.edit, why: old.why, state: old.state)
            try database.edits.add(EditRedo(id: 0, change: row.id, noted: nil, note: nil, was: before, became: .done), line: by.line, at: now())
        }
    }

    /// 他标注的几处退回去，或者又改回来；回没退成的几处
    private func unpicked(_ notes: [EditNote], _ picked: [Int64]?, redo: Bool, _ by: EditBy?) throws -> [Int64] {
        guard let by, let first = notes.first else { return [] }
        // 没写是哪几处的：这一句里照着别的改好了的不算
        let met = Set(try database.edits.redos(by: by.line).compactMap(\.noted))
        var touched = Touched(), kept: [Int64] = []
        try database.together {
            for note in notes where picked?.contains(note.row) ?? !met.contains(note.row) {
                guard let row = try database.edits.row(note.row) else { continue }
                if case .kept = try rework(note, back: row, redo: redo, by: by, &touched) { kept.append(row.id) }
            }
            _ = try swept(first.batch, by: by, &touched)
        }
        tell(touched)
        return kept
    }

    // MARK: - 记

    /// 这一句的那一批：还没有就开一批。接着改别的，题目照头一样
    func editing(_ by: EditBy, _ title: String) throws -> Int64 {
        if let open = try database.edits.batches(by: by.line).last(where: { $0.kind == .change }) {
            // 先新建了一类再放进去的：题目写放进去
            if open.title.hasPrefix("新建"), title.hasPrefix("放进") { try database.edits.rename(open.id, to: title) }
            return open.id
        }
        let batch = try database.edits.begin(.change, title, line: by.line, model: by.model, was: try filedNow(), at: now())
        try database.edits.end(batch, .done, at: now())
        return batch
    }

    func noted(_ edit: Edit, _ item: Int64?, _ why: String?, _ batch: Int64) throws -> EditRow {
        let id = try database.edits.add(edit, item: item, why: why, to: batch, at: now())
        return EditRow(id: id, batch: batch, item: item, edit: edit, why: why, state: .done)
    }

    private static func title(of one: AssistantOrder.Change) -> String {
        if let to = one.into.first { return "放进「\(to)」" }
        if let from = one.out.first { return "从「\(from)」移出" }
        if let trash = one.trash { return trash ? "移到废纸篓" : "从废纸篓放回" }
        if let star = one.star { return star ? "标星" : "取消标星" }
        if let read = one.read { return read ? "标为已读" : "标为未读" }
        return "收藏原因"
    }

    private static func title(of one: AssistantOrder.Shelf) -> String {
        switch one.work[0] {
        case .make: "新建「\(one.name)」"
        case .rename(let new): "「\(one.name)」改名为「\(new)」"
        case .note: "「\(one.name)」的说明"
        case .move: "移动「\(one.name)」"
        case .merge(let other): "「\(one.name)」并入「\(other)」"
        case .remove: "删除「\(one.name)」"
        }
    }
}

private extension AssistantOrder.Shelf.Work {
    /// 改的是同一样
    func isLike(_ edit: Edit?) -> Bool {
        switch (self, edit) {
        case (.rename, .renamed?), (.note, .noted?), (.move, .moved?): true
        default: false
        }
    }
}
