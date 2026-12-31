import Foundation
import Shared

// 照助手的单子改提示词（助手第 08 张）：题目、分类、标星、废纸篓。库里怎么改和用户自己点的是同一份（PromptRecords），改以前的样子记进这一句的那一批。
extension Library {
    func edit(_ one: AssistantOrder.Prompts, by: EditBy) throws -> String {
        let title = try one.title.map(Self.promptTitle)
        var asks: [SpotAsk] = [], names: [String] = []
        // 放回来的，本来就在废纸篓里
        let (ids, missing) = try promptsNamed(one.names, trashed: one.trash == false)
        for id in ids {
            guard let now = try promptNow(id) else { continue }
            names.append(now.title)
            func add(_ same: @escaping (PromptEdit.Did) -> Bool, already: Bool, _ apply: @escaping (PromptNow) throws -> PromptEdit?) {
                asks.append(.init(isAbout: { if case .prompted(let edit) = $0 { edit.id == id } else { false } },
                                  ask: .init(same: { if case .prompted(let edit)? = $0 { edit.id == id && same(edit.did) } else { false } },
                                             already: already) { [self] touched in
                    guard let now = try promptNow(id), let edit = try apply(now) else { return nil }
                    touched.touch(edit)
                    return .prompted(edit)
                }))
            }
            if let title {
                add({ if case .titled = $0 { true } else { false } }, already: now.title == title) { [self] now in
                    guard case .titled(_, let was, let mine)? = try database.prompts.retitle(id, title) else { return nil }
                    return .init(id: id, title: now.title, did: .titled(from: was, to: title), mine: mine)
                }
            }
            if let name = one.shelf {
                let to = try promptShelf(name, beside: now.shelf.kind)
                add({ if case .moved = $0 { true } else { false } }, already: now.shelf.id == to.id) { [self] now in
                    guard case .moved(_, _, let mine)? = try database.prompts.move(id, to: to.id) else { return nil }
                    return .init(id: id, title: now.title, did: .moved(from: now.shelf, to: to), mine: mine)
                }
            }
            if let star = one.star {
                add({ if case .starred = $0 { true } else { false } }, already: (now.starred != nil) == star) { [self] current in
                    guard try !database.prompts.mark([id], .starred, star, at: self.now()).isEmpty, let new = try promptNow(id) else { return nil }
                    return .init(id: id, title: current.title, did: .starred(from: current.starred, to: new.starred))
                }
            }
            if let trash = one.trash {
                add({ if case .trashed = $0 { true } else { false } }, already: (now.trashed != nil) == trash) { [self] current in
                    guard try !database.prompts.mark([id], .trashed, trash, at: self.now()).isEmpty, let new = try promptNow(id) else { return nil }
                    return .init(id: id, title: current.title, did: .trashed(from: current.trashed, to: new.trashed))
                }
            }
        }
        let lost = missing.joined(separator: "\n")
        guard !names.isEmpty else { return "一条都没改：" + lost }
        let said = try carry(asks, names.count > 1 ? "修改 \(names.count) 条提示词" : "修改提示词「\(names[0])」", why: one.why, by: by)
        return lost.isEmpty ? said : said + "\n" + lost
    }

    /// 点名的几条：写编号，或者题目里的几个字（只对得上一条才算）。没有的、不给看的、对得上好几条的，missing 里各写一句
    private func promptsNamed(_ names: [String], trashed: Bool) throws -> (ids: [Int64], missing: [String]) {
        var ids: [Int64] = [], missing: [String] = []
        for name in names {
            var found: [(id: Int64, title: String)] = []
            if let id = name.wholeMatch(of: /p?([0-9]+)/).flatMap({ Int64($0.output.1) }) {
                if let now = try promptNow(id), !now.isWithheld, trashed || now.trashed == nil { found = [(id, now.title)] }
            } else {
                found = try database.prompts.titled(name, trashed: trashed)
            }
            if found.count == 1 {
                if !ids.contains(found[0].id) { ids.append(found[0].id) }
            } else if found.isEmpty {
                missing.append("没有「\(name)」这条提示词。\(Self.findFirst)")
            } else {
                missing.append("题目里有「\(name)」的提示词有 \(found.count) 条，照编号写：" + found.prefix(10).map { "p\($0.id)《\($0.title)》" }.joined(separator: "、"))
            }
        }
        return (ids, missing)
    }

    /// 一条提示词现在的样子
    struct PromptNow {
        let title: String, shelf: PromptEdit.Shelf
        let isWithheld: Bool
        /// 哪天标的星、哪天放进废纸篓的
        let starred: String?, trashed: String?
    }

    func promptNow(_ id: Int64) throws -> PromptNow? {
        guard let row = try database.prompts.now(id), let shelf = try promptShelves().first(where: { $0.id == row.category }) else { return nil }
        return .init(title: row.title, shelf: shelf, isWithheld: row.isWithheld, starred: row.starred, trashed: row.trashed)
    }

