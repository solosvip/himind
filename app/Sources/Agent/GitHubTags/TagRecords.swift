import Foundation
import Shared

/// 用途标签表和待确认的建议（核心库的 usage_tags、github_proposals 两张表，GitHub这条线第 15 张）。项目上贴着哪几个写在各自的介绍里（ProjectIntro.tags），
/// 这里只管有哪些标签；改名、合并、删除时把项目上的一起换在 Library+Tags。
struct TagRecords {
    /// 用户那头能改正的问题：原话给用户看
    enum Problem: Error, Equatable {
        case empty, longName, longNote, missing, settled, few
        case taken(String)

        var message: String {
            switch self {
            case .empty: "标签名称不能为空"
            case .longName: "标签最多 \(ProjectTagsAPI.maxName) 个字"
            case .longNote: "说明最多 \(ProjectTagsAPI.maxNote) 个字"
            case .missing: "此标签不存在，可能已被删除"
            case .settled: "此建议不存在，可能已处理"
            case .few: "请至少选择两个标签"
            case .taken(let name): "已有标签「\(name)」"
            }
        }

        var status: Int {
            switch self {
            case .empty, .longName, .longNote, .few: 400
            case .missing, .settled: 404
            case .taken: 409
            }
        }
    }

    struct Row: Sendable, Equatable {
        let id: Int64
        var name: String
        var note: String
        var position: Int64
    }

    struct Proposal: Sendable, Equatable {
        let id: Int64
        let kind: ProjectTagsAPI.Proposal.Kind
        let name: String
        let at: String
        var items: [Int64]
    }

    /// 怎么撤：动过的几行原来的样子、新加的几行、项目上换了哪些、处理掉的建议、为它新建的分类、放进了哪个分类
    struct Step: Sendable, Equatable {
        struct Swap: Sendable, Equatable {
            let before: [String]
            let after: [String]
        }

        struct Filed: Sendable, Equatable {
            let category: Int64
            var items: [Int64]
        }

        var rows: [Row] = []
        var added: [Int64] = []
        var swaps: [Int64: Swap] = [:]
        var proposals: [Proposal] = []
        var made: Int64?
        var filed: Filed?

        func without(_ gone: Set<Int64>) -> Step {
            var left = self
            left.swaps = swaps.filter { !gone.contains($0.key) }
            left.proposals = proposals.map { one in
                var one = one
                one.items.removeAll(where: gone.contains)
                return one
            }
            left.filed?.items.removeAll(where: gone.contains)
            return left
        }
    }

    let database: SQLite

    /// 是不是同一个标签：不分大小写、全角半角，中间有没有空格都算（网页那边 introForm 的 sameTag 是同一条规矩）
    static func key(_ name: String) -> String {
        name.precomposedStringWithCompatibilityMapping.lowercased().filter { !$0.isWhitespace }
    }

    static func checked(_ typed: String) throws -> String {
        let name = typed.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !name.isEmpty else { throw Problem.empty }
        guard name.count <= ProjectTagsAPI.maxName else { throw Problem.longName }
        return name
    }

    static func checkedNote(_ typed: String) throws -> String {
        let note = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard note.count <= ProjectTagsAPI.maxNote else { throw Problem.longNote }
        return note
    }

    // MARK: - 标签表

    func all() throws -> [Row] {
        try database.rows("SELECT id, name, note, position FROM usage_tags ORDER BY position, id").compactMap { row in
            guard let id = row[0].integer, let name = row[1].text else { return nil }
            return Row(id: id, name: name, note: row[2].text ?? "", position: row[3].integer ?? 0)
        }
    }

    func one(_ name: String) throws -> Row? {
        let key = Self.key(name)
        return try all().first { Self.key($0.name) == key }
    }

    func require(_ name: String) throws -> Row {
        guard let row = try one(name) else { throw Problem.missing }
        return row
    }

    /// 排在最后。名字已经核对过、表里没有同一个
    func add(_ name: String, note: String = "") throws -> Int64 {
        try database.execute("INSERT INTO usage_tags (name, key, note, position) SELECT ?, ?, ?, COALESCE(MAX(position), 0) + 1 FROM usage_tags",
                             [.text(name), .text(Self.key(name)), .text(note)])
        return try database.rows("SELECT last_insert_rowid()")[0][0].integer ?? 0
    }

