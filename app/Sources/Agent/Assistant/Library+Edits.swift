import Foundation
import Shared

// 助手改过的：撤、再改一次、拿不准的点一下放哪（助手第 07 张，docs/adr/0028）。先看现在是不是改完那时候的样子：
// 用户后来又动过的、那一类没有了的不动，写在 kept 里。不进 ⌘Z 那份记录（UndoLog）：那份只在内存里，只记最近几步。
extension Library {
    typealias EditRow = EditRecords.Row

    /// 改了哪些：做完一起告诉窗口
    struct Touched {
        var items: Set<Int64> = []
        var categories = false
        /// 进出过废纸篓
        var stowed = false
        /// 动过的提示词；其中题目、分类变了的，提示词.md 要重写。知识库改完它自己会说
        var prompts: Set<Int64> = [], rewritten: Set<Int64> = []
    }

    func tell(_ touched: Touched) {
        if !touched.items.isEmpty { changes.record(touched.items.sorted(), content: false) }
        if touched.categories { categoriesChanged() }
        if touched.stowed {
            // 放回来的有等着写介绍、整理提示词的，接着做
            [introBell, promptBell].forEach { $0.ring() }
            changes.recordPrompts([])
        }
        if !touched.prompts.isEmpty { promptsChanged(touched.prompts.sorted(), rewriting: touched.rewritten.sorted()) }
        changes.recordAssistant()
    }

    // MARK: - 撤、再改一次

    /// 只撤 rows 那几处，nil 是整批。倒着撤：先把收藏拿出来，再删新建的分类
    func undoEdits(_ asked: EditAPI.Asked) throws -> EditAPI.Done {
        try turn(asked, .done, .undone) { row, touched in
            guard let edit = row.edit, let back = try undoing(edit, row.item, &touched) else { return nil }
            return back
        } after: { rows, touched in
            // 新建的那一类空了：跟着撤掉
            var gone: [EditRow] = []
            for var row in rows.reversed() where row.state == .done {
                guard case .made? = row.edit, let edit = row.edit, let back = try undoing(edit, nil, &touched) else { continue }
                (row.edit, row.state) = (back, .undone)
                gone.append(row)
            }
            return gone
        }
    }

    func redoEdits(_ asked: EditAPI.Asked) throws -> EditAPI.Done {
        try turn(asked, .undone, .done) { row, touched in
            // 要放进去的那一类是这一批新建的、跟着撤掉了：先放回来
            if case .filed(let refiled)? = row.edit {
                for one in refiled.into where try database.categories.now(one.place) == nil {
                    guard var made = try database.edits.rows(of: row.batch).first(where: { $0.state == .undone && $0.edit?.isMaking(one.place) == true }),
                          let edit = made.edit, let back = try redoing(edit, nil, &touched) else { return nil }
                    (made.edit, made.state) = (back, .done)
                    try database.edits.set(made, at: now())
                }
            }
            guard let edit = row.edit else { return nil }
            return try redoing(edit, row.item, &touched)
        } after: { _, _ in [] }
    }

    /// 聊天里这一句改过的都撤掉；没改过收藏、分类的回 false
    func undoEdits(by line: Int64) throws -> Bool {
        let batches = try database.edits.batches(by: line), left = try database.edits.tallies(batches.map(\.id)).filter { $0.value.done > 0 }
        let redos = try database.edits.redos(by: line), standing = try redos.contains(where: stands)
        guard !batches.isEmpty || !redos.isEmpty else { return false }
        var undone = left.isEmpty && !standing
        if standing, try undoRedos(redos) { undone = true }
        for batch in batches.reversed() where left[batch.id] != nil {
            if try undoEdits(.init(batch: batch.id)).kept.count < left[batch.id]?.done ?? 0 { undone = true }
        }
        guard undone else { throw Rejection(status: 409, message: "这几处后来又改过，无法撤销") }
        return true
    }

