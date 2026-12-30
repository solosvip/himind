import Foundation
import Shared

/// 一处标注（助手第 07 张）：用户指着一批改动里的一处写的一句。title 给窗口看；spot 是说的那会儿那一处什么样，写成字给助手看
struct EditNote: Codable, Equatable, Sendable {
    let batch: Int64, row: Int64
    /// 哪条收藏；指着分类自己的没有
    let item: Int64?
    let title: String, spot: String
    let text: String

    /// 跟在他那句话后面的
    static func told(_ notes: [EditNote]) -> String {
        guard let batch = notes.first?.batch else { return "" }
        let list = notes.enumerated().map { "\($0 + 1). \($1.spot)。他写：「\($1.text)」" }.joined(separator: "\n")
        return "\n〔himind 附注：他在 b\(batch) 里标注了 \(notes.count) 处，每一处照他写的重做，别的都不动：\n\(list)〕"
    }
}

// 照标注重做（助手第 07 张，docs/adr/0028）：就地改在他指着的那一处上，不另开一批。先退回原来的样子，再照新的改：那一处说的一直是「原来 → 现在」，
// 撤一下回到最早。改以前什么样记在 assistant_redos，撤这一句时换回去。
extension Library {
    typealias EditRedo = EditRecords.Redo

    /// 要改成什么样的一样
    struct EditAsk {
        /// 哪一处是改同一样的：接着它改。没改过的（拿不准的）给 nil
        let same: (Edit?) -> Bool
        /// 本来就是这样的
        var already = false
        /// 照现在的样子改过去；没有要改的回 nil
        let apply: (inout Touched) throws -> Edit?
    }

    enum RedoResult {
        case done(EditRow)
        /// 本来就是这样的
        case same
        /// 他后来自己又动过，撤不回去
        case kept
    }

    // MARK: - 他标注的

    /// 窗口交来的几处标注：认出各是哪一处、现在什么样
    func heard(_ asked: [AssistantAPI.Note]) throws -> [EditNote] {
        guard !asked.isEmpty else { return [] }
        guard asked.count <= AssistantAPI.mostNotes, Set(asked.map(\.row)).count == asked.count else {
            throw Rejection.badRequest("一次最多标注 \(AssistantAPI.mostNotes) 处，一处只写一句")
        }
        let rows = try asked.map { one in
            guard let row = try database.edits.row(one.row) else { throw Rejection(status: 404, message: "找不到标注的这一处改动") }
            return row
        }
        guard let batch = try batch(rows[0].batch), rows.allSatisfy({ $0.batch == batch.id }) else {
            throw Rejection.badRequest("标注的几处要在同一批改动里")
        }
        guard batch.state != .running || batch.kind == .check else { throw Rejection(status: 409, message: "这一批还在整理，请先停止") }
        let nth = Self.nth(Self.counted(try listed(batch)))
        let items = Dictionary(uniqueKeysWithValues: try lookup(rows.compactMap(\.item)).map { ($0.id, $0) })
        return try zip(asked, rows).map { one, row in
            let text = one.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty, text.count <= AssistantAPI.longestNote else { throw Rejection.badRequest("一处标注要写 1～\(AssistantAPI.longestNote) 字") }
            if let item = row.item, try database.marks.states([item])[item]?.withheld != false {
                throw Rejection(status: 409, message: "标注的这一条已设为不给其他 AI 看，助手无法修改")
            }
            if try isWithheld(row.edit) { throw Rejection(status: 409, message: "标注的这一处来自设为不给其他 AI 看的收藏，助手无法修改") }
            let item = row.item.map { id in items[id].map { KnowledgeStore.title($0.lead) } ?? "" }
            let title = try item ?? row.edit?.place.map(called) ?? row.edit?.subject ?? ""
            return EditNote(batch: batch.id, row: row.id, item: row.item, title: title,
                            spot: "第 \(nth[row.id] ?? 0) 处，\(try told([row]).dropFirst(2))", text: text)
        }
    }

    /// 这一类现在叫什么；没有了的照记着的
    private func called(_ place: Edit.Place) throws -> String {
        try database.categories.now(place).map { try database.categories.one($0).name } ?? place.name
    }

