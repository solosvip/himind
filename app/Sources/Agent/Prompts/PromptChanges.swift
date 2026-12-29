import Foundation
import Shared

/// 用户改提示词的几样，和三类各自的分类表（提示词第 06、13 张）。改成了回怎么改回去（Step），撤销记录（UndoLog）拿着它；和原来一样的什么都不改、回 nil。
/// - 改过的题目、分类、图记在 edited 里，重新整理时不盖；撤回去了，那以前没改过的也就不算改过。
/// - 只改这一步动的那一样：提示条上的「撤销」不一定撤的是最近一步，别把后来改的也带回去。
/// - 新建的分类排在「其他」前面；「其他」改不了名、删不掉，删别的分类时里面的归它。
extension PromptRecords {
    enum Step: Sendable, Equatable {
        /// 改了题目：原来叫什么；mine 是那以前就已经是用户起的
        case titled(Int64, was: String, mine: Bool)
        /// 换了分类（换到另一类的也是）
        case moved(Int64, was: Home, mine: Bool)
        /// 换了图：原来放着哪几样
        case pictured(Int64, was: [Medium], mine: Bool)
        /// 标星、去掉星，移到废纸篓、放回：这几条原来是什么时候，空的是没有
        case starred([Int64: String?])
        case trashed([Int64: String?])
        /// 新建了一个分类
        case added(Int64)
        /// 删掉了一个分类：原来什么样，里面是哪几条
        case removed(Shelf, prompts: [Int64])
    }

    struct Home: Sendable, Equatable {
        var kind: String
        var category: Int64
    }

    struct Shelf: Sendable, Equatable {
        var id: Int64
        var kind: String
        var name: String
        var note: String?
        var position: Int64
    }

    // MARK: - 一条

    func retitle(_ id: Int64, _ title: String) throws -> Step? {
        let (was, edited) = try kept(id, "title")
        guard was[0].text != title else { return nil }
        try database.execute("UPDATE prompts SET title = ? WHERE id = ?", [.text(title), .integer(id)])
        try setEdited(id, edited.union([.title]))
        return .titled(id, was: was[0].text ?? "", mine: edited.contains(.title))
    }

    /// 分类是哪一类的，它就去哪一类
    func move(_ id: Int64, to category: Int64) throws -> Step? {
        let (was, edited) = try kept(id, "kind, category_id"), home = Home(kind: try shelf(category).kind, category: category)
        guard was[1].integer != category else { return nil }
        try place(id, home)
        try setEdited(id, edited.union([.category]))
        return .moved(id, was: .init(kind: was[0].text ?? "", category: was[1].integer ?? 0), mine: edited.contains(.category))
    }

    /// 换上用户挑的：picked 头一样就是挑中的那张，拼图上的一格后面跟着整张，视频后面跟着封面。
    /// 本来就在里面的挪到最前，别的留着；不在里面的，原来那几样都不要了。参考图不动
    func swap(_ id: Int64, to picked: [Medium]) throws -> Step? {
        let (values, edited) = try kept(id, "kind"), was = try media(of: id), lead = picked[0], keys = Set(picked.map(\.key))
        let others = was.filter { !keys.contains($0.key) }, inputs = others.filter { $0.role == .reference }
        var left = was.contains { $0.key == lead.key && $0.role != .reference } ? others.filter { $0.role != .reference } : []
        if lead.role == .image {
            // 挑了整张的，从它上面切下来的那一格不留；视频、前端的挑了图，视频不留：留着的话，墙上露的还是它
            if lead.tile == nil { left.removeAll { $0.url == lead.url } }
            if values[0].text != PromptAPI.Kind.image.rawValue { left.removeAll { $0.role != .image } }
        }
        guard try change(picked + left + inputs, of: id) != nil else { return nil }
        try setEdited(id, edited.union([.picture]))
        return .pictured(id, was: was, mine: edited.contains(.picture))
    }

    private func kept(_ id: Int64, _ columns: String) throws -> (values: [SQLite.Value], edited: Set<Part>) {
        guard let row = try row(id), let values = try database.rows("SELECT \(columns) FROM prompts WHERE id = ?", [.integer(id)]).first else {
            throw Rejection(status: 404, message: "找不到这条提示词，可能已被删除")
        }
        return (values, row.edited)
    }

    /// 原来那个分类没了的，归那一类的「其他」
    private func place(_ id: Int64, _ home: Home) throws {
        try database.execute("""
            UPDATE prompts SET kind = ?1, category_id =
              (SELECT id FROM prompt_categories WHERE kind = ?1 AND (id = ?2 OR rest = 1) ORDER BY rest LIMIT 1) WHERE id = ?3
            """, [.text(home.kind), .integer(home.category), .integer(id)])
    }

    private func setEdited(_ id: Int64, _ parts: Set<Part>) throws {
        let list = parts.isEmpty ? nil : try Self.encoded(parts.sorted { $0.rawValue < $1.rawValue })
        try database.execute("UPDATE prompts SET edited = ? WHERE id = ?", [.optional(list), .integer(id)])
    }

    private func unedit(_ id: Int64, _ part: Part) throws {
        if let row = try row(id) { try setEdited(id, row.edited.subtracting([part])) }
    }

    // MARK: - 几条一起：标星、废纸篓

    enum Mark: String, Sendable { case starred = "starred_at", trashed = "trashed_at" }