    /// 聊天里这一句改过几处；有好几批的合着数，说的是最后那一批
    func edits(by line: Int64, open: String? = nil) throws -> EditAPI.Summary? {
        let batches = try database.edits.batches(by: line).map(settled), tallies = try database.edits.tallies(batches.map(\.id))
        // 照标注改的在他指着的那一批里：说的是那一批，只数这一句改的几处
        let redos = try database.edits.redos(by: line), spots = Dictionary(grouping: redos, by: \.change)
        let noted = try redos.first.flatMap { try batch(ofRow: $0.change) }
        guard let last = noted ?? batches.last(where: { tallies[$0.id] != nil || $0.state == .running }) else { return nil }
        let all = tallies.values, kept = try spots.values.filter { try $0.contains(where: stands) }.count
        return .init(id: last.id, kind: last.kind, title: last.title, state: last.state, beganAt: last.beganAt, done: all.reduce(kept) { $0 + $1.done },
                     undone: all.reduce(spots.count - kept) { $0 + $1.undone }, unsure: all.reduce(0) { $0 + $1.unsure },
                     at: try onlySpot(batches, spots.keys.sorted(), of: spots.count + all.reduce(0) { $0 + $1.done + $1.undone + $1.unsure },
                                      open: open))
    }

    private func turn(_ asked: EditAPI.Asked, _ from: EditRow.State, _ to: EditRow.State, _ one: (EditRow, inout Touched) throws -> Edit?,
                      after: ([EditRow], inout Touched) throws -> [EditRow]) throws -> EditAPI.Done {
        guard let batch = try batch(asked.batch) else { throw Rejection(status: 404, message: "找不到这一批改动") }
        // 每日检查边看边列，列上来的就能点
        guard batch.state != .running || batch.kind == .check else { throw Rejection(status: 409, message: "这一批还在整理，请先停止") }
        var touched = Touched(), kept: [Int64] = []
        try database.together {
            let all = try database.edits.rows(of: batch.id), picked = all.filter { $0.state == from && asked.rows?.contains($0.id) ?? !$0.declined }
            for var row in to == .undone ? picked.reversed() : picked {
                // 前面几处带着一起回来了的（新建的分类）
                guard try database.edits.row(row.id)?.state == from else { continue }
                guard let edit = try one(row, &touched) else {
                    kept.append(row.id)
                    continue
                }
                (row.edit, row.state) = (edit, to)
                // 从拿不准里点的，撤了又是拿不准
                if to == .undone, !row.options.isEmpty { (row.edit, row.state) = (nil, .unsure) }
                try database.edits.set(row, at: now())
            }
            for row in try after(try database.edits.rows(of: batch.id), &touched) {
                try database.edits.set(row, at: now())
                kept.removeAll { $0 == row.id }
            }
        }
        tell(touched)
        return .init(batch: try editBatch(batch.id), kept: kept.sorted())
    }

    /// 退回改以前的；现在已经不是改完那时候的样子了回 nil，什么都不动。回来的照着能再改一次
    func undoing(_ edit: Edit, _ item: Int64?, _ touched: inout Touched) throws -> Edit? {
        try trying(&touched) { touched in
            let shelves = database.categories
            switch edit {
            case .filed(let refiled):
                guard let item, try shelves.undo(refiled, of: item) else { return nil }
                touched.items.insert(item)
            case .starred(let on), .read(let on):
                guard let item, try mark(item, edit, from: on, to: !on) else { return nil }
                touched.items.insert(item)
            case .stowed(let from, let to):
                guard let item, try stow(item, from: to, to: from) else { return nil }
                touched.items.insert(item)
                touched.stowed = true
            case .reason(let reason):
                guard let item, try has(reason, item) == reason.add else { return nil }
                touched.items.formUnion(try database.reasons.undo(.marked(item: item, reason: reason.id, at: reason.at, touched: reason.touched)))
            case .made(let place, _):
                guard let id = try shelves.now(place) else { return nil }
                let snapshot = try shelves.snapshot(id)
                guard snapshot.members.isEmpty, snapshot.lifted.isEmpty else { return nil }
                _ = try shelves.remove(id)
                touched.categories = true
                return .made(place, snapshot)
            case .renamed(let place, let to):
                guard let id = try shelves.now(place), try shelves.one(id).name == to else { return nil }
                _ = try shelves.rename(id, to: place.name)
                touched.categories = true
            case .noted(let place, let from, let to):
                guard let id = try shelves.now(place), try shelves.one(id).note == to else { return nil }
                _ = try shelves.setNote(id, to: from)
                touched.categories = true
            case .moved(let moved):
                guard try shelves.undo(moved) else { return nil }
                touched.categories = true
            case .merged(let merged):
                guard let back = try shelves.undo(merged) else { return nil }
                touched.items.formUnion(back)
                touched.categories = true
            case .removed(_, let snapshot):
                touched.items.formUnion(try shelves.restore(snapshot))
                touched.categories = true
            case .known(let known): guard try turning(known, back: true) else { return nil }
            case .prompted(let one): guard try turning(one, back: true, &touched) else { return nil }
            }
            return edit
        }
    }