    private static let kindNames: [(kind: PromptAPI.Kind, name: String)] = [(.image, "图片"), (.video, "视频"), (.web, "前端"), (.text, "文字")]

    func promptShelves() throws -> [PromptEdit.Shelf] {
        try database.prompts.categories().map { one in
            .init(kind: one.kind.rawValue, id: one.id, path: "\(Self.kindNames.first { $0.kind == one.kind }?.name ?? "") › \(one.name)")
        }
    }

    func hasPromptShelf(_ id: Int64) throws -> Bool { try promptShelves().contains { $0.id == id } }

    /// 「图片 › 风景」；只写了小类名的，先在它现在那一类里找
    func promptShelf(_ name: String, beside kind: String) throws -> PromptEdit.Shelf {
        let all = try promptShelves(), parts = name.split(separator: /\s*[›>]\s*/).map(String.init), last = parts.last ?? ""
        let found = all.filter { $0.path.hasSuffix(" › " + last) && (parts.count < 2 || $0.path == "\(parts[0]) › \(last)") }
        if let one = found.first(where: { $0.kind == kind }) ?? found.first { return one }
        throw Rejection.badRequest("提示词里没有「\(name)」这一类。现有的：\n" + (try listedPromptCategories()))
    }

    /// 提示词有哪几类
    func listedPromptCategories() throws -> String {
        let all = try database.prompts.categories()
        return "提示词的分类：\n" + Self.kindNames.map { kind in
            "- \(kind.name)：" + all.filter { $0.kind == kind.kind }.map(\.name).joined(separator: "、")
        }.joined(separator: "\n")
    }

    // MARK: - 退、再改一次

    /// 退回改以前的样子，back 是假的，退回去的再改一次。现在已经不是那时候的样子了什么都不动
    func turning(_ edit: PromptEdit, back: Bool, _ touched: inout Touched) throws -> Bool {
        guard let now = try promptNow(edit.id) else { return false }
        let prompts = database.prompts
        switch edit.did {
        case .titled(let from, let to):
            guard now.title == (back ? to : from) else { return false }
            if back { _ = try prompts.undo(.titled(edit.id, was: from, mine: edit.mine)) } else { _ = try prompts.retitle(edit.id, to) }
        case .moved(let from, let to):
            // 那一类已经删掉了的，没地方回
            guard now.shelf.id == (back ? to : from).id, try promptShelves().contains(where: { $0.id == (back ? from : to).id }) else { return false }
            if back {
                _ = try prompts.undo(.moved(edit.id, was: .init(kind: from.kind, category: from.id), mine: edit.mine))
            } else {
                _ = try prompts.move(edit.id, to: to.id)
            }
        case .starred(let from, let to):
            guard now.starred == (back ? to : from) else { return false }
            try prompts.star(edit.id, at: back ? from : to)
        case .trashed(let from, let to):
            guard now.trashed == (back ? to : from) else { return false }
            _ = try prompts.undo(.trashed([edit.id: back ? from : to]))
        }
        touched.touch(edit)
        return true
    }
}

extension Library.Touched {
    /// 题目、分类写在 提示词.md 里，跟着重写
    mutating func touch(_ edit: PromptEdit) {
        prompts.insert(edit.id)
        switch edit.did {
        case .titled, .moved: rewritten.insert(edit.id)
        case .starred, .trashed: break
        }
    }
}

extension PromptRecords {
    typealias Now = (title: String, category: Int64, starred: String?, trashed: String?, isWithheld: Bool)

    /// 标星的那天也照原样放回去
    func star(_ id: Int64, at: String?) throws {
        try database.execute("UPDATE prompts SET starred_at = ? WHERE id = ?", [.optional(at), .integer(id)])
    }

    /// 题目就是这几个字的；没有的话，题目里有这几个字的。不给其他 AI 看的不算
    func titled(_ name: String, trashed: Bool) throws -> [(id: Int64, title: String)] {
        func key(_ text: String) -> String { text.lowercased().filter { !$0.isWhitespace } }
        let wanted = key(name), all = try database.rows("""
            SELECT id, title FROM prompts WHERE withheld = 0 \(trashed ? "" : "AND trashed_at IS NULL") ORDER BY id
            """).compactMap { row in row[0].integer.flatMap { id in row[1].text.map { (id: id, title: $0) } } }
        let same = all.filter { key($0.title) == wanted }
        return same.isEmpty ? all.filter { key($0.title).contains(wanted) } : same
    }

    func now(_ id: Int64) throws -> Now? {
        try database.rows("SELECT title, category_id, starred_at, trashed_at, withheld FROM prompts WHERE id = ?", [.integer(id)]).first.map {
            ($0[0].text ?? "", $0[1].integer ?? 0, $0[2].text, $0[3].text, $0[4].integer == 1)
        }
    }
}