    /// 标上、去掉；回真的变了的那几条，和它们原来是什么时候标的
    func mark(_ ids: [Int64], _ mark: Mark, _ on: Bool, at time: Date) throws -> [Int64: String?] {
        let was = try database.rows("SELECT id, \(mark.rawValue) FROM prompts \(Self.only("id", ids)) AND (\(mark.rawValue) IS NOT NULL) != \(on ? 1 : 0)",
                                    Self.bound(ids))
        let changed = Dictionary(uniqueKeysWithValues: was.compactMap { row in row[0].integer.map { ($0, row[1].text) } })
        try put(changed.mapValues { _ in on ? CoreDatabase.timestamp(time) : nil }, mark)
        return changed
    }

    private func put(_ times: [Int64: String?], _ mark: Mark) throws {
        for (id, time) in times { try database.execute("UPDATE prompts SET \(mark.rawValue) = ? WHERE id = ?", [.optional(time), .integer(id)]) }
    }

    // MARK: - 分类

    func addCategory(_ kind: PromptAPI.Kind, _ name: String) throws -> PromptAPI.Category {
        let name = try ItemCategories.checked(name)
        try requireFree(name, kind.rawValue)
        let id = try database.rows("""
            INSERT INTO prompt_categories (kind, name, position)
            SELECT ?1, ?2, COALESCE(MAX(position), 0) + 1 FROM prompt_categories WHERE kind = ?1 AND rest = 0 RETURNING id
            """, [.text(kind.rawValue), .text(name)])[0][0].integer ?? 0
        return .init(id: id, kind: kind, name: name, own: true)
    }

    /// 回里面有哪几条：它们的 提示词.md 里写着分类
    func renameCategory(_ id: Int64, _ name: String) throws -> [Int64] {
        let name = try ItemCategories.checked(name), shelf = try shelf(id, touching: true)
        if shelf.name != name { try requireFree(name, shelf.kind) }
        try database.execute("UPDATE prompt_categories SET name = ? WHERE id = ?", [.text(name), .integer(id)])
        return try inside(id)
    }

    func removeCategory(_ id: Int64) throws -> Step {
        let shelf = try shelf(id, touching: true), prompts = try inside(id)
        for one in prompts { try place(one, .init(kind: shelf.kind, category: 0)) }
        try database.execute("DELETE FROM prompt_categories WHERE id = ?", [.integer(id)])
        return .removed(shelf, prompts: prompts)
    }

    private func inside(_ category: Int64) throws -> [Int64] {
        try database.rows("SELECT id FROM prompts WHERE category_id = ? ORDER BY id", [.integer(category)]).compactMap { $0[0].integer }
    }

    /// touching：要改名、删掉它
    private func shelf(_ id: Int64, touching: Bool = false) throws -> Shelf {
        guard let row = try database.rows("SELECT kind, name, note, position, rest FROM prompt_categories WHERE id = ?", [.integer(id)]).first,
              let kind = row[0].text, let name = row[1].text else { throw ItemCategories.Problem.missing }
        if touching, row[4].integer == 1 { throw Rejection(status: 409, message: "「\(name)」不能重命名或删除") }
        return Shelf(id: id, kind: kind, name: name, note: row[2].text, position: row[3].integer ?? 0)
    }

    private func requireFree(_ name: String, _ kind: String) throws {
        guard try database.rows("SELECT 1 FROM prompt_categories WHERE kind = ? AND name = ?", [.text(kind), .text(name)]).isEmpty else {
            throw ItemCategories.Problem.taken(name, under: nil)
        }
    }

    // MARK: - 改回去

    /// 回变了的那几条；彻底删掉了的跳过。删掉的分类，名字已经给了别的分类的放不回去
    func undo(_ step: Step) throws -> [Int64] {
        let before: [Int64]
        switch step {
        case .titled(let id, let was, let mine):
            try database.execute("UPDATE prompts SET title = ? WHERE id = ?", [.text(was), .integer(id)])
            if !mine { try unedit(id, .title) }
            before = [id]
        case .moved(let id, let was, let mine):
            try place(id, was)
            if !mine { try unedit(id, .category) }
            before = [id]
        case .pictured(let id, let was, let mine):
            guard let row = try row(id) else { return [] }
            // 换下来的文件当时就拿掉了，要从收藏里再拷一份：file 空着的由 fillPrompts 补
            let here = Set(try media(of: id).filter { $0.file != nil }.map(\.key))
            guard row.item != nil || was.allSatisfy({ $0.file == nil || here.contains($0.key) }) else {
                throw Rejection(status: 409, message: "原收藏已删除，无法换回原来的图片")
            }
            _ = try change(was.map { one in
                var one = one
                one.file = nil
                return one
            }, of: id)
            if !mine { try unedit(id, .picture) }
            before = [id]
        case .starred(let times):
            try put(times, .starred)
            before = times.keys.sorted()
        case .trashed(let times):
            try put(times, .trashed)
            before = times.keys.sorted()
        case .added(let category):
            // 已经删掉了就算撤好了
            guard case .removed(_, let prompts)? = try? removeCategory(category) else { return [] }
            before = prompts
        case .removed(let shelf, let prompts):
            try requireFree(shelf.name, shelf.kind)
            try database.execute("INSERT INTO prompt_categories (id, kind, name, note, position) VALUES (?, ?, ?, ?, ?)",
                                 [.integer(shelf.id), .text(shelf.kind), .text(shelf.name), .optional(shelf.note), .integer(shelf.position)])
            // 这期间又换到别处去的不动
            before = try database.rows("""
                UPDATE prompts SET category_id = ?1 WHERE id IN (SELECT value FROM json_each(?2))
                  AND category_id = (SELECT id FROM prompt_categories WHERE kind = ?3 AND rest = 1) RETURNING id
                """, [.integer(shelf.id), Self.bound(prompts)[0], .text(shelf.kind)]).compactMap { $0[0].integer }
        }
        return try before.filter { try row($0) != nil }
    }
}