    /// 撤了的再改一次；现在已经不是撤完那时候的样子了回 nil
    func redoing(_ edit: Edit, _ item: Int64?, _ touched: inout Touched) throws -> Edit? {
        try trying(&touched) { touched in
            let shelves = database.categories
            switch edit {
            case .filed(let refiled):
                guard let item else { return nil }
                let homes = try shelves.homes(of: item)
                let out = try refiled.out.map { try shelves.now($0.place) }, into = try refiled.into.map { try shelves.now($0.place) }
                guard out.allSatisfy({ $0.map { homes[$0] != nil } ?? false }), into.allSatisfy({ $0.map { homes[$0] == nil } ?? false }) else { return nil }
                touched.items.insert(item)
                return .filed(try shelves.refile(item, out: out.compactMap(\.self), into: into.compactMap(\.self), by: refiled.by, at: now()))
            case .starred(let on), .read(let on):
                guard let item, try mark(item, edit, from: !on, to: on) else { return nil }
                touched.items.insert(item)
            case .stowed(let from, let to):
                guard let item, try stow(item, from: from, to: to) else { return nil }
                touched.items.insert(item)
                touched.stowed = true
            case .reason(let reason):
                guard let item, try has(reason, item) == !reason.add,
                      let step = try database.reasons.mark(.init(id: item, reason: reason.id, add: reason.add), at: now()) else { return nil }
                touched.items.insert(item)
                return .reason(step, reason.name)
            case .made(let place, let snapshot):
                guard let snapshot else { return nil }
                _ = try shelves.restore(snapshot)
                touched.categories = true
                return .made(place, nil)
            case .renamed(let place, let to):
                guard let id = try shelves.now(place), try shelves.one(id).name == place.name else { return nil }
                _ = try shelves.rename(id, to: to)
                touched.categories = true
            case .noted(let place, let from, let to):
                guard let id = try shelves.now(place), try shelves.one(id).note == from else { return nil }
                _ = try shelves.setNote(id, to: to)
                touched.categories = true
            case .moved(let moved):
                guard let id = try shelves.now(moved.place), let to = try resolved(moved.to), let new = try shelves.moving(id, under: to) else { return nil }
                touched.categories = true
                return .moved(new)
            case .merged(let merged):
                guard let id = try edit.place.flatMap(shelves.now), let into = try shelves.now(merged.into) else { return nil }
                let new = try shelves.merge(id, into: into, at: now())
                touched.items.formUnion(new.snapshot.members.keys)
                touched.categories = true
                return .merged(new)
            case .removed(let place, let snapshot):
                guard let id = try shelves.now(place) else { return nil }
                let children = !snapshot.children.isEmpty, new = try shelves.snapshot(id, children: children)
                touched.items.formUnion(try shelves.remove(id, children: children))
                touched.categories = true
                return .removed(place, new)
            case .known(let known) where known.turn.isEmpty: return try afresh(known)
            case .known(let known): guard try turning(known, back: false) else { return nil }
            // 放进废纸篓的日子照现在的：过了期会自己清掉
            case .prompted(let one) where one.isTrashing:
                let one = PromptEdit(id: one.id, title: one.title, did: .trashed(from: nil, to: CoreDatabase.timestamp(now())), mine: one.mine)
                guard try turning(one, back: false, &touched) else { return nil }
                return .prompted(one)
            case .prompted(let one): guard try turning(one, back: false, &touched) else { return nil }
            }
            return edit
        }
    }

