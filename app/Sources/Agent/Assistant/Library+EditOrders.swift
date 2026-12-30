import Foundation
import Shared

// 照助手的单子改（助手第 07 张，docs/adr/0028）：认出是哪几条、哪一类，走用户自己点的时候那几步，改以前的样子记进这一句的那一批。
// 回给助手的一段话写着改了哪几处、哪几条没动为什么。标了「不给其他 AI 看」的当没有。
extension Library {
    typealias Filter = AssistantOrder.Filter

    /// 谁叫它改的：聊天里的哪一句、哪个模型
    struct EditBy: Sendable {
        let line: Int64, model: String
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

    private func unknown(_ name: String, _ names: CategoryNames) -> Rejection {
        .badRequest("没有「\(name)」这个分类。现有的：\n" + ([nil] + CategoryAPI.own).compactMap { source in
            names.all.contains { $0.source == source } ? "\(CategoryNames.title(source))：\n\(names.listed(in: source))" : nil
        }.joined(separator: "\n") + "\n要新建的，先写一样 {\"category\":\"名字\",\"new\":true}")
    }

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
        guard !ids.isEmpty else { return "一条都没改：" + (missing.isEmpty ? "照这个条件，一条都没有" : "没有 \(missing.joined(separator: "、"))") }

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

        var touched = Touched(), done: [EditRow] = []
        let batch = try database.together {
            let batch = try editing(by, Self.title(of: one))
            for id in ids {
                let source = try database.categories.set(of: id)
                var edits: [Edit] = []
                if !one.into.isEmpty || !one.out.isEmpty {
                    let to = into[source] ?? [], homes = try database.categories.homes(of: id).keys
                    let from = everywhere ? homes.filter { !to.contains($0) } : one.out.compactMap { names.find($0, in: source) }.filter { !to.contains($0) }
                    let refiled = try database.categories.refile(id, out: from, into: to, by: nil, at: now())
                    if !refiled.isEmpty { edits.append(.filed(refiled)) }
                }
                if let star = one.star, try !database.marks.mark(.init(ids: [id], starred: star)).isEmpty { edits.append(.starred(star)) }
                if let read = one.read, try !database.marks.mark(.init(ids: [id], read: read)).isEmpty { edits.append(.read(read)) }
                for (reason, add) in reasons {
                    if let step = try database.reasons.mark(.init(id: id, reason: reason.id, add: add), at: now()), let edit = Edit.reason(step, reason.name) {
                        edits.append(edit)
                    }
                }
                if let trash = one.trash, let moved = try database.trash.move([id], to: trash ? .trash : .here, at: now()).first,
                   let state = try database.trash.state(id) {
                    edits.append(.stowed(from: .init(moved.before), to: .init(state)))
                    touched.stowed = true
                }
                for edit in edits { done.append(try noted(edit, id, one.why, batch)) }
                if !edits.isEmpty { touched.items.insert(id) }
            }
            try database.edits.clear(batch)
            return batch
        }
        tell(touched)
        var said = [done.isEmpty ? "一处都没改：本来就是这样的" : try told(done, batch)]
        let left = ids.count - touched.items.count
        if !done.isEmpty, left > 0 { said.append("另外 \(left) 条本来就是这样的，没动。") }
        if !missing.isEmpty { said.append("没有这几条：\(missing.joined(separator: "、"))") }
        for (source, names) in lost { said.append("\(CategoryNames.title(source))里没有「\(names.joined(separator: "」「"))」，那几条没放进去。") }
        return said.joined(separator: "\n")
    }

    /// 点名的几条；报告写它用到的那几条。没有的、不给看的另外回
    private func named(_ keys: [String], trashed: Bool) throws -> (ids: [Int64], missing: [String]) {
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

    private func edit(_ name: String, _ source: String?, _ work: AssistantOrder.Shelf.Work, _ touched: inout Touched) throws -> Edit? {
        let shelves = database.categories, names = CategoryNames(try shelves.all())
        func known(_ name: String) throws -> Int64 {
            guard let id = names.find(name, in: source) else { throw unknown(name, names) }
            return id
        }
        if case .make(let under, let note) = work {
            if let id = names.find(name, in: source) { throw Rejection.badRequest("已经有「\(names.path(id))」这个分类了，直接用它") }
            // 「户外 › 露营」这样写的，前面那一截就是大类
            let parts = name.split(separator: /\s*[›>]\s*/).map(String.init), up = try (under ?? (parts.count > 1 ? parts[0] : nil)).map(known)
            let made = try shelves.create(parts.last ?? name, under: up, in: source, at: now())
            if let note { _ = try shelves.setNote(made.id, to: String(note.prefix(CategoryAPI.maxNote))) }
            return .made(try shelves.place(made.id), nil)
        }
        let id = try known(name), place = try shelves.place(id), one = try shelves.one(id)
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
        case .move(let under): return try shelves.moving(id, under: under.isEmpty ? nil : try known(under)).map(Edit.moved)
        case .merge(let other):
            let merged = try shelves.merge(id, into: try known(other), at: now())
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

    func edit(_ one: AssistantOrder.Undo) throws -> String {
        let name = "b\(one.batch)"
        guard try database.edits.batch(one.batch) != nil else { throw Rejection.badRequest("没有 \(name) 这一批改动") }
        let rows = Self.counted(try database.edits.rows(of: one.batch))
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
        let asked = EditAPI.Asked(batch: one.batch, rows: picked), before = Set(rows.filter { $0.state == .done }.map(\.id))
        let done = try one.redo ? redoEdits(asked) : undoEdits(asked)
        let count = before.symmetricDifference(done.batch.rows.filter { $0.state == .done }.map(\.id)).count
        let kept = done.kept.isEmpty ? "" : "\n有 \(done.kept.count) 处后来又改过，没有动：\n" + (try told(rows.filter { done.kept.contains($0.id) }))
        return (count == 0 ? "一处都没有变" : one.redo ? "又照 \(name) 改了 \(count) 处" : "\(name) 撤回了 \(count) 处") + kept
    }

    // MARK: - 记

    /// 这一句的那一批：还没有就开一批。接着改别的，题目照头一样
    private func editing(_ by: EditBy, _ title: String) throws -> Int64 {
        if let open = try database.edits.batches(by: by.line).last(where: { $0.kind == .change }) {
            // 先新建了一类再放进去的：题目写放进去
            if open.title.hasPrefix("新建"), title.hasPrefix("放进") { try database.edits.rename(open.id, to: title) }
            return open.id
        }
        let batch = try database.edits.begin(.change, title, line: by.line, model: by.model, was: try filedNow(), at: now())
        try database.edits.end(batch, .done, at: now())
        return batch
    }

    private func noted(_ edit: Edit, _ item: Int64?, _ why: String?, _ batch: Int64) throws -> EditRow {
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
