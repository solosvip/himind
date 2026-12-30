import Foundation
import Shared

// 改的是知识库、提示词的那几处（助手第 08 张）：写给窗口看，和他指着那一处、开着那一句说话时认回来。
extension Library {
    func show(_ known: KnownEdit, in row: inout EditAPI.Row) throws {
        row.kind = switch known.did {
        case .worded, .passage: .worded
        case .marked: .marked
        case .shifted, .moved: .moved
        case .dropped, .removed: .removed
        case .renamed: .renamed
        case .lined: .noted
        case .merged: .merged
        case .starred, .unstarred: .starred
        case .made: .made
        }
        if row.kind == .starred { row.on = known.did == .starred }
        (row.was, row.text) = (known.from, known.to)
        if known.mine { row.mine = true }
        let at = try standing(known), isPassage = known.did == .passage
        row.known = .init(topic: at.topic, name: known.name, claim: at.claim, said: isPassage ? nil : known.said,
                          section: isPassage ? known.said : nil, passage: isPassage ? known.spot : nil)
        row.quote = try known.quote.map { .init(item: try assistantRefs([$0.from]).first, text: $0.text) }
    }

    func show(_ edit: PromptEdit, in row: inout EditAPI.Row) throws {
        let now = try promptNow(edit.id)
        row.prompt = .init(id: now == nil ? nil : edit.id, title: now?.title ?? edit.title)
        if edit.mine { row.mine = true }
        switch edit.did {
        case .titled(let from, let to): (row.kind, row.was, row.text) = (.renamed, from, to)
        case .moved(let from, let to): (row.kind, row.was, row.text) = (.moved, from.path, to.path)
        case .starred(_, let to): (row.kind, row.on) = (.starred, to != nil)
        case .trashed(_, let to): (row.kind, row.on) = (.trashed, to != nil)
        }
    }

    /// 这一处现在在哪一页：挪走了的跟过去，并了的跟到并进去的那一页，没有了的是空的
    private func standing(_ known: KnownEdit) throws -> (topic: String?, claim: String?) {
        guard let spot = known.spot, known.did != .passage else { return (try knowledge.home(known.topic), nil) }
        let pages = try knowledge.pages(of: spot)
        let page = [known.into, known.topic].compactMap(\.self).first(where: pages.contains) ?? pages.first
        return (try page ?? knowledge.home(known.topic), page == nil ? nil : spot)
    }

    /// 这一句一共只改了知识库里的一处：窗口直接去那儿。拿掉的、撤了的没地方可去
    func onlySpot(_ batches: [EditRecords.Batch], _ redone: [Int64], of total: Int) throws -> EditAPI.Spot? {
        guard total == 1, let row = try batches.flatMap({ try database.edits.rows(of: $0.id) }).first ?? redone.first.flatMap(database.edits.row),
              row.state == .done, case .known(let known)? = row.edit, known.did != .dropped, known.did != .removed else { return nil }
        let at = try standing(known)
        return at.topic.map { .init(topic: $0, claim: at.claim) }
    }

    // MARK: - 他指着的

    /// 点着的那一句写的是什么；不给看的、不在这一页上的是 nil
    func saying(_ claim: String, on topic: String) throws -> String? {
        guard let page = try knowledge.home(topic), let shown = try? knowledge.readerGate().topic(knowledge.topic(page)) else { return nil }
        return shown.claims.first { $0.id == claim }.map { KnownEdit.clip($0.short ?? $0.text, 200) }
    }

    /// 他标注的几处里，说的是哪一句说法的：第几处、在哪一页
    func notedSpots(_ notes: [EditNote]) throws -> [(nth: Int, spot: KnownSpot)] {
        try notes.enumerated().compactMap { index, note in
            guard case .known(let known)? = try database.edits.row(note.row)?.edit else { return nil }
            let at = try standing(known)
            return at.topic.map { (index + 1, KnownSpot(topic: $0, claim: at.claim)) }
        }
    }

    /// 这一处来自后来设为不给其他 AI 看的收藏
    func isWithheld(_ edit: Edit?) throws -> Bool {
        switch edit {
        case .known(let known)?:
            let gate = try knowledge.readerGate()
            return gate.hidden.contains(known.topic) || known.spot.map(gate.claims.contains) == true
        case .prompted(let one)?: return try promptNow(one.id)?.isWithheld == true
        default: return false
        }
    }
}

extension Edit {
    /// 说的是知识库的哪一页、哪条提示词
    var subject: String? {
        switch self {
        case .known(let known): known.name
        case .prompted(let one): one.title
        default: nil
        }
    }
}