    /// 一处要么全成、要么不动：名字被别的分类用了这类改不成的，也算不动
    private func trying(_ touched: inout Touched, _ body: (inout Touched) throws -> Edit?) throws -> Edit? {
        var now = touched
        do {
            let edit = try database.together { try body(&now) }
            if edit != nil { touched = now }
            return edit
        } catch is ItemCategories.Problem { return nil } catch is ReasonRecords.Problem { return nil }
    }

    /// 外面一层 nil 是那个大类没有了，里面一层 nil 是最上层
    private func resolved(_ place: Edit.Place?) throws -> Int64?? {
        guard let place else { return .some(nil) }
        return try database.categories.now(place).map { .some($0) }
    }

    private func mark(_ item: Int64, _ edit: Edit, from: Bool, to: Bool) throws -> Bool {
        guard let state = try database.marks.states([item])[item] else { return false }
        if case .starred = edit {
            guard state.starred == from else { return false }
            _ = try database.marks.mark(.init(ids: [item], starred: to))
        } else {
            guard state.read == from else { return false }
            _ = try database.marks.mark(.init(ids: [item], read: to))
        }
        return true
    }

    private func stow(_ item: Int64, from: Edit.Stowed, to: Edit.Stowed) throws -> Bool {
        guard try database.trash.state(item) == from.state else { return false }
        return try !database.trash.restore([item: to.state]).isEmpty
    }

    /// 这一条记没记着这个原因；原因表里已经没有它了是 nil
    private func has(_ reason: Edit.Reason, _ item: Int64) throws -> Bool? {
        guard try database.reasons.all().contains(where: { $0.id == reason.id && $0.name == reason.name }) else { return nil }
        return try database.reasons.of([item])[item]?.contains(reason.id) ?? false
    }

    // MARK: - 拿不准的

    /// 用户点了放哪一类；又点一下、换一类也走这里
    func pickEdit(_ pick: EditAPI.Pick) throws -> EditAPI.Done {
        guard var row = try database.edits.row(pick.row), let item = row.item, !row.options.isEmpty || row.state == .unsure else {
            throw Rejection(status: 404, message: "找不到这一处")
        }
        guard try batch(row.batch)?.state != .running else { throw Rejection(status: 409, message: "这一批还在整理，请先停止") }
        var touched = Touched()
        let kept = try database.together {
            if let edit = row.edit, row.state == .done {
                guard try undoing(edit, item, &touched) != nil else { return true }
                (row.edit, row.state) = (nil, .unsure)
            }
            if let category = pick.category {
                let place = try database.categories.place(category)
                if !row.options.contains(where: { $0.id == place.id && $0.born == place.born }) { row.options.append(place) }
                let done = try database.categories.refile(item, out: [], into: [category], by: nil, at: now())
                guard !done.isEmpty else { return true }
                touched.items.insert(item)
                (row.edit, row.state) = (.filed(done), .done)
            }
            try database.edits.set(row, at: now())
            try database.edits.endRedos(of: row.id, at: now())
            return false
        }
        tell(touched)
        return .init(batch: try editBatch(row.batch), kept: kept ? [row.id] : [])
    }

    // MARK: - 给窗口的

    func batch(_ id: Int64) throws -> EditRecords.Batch? { try database.edits.batch(id).map(settled) }
    func batch(ofRow id: Int64) throws -> EditRecords.Batch? { try database.edits.row(id).flatMap { try batch($0.batch) } }

    /// 记着「正在做」、其实没人在做的，是上回做到一半 himind 关了：算停下了，照样能撤
    private func settled(_ batch: EditRecords.Batch) -> EditRecords.Batch {
        var batch = batch
        if batch.state == .running, sortingNow != batch.id, checkingNow != batch.id { batch.state = .stopped }
        return batch
    }