    /// 他标注的几条各讲什么、现在有哪些分类：头一回就给它，多半一趟改得完
    func notesForReader(_ notes: [EditNote]) throws -> String {
        let items = Dictionary(uniqueKeysWithValues: try sortItems(notes.compactMap(\.item)).map { ($0.id, $0) })
        let names = CategoryNames(try database.categories.all())
        let blocks = notes.enumerated().compactMap { index, note in
            note.item.flatMap { items[$0] }.map { one in
                "【\(index + 1)】\(one.facts)｜现在在：\(one.homes.isEmpty ? "没分类" : one.homes.map(names.path).joined(separator: "、"))\n\(one.text)"
            }
        }
        let noted = blocks.isEmpty ? "" : "# 他标注的几条\n\(blocks.joined(separator: "\n\n"))\n\n"
        let edits = try notes.map { try database.edits.row($0.row)?.edit }
        func isPrompt(_ edit: Edit?) -> Bool { if case .prompted? = edit { true } else { false } }
        func isKnown(_ edit: Edit?) -> Bool { if case .known? = edit { true } else { false } }
        // 标注的是知识库、提示词的，用不着收藏的分类
        let shelves = try edits.allSatisfy { isPrompt($0) || isKnown($0) } ? [] : ["# 现有的分类\n" + listedCategories()]
        return noted + (shelves + (try edits.contains(where: isPrompt) ? ["# " + listedPromptCategories()] : [])).joined(separator: "\n\n")
    }

    /// 这几处标注里还没有照着改的
    func unmet(_ notes: [EditNote], by line: Int64) throws -> [EditNote] {
        let met = Set(try database.edits.redos(by: line).compactMap(\.noted))
        return notes.filter { !met.contains($0.row) }
    }

    /// 都照着改好了，聊天里答的那句
    func redone(_ notes: [EditNote], by line: Int64) throws -> String {
        let redos = try database.edits.redos(by: line)
        let said = try notes.map { note in
            let done = try redos.filter { $0.noted == note.row }.compactMap { try database.edits.row($0.change)?.outcome }.joined(separator: "；")
            return (note.item == nil ? "" : "《\(note.title)》：") + done
        }
        guard said.count > 1 else { return "已照标注改好。\(said.first ?? "")。" }
        return "已照标注改好 \(said.count) 处：\n" + said.enumerated().map { "\($0 + 1). \($1)" }.joined(separator: "\n")
    }

    /// 一批里照标注改过、现在还是那样的几处：他指着的那一处 → 他写的
    func notesShown(in batch: Int64) throws -> [Int64: String] {
        let redos = try database.edits.redos(of: batch)
        guard !redos.isEmpty else { return [:] }
        let states = Dictionary(uniqueKeysWithValues: try database.edits.rows(of: batch).map { ($0.id, $0.state) })
        let last = Dictionary(redos.map { ($0.change, $0) }) { $1 }
        return last.values.sorted { $0.id < $1.id }.reduce(into: [:]) { notes, redo in
            if let noted = redo.noted, states[redo.change] == redo.became { notes[noted] = redo.note }
        }
    }

    // MARK: - 照着改

    /// 接着他指着的那一处改；那一处改的是别的（标了星的，他说放进哪一类），或者他后来自己又动过，在同一批里新加一处
    func rework(_ note: EditNote, _ ask: EditAsk, _ item: Int64?, why: String?, by: EditBy, _ touched: inout Touched) throws -> RedoResult {
        guard !ask.already else { return .same }
        let rows = try database.edits.rows(of: note.batch)
        let found = rows.first { $0.id == note.row && ask.same($0.edit) } ?? rows.last { $0.item == item && $0.edit != nil && ask.same($0.edit) }
        if var row = found, let was = try stepped(back: row, &touched) {
            if let edit = try ask.apply(&touched) { (row.edit, row.why, row.state) = (edit, why, .done) } else {
                guard was.state == .done else { return .same }
                row.edit = was.edit
                row.withdraw()
            }
            try record(row, was, note, by)
            return .done(row)
        }
        guard let edit = try ask.apply(&touched) else { return .same }
        return .done(try added(edit, item, why: why, for: note, in: note.batch, by: by))
    }

    /// 他要的就是退回去，或者撤了的又要改回来
    func rework(_ note: EditNote, back row: EditRow, redo: Bool, by: EditBy, _ touched: inout Touched) throws -> RedoResult {
        guard row.state == (redo ? .undone : .done), let edit = row.edit else { return .same }
        var row = row, was = EditRedo.Was(edit: edit, why: row.why, state: row.state)
        if redo {
            guard let edit = try redoing(edit, row.item, &touched) else { return .kept }
            (row.edit, row.state) = (edit, .done)
        } else {
            guard let back = try stepped(back: row, &touched) else { return .kept }
            (was, row.edit) = (back, back.edit)
            row.withdraw()
        }
        try record(row, was, note, by)
        return .done(row)
    }