    /// 改成这个样子；删掉了的照原来的编号、位置放回去
    func put(_ row: Row) throws {
        try database.execute("""
            INSERT INTO usage_tags (id, name, key, note, position) VALUES (?, ?, ?, ?, ?)
            ON CONFLICT (id) DO UPDATE SET name = excluded.name, key = excluded.key, note = excluded.note, position = excluded.position
            """, [.integer(row.id), .text(row.name), .text(Self.key(row.name)), .text(row.note), .integer(row.position)])
    }

    func remove(_ id: Int64) throws { try database.execute("DELETE FROM usage_tags WHERE id = ?", [.integer(id)]) }

    // MARK: - 建议

    /// 记下 item 提的；忽略过的同一个不再记
    func propose(_ kind: ProjectTagsAPI.Proposal.Kind, _ name: String, by item: Int64, at time: Date) throws {
        let key = Self.key(name)
        guard !key.isEmpty else { return }
        try database.execute("INSERT INTO github_proposals (kind, name, key, created_at) VALUES (?, ?, ?, ?) ON CONFLICT (kind, key) DO NOTHING",
                             [.text(kind.rawValue), .text(name), .text(key), .text(CoreDatabase.timestamp(time))])
        try database.execute("""
            INSERT OR IGNORE INTO github_proposal_items (proposal_id, item_id)
            SELECT github_proposals.id, items.id FROM github_proposals, items WHERE kind = ? AND key = ? AND ignored = 0 AND items.id = ?
            """, [.text(kind.rawValue), .text(key), .integer(item)])
    }

    /// 等着用户定的，先提的在前；提它的项目都不在墙上了的不列
    func proposals() throws -> [Proposal] {
        var found: [Proposal] = []
        for row in try database.rows("""
            SELECT github_proposals.id, kind, name, created_at, item_id FROM github_proposals
              JOIN github_proposal_items ON proposal_id = github_proposals.id JOIN items ON items.id = item_id
            WHERE ignored = 0 AND trashed_at IS NULL ORDER BY created_at, github_proposals.id, saved_at DESC, item_id DESC
            """) {
            guard let id = row[0].integer, let kind = row[1].text.flatMap(ProjectTagsAPI.Proposal.Kind.init(rawValue:)), let name = row[2].text,
                  let item = row[4].integer else { continue }
            if found.last?.id == id { found[found.count - 1].items.append(item) } else {
                found.append(Proposal(id: id, kind: kind, name: name, at: row[3].text ?? "", items: [item]))
            }
        }
        return found
    }

    func proposal(_ id: Int64) throws -> Proposal {
        guard let one = try proposals().first(where: { $0.id == id }) else { throw Problem.settled }
        return one
    }

    func settle(_ id: Int64) throws { try database.execute("DELETE FROM github_proposals WHERE id = ?", [.integer(id)]) }
    func ignore(_ id: Int64) throws { try database.execute("UPDATE github_proposals SET ignored = 1 WHERE id = ?", [.integer(id)]) }

    /// 撤销：照原来的放回去，忽略了的重新列着
    func putBack(_ one: Proposal) throws {
        try database.execute("DELETE FROM github_proposals WHERE kind = ? AND key = ?", [.text(one.kind.rawValue), .text(Self.key(one.name))])
        try database.execute("INSERT INTO github_proposals (id, kind, name, key, created_at) VALUES (?, ?, ?, ?, ?)",
                             [.integer(one.id), .text(one.kind.rawValue), .text(one.name), .text(Self.key(one.name)), .text(one.at)])
        for item in one.items {
            try database.execute("INSERT OR IGNORE INTO github_proposal_items (proposal_id, item_id) SELECT ?, id FROM items WHERE id = ?",
                                 [.integer(one.id), .integer(item)])
        }
    }

    /// 全部 GitHub 项目和各自的文件夹：废纸篓里的、归档的也算，放回来时标签才对得上
    func projects() throws -> [(item: Int64, folder: String)] {
        try database.rows("SELECT id, folder FROM items WHERE source = 'github' ORDER BY id").compactMap { row in
            guard let item = row[0].integer, let folder = row[1].text, !folder.isEmpty else { return nil }
            return (item, folder)
        }
    }
}