    func editBatches(_ most: Int) throws -> EditAPI.List {
        let (found, total) = try database.edits.recent(most, busy: [sortingNow, checkingNow].compactMap(\.self)), batches = found.map(settled)
        let tallies = try database.edits.tallies(batches.map(\.id)), said = try database.edits.said(batches)
        return .init(batches: batches.map { batch in
            let tally = tallies[batch.id] ?? (0, 0, 0)
            return .init(id: batch.id, kind: batch.kind, title: batch.title, said: said[batch.id], state: batch.state, beganAt: batch.beganAt,
                         done: tally.done, undone: tally.undone, unsure: tally.unsure)
        }, total: total)
    }

    func editBatch(_ id: Int64) throws -> EditAPI.Batch {
        guard let batch = try batch(id) else { throw Rejection(status: 404, message: "找不到这一批改动") }
        let counts = (batch.was?.counts ?? [:]).sorted { $0.key < $1.key }.map { EditAPI.Count(category: $0.key, count: $0.value) }
        var spots: [Edit.Place: Int64?] = [:]
        func shown(_ place: Edit.Place) throws -> EditAPI.Place {
            if spots[place] == nil { spots[place] = .some(try database.categories.now(place)) }
            return .init(id: spots[place] ?? nil, name: place.name, up: place.up)
        }
        let notes = try notesShown(in: id), isSheet = try id == database.edits.sheet()
        // 标了「不给其他 AI 看」是后来的事：改过的照样列着、照样撤
        let rows = try listed(batch).compactMap { row -> EditAPI.Row? in
            var one = EditAPI.Row(id: row.id, kind: .filed, state: .init(rawValue: row.state.rawValue) ?? .done, item: row.item, why: row.why,
                                  note: notes[row.id])
            if isSheet, row.state == .undone { one.state = row.declined ? .declined : .asked }
            one.options = try row.options.map(shown)
            one.place = try row.edit?.place.map(shown)
            switch row.edit {
            case nil: break
            case .filed(let refiled):
                (one.from, one.to) = (try refiled.out.map { try shown($0.place) }, try refiled.into.map { try shown($0.place) })
                if refiled.out.contains(where: { $0.by == nil }) { one.mine = true }
            case .starred(let on): (one.kind, one.on) = (.starred, on)
            case .read(let on): (one.kind, one.on) = (.read, on)
            case .stowed(_, let to): (one.kind, one.on) = (.trashed, to.at != nil)
            case .reason(let reason): (one.kind, one.on, one.text) = (.reason, reason.add, reason.name)
            case .made: one.kind = .made
            case .renamed(_, let to): (one.kind, one.text) = (.renamed, to)
            case .noted(_, _, let to): (one.kind, one.text) = (.noted, to)
            case .moved(let moved):
                one.kind = .moved
                (one.from, one.to) = (try moved.from.map { [try shown($0)] } ?? [], try moved.to.map { [try shown($0)] } ?? [])
            case .merged(let merged): (one.kind, one.to) = (.merged, [try shown(merged.into)])
            case .removed: one.kind = .removed
            case .known(let known): try show(known, in: &one)
            case .prompted(let edit): try show(edit, in: &one)
            }
            return one
        }
        return .init(id: batch.id, kind: batch.kind, title: batch.title, state: batch.state, problem: batch.problem, beganAt: batch.beganAt,
                     total: batch.total, seen: batch.seen, unsorted: batch.was?.unsorted ?? 0, counts: counts, looked: batch.was?.looked, rows: rows)
    }
}

extension Edit {
    static func reason(_ step: ReasonRecords.Step, _ name: String) -> Edit? {
        guard case .marked(_, let reason, let at, let touched) = step else { return nil }
        return .reason(.init(id: reason, name: name, add: at == nil, at: at, touched: touched))
    }

    /// 新建的就是记着的这一类
    func isMaking(_ place: Place) -> Bool {
        if case .made(let made, _) = self { made.born == place.born && made.name == place.name } else { false }
    }
}