    /// 退回这一处原来的样子，回改以前记着的；改了的照它能再改一次。他后来自己又动过的退不回去，是 nil
    private func stepped(back row: EditRow, _ touched: inout Touched) throws -> EditRedo.Was? {
        guard row.state == .done, let edit = row.edit else { return .init(edit: row.edit, why: row.why, state: row.state) }
        return try undoing(edit, row.item, &touched).map { .init(edit: $0, why: row.why, state: .done) }
    }

    /// 整理时新建的分类，里面几条都照标注放到别处去了：空了的跟着撤掉。这一句里刚新建的、还没往里放的不算
    func swept(_ batch: Int64, by: EditBy, _ touched: inout Touched) throws -> [EditRow] {
        guard try database.edits.batch(batch)?.kind == .sort else { return [] }
        let fresh = Set(try database.edits.redos(by: by.line).map(\.change))
        return try database.edits.rows(of: batch).reversed().compactMap { row in
            guard case .made? = row.edit, row.state == .done, !fresh.contains(row.id), let was = try stepped(back: row, &touched) else { return nil }
            var row = row
            (row.edit, row.state) = (was.edit, .undone)
            try record(row, was, nil, by)
            return row
        }
    }

    /// 在他指着的那一批里新加一处；note 是 nil 的是跟着新建的分类
    func added(_ edit: Edit, _ item: Int64?, why: String?, for note: EditNote?, in batch: Int64, by: EditBy) throws -> EditRow {
        let id = try database.edits.add(edit, item: item, why: why, to: batch, at: now())
        try database.edits.add(EditRedo(id: 0, change: id, noted: note?.row, note: note?.text, was: nil, became: .done), line: by.line, at: now())
        return EditRow(id: id, batch: batch, item: item, edit: edit, why: why, state: .done)
    }

    private func record(_ row: EditRow, _ was: EditRedo.Was, _ note: EditNote?, _ by: EditBy) throws {
        try database.edits.set(row, at: now())
        try database.edits.add(EditRedo(id: 0, change: row.id, noted: note?.row, note: note?.text, was: was, became: row.state), line: by.line, at: now())
    }

    // MARK: - 撤这一句

    /// 现在还是照这一句改完的样子：没撤过，也没有再照别的标注改过
    func stands(_ redo: EditRedo) throws -> Bool {
        guard try !replaced(redo), let row = try database.edits.row(redo.change) else { return false }
        return !redo.over && row.state == redo.became
    }

    /// 后来又照别的标注改过
    func replaced(_ redo: EditRedo) throws -> Bool {
        guard let batch = try database.edits.row(redo.change)?.batch else { return false }
        return try database.edits.redos(of: batch).contains { $0.change == redo.change && $0.id > redo.id }
    }

    struct Unmoved: Error {}

    /// 换回照这一句改以前的样子；一处都没换成回 false
    func undoRedos(_ redos: [EditRedo]) throws -> Bool {
        var touched = Touched(), undone = false
        try database.together {
            for redo in redos.reversed() where try stands(redo) {
                guard var row = try database.edits.row(redo.change) else { continue }
                var now = touched
                do {
                    try database.together {
                        if row.state == .done {
                            guard let edit = row.edit, let back = try undoing(edit, row.item, &now) else { throw Unmoved() }
                            row.edit = back
                        }
                        if let was = redo.was {
                            (row.edit, row.why, row.state) = (was.edit, was.why, was.state)
                            if was.state == .done {
                                guard let edit = was.edit, let back = try redoing(edit, row.item, &now) else { throw Unmoved() }
                                row.edit = back
                            }
                        } else { row.state = .undone }
                        try database.edits.set(row, at: self.now())
                        try database.edits.endRedo(redo.id, at: self.now())
                    }
                    (touched, undone) = (now, true)
                } catch is Unmoved {}
            }
        }
        if undone { tell(touched) }
        return undone
    }
}

extension EditRecords.Row {
    /// 退回去了；从拿不准里点的，退回去又是拿不准
    mutating func withdraw() { if options.isEmpty { state = .undone } else { (edit, state) = (nil, .unsure) } }

    /// 照标注改完，这一处成了什么样
    var outcome: String? {
        guard state != .unsure, let edit else { return "拿出来了" }
        guard case .filed(let refiled) = edit else { return (state == .done ? "" : "撤回了：") + edit.said }
        func names(_ places: [ItemCategories.Place]) -> String { places.map { "「\($0.path)」" }.joined() }
        let out = names(refiled.out.map(\.place))
        guard state == .done else { return out.isEmpty ? "拿出来了，没有分类" : "放回了\(out)" }
        return refiled.into.isEmpty ? "从\(out)拿出来了" : "放进了\(names(refiled.into.map(\.place)))"
    }
}
