import Foundation
import Shared

// 分类（CategoryAPI，第 1 段第 13 张工单）：新建、改名、换图标、删掉、排顺序，几条放进、移出一个分类，数各来源每个分类几条。
// 图标只记用户自己挑的（待定第 32 张）；没挑过的空着，网页照名字自动配，改名不用动它。
// 能再分一层，上下两层怎么排、怎么挪在 ItemCategories+Tree。
// 图片、GitHub 各有自己的一套，别的来源共用一套（ItemCategories+Sets）；各套排在一起编一份顺序（position），排的时候只动自己那一套。
// 名字去掉头尾空白后不能是空的、不能和同一套同一层的重、最多 CategoryAPI.maxName 个字。
// 只记在核心库，内容.md 不写（规格「资料库」），插件重新抓取也不碰（CoreDatabase.refresh 合并两条时放进过的都留着）。
// 撤销（第 15 张工单）：删之前记下这个分类原来的样子和里面那几条（Snapshot），撤的时候照原来的编号、位置放回去，里面的也回来；
// 移出之前记下那几条是什么时候放进来的（addedAt），撤的时候照原来的时间放回去。各分类几条不算废纸篓里的。
final class ItemCategories {
    /// 用户那头能改正的问题：原话给用户看
    enum Problem: Error, Equatable {
        case emptyName
        case longName
        /// 同一层里已经有这个名字了（under：在哪个分类下面；最上层是 nil）。不同的上一层下面可以同名（待定第 150 张，2026-12-15 用户定）
        case taken(String, under: String?)
        /// 删上一层、留着子分类时，子分类挪到最上层会和那里已有的重名
        case liftClash(String)
        /// 没有这个分类了（可能刚删掉）
        case missing
        /// 排顺序时给的不是现在的全部分类（别处刚新建、删掉了一个）
        case stale
        /// 再分就是三层了
        case nested
        /// 这几条收藏用的不是这一套分类（图片放进共用的，推文放进图片的）
        case otherSet

        var message: String {
            switch self {
            case .emptyName: return "分类名称不能为空"
            case .longName: return "分类名称最多 \(CategoryAPI.maxName) 个字"
            case .taken(let name, nil): return "已有名为「\(name)」的分类"
            case .taken(let name, let parent?): return "「\(parent)」下已有名为「\(name)」的分类"
            case .liftClash(let name): return "删除后「\(name)」会移到最上层，与已有的「\(name)」重名。请先改名，或选择连同子分类一起删除"
            case .missing: return "此分类不存在，可能已被删除"
            case .stale: return "分类已有变动，请重新排序"
            case .nested: return "分类最多分两层"
            case .otherSet: return "图片和 GitHub 有单独的分类，不能放进其他来源的分类"
            }
        }

        var status: Int {
            switch self {
            case .emptyName, .longName: return 400
            case .missing: return 404
            case .taken, .liftClash, .stale, .nested, .otherSet: return 409
            }
        }
    }

    let database: SQLite
    /// 谁放的、用户移出去过哪几条（AI 自动放分类，快速决策和技能第 12 张）
    var filing: FilingRecords { FilingRecords(database: database) }
    /// 新建分类以后找一遍（快速决策和技能第 15 张）
    var finding: FindRecords { FindRecords(database: database) }

    init(_ database: SQLite) {
        self.database = database
    }

    /// 各套的全部分类，照侧栏的顺序：子分类紧跟在上一层后面
    func all() throws -> [CategoryAPI.Category] {
        try database.rows("SELECT id, name, icon, parent_id, note, source FROM categories ORDER BY position, id").compactMap { row in
            guard let id = row[0].integer, let name = row[1].text else { return nil }
            return Self.category(id, name, icon: row[2].text, parent: row[3].integer, note: row[4].text, source: row[5].text)
        }
    }

    /// 写给网页的一个分类：带着拼音首字母（NameSpelling）、自己挑的图标和说明
    static func category(_ id: Int64, _ name: String, icon: String? = nil, parent: Int64? = nil, note: String? = nil,
                         source: String? = nil) -> CategoryAPI.Category {
        CategoryAPI.Category(id: id, name: name, initials: NameSpelling.spell(name).initials, icon: icon, parent: parent, note: note, source: source)
    }

    /// 新建一个，排在同一层的最后；写了 parent 是建在它下面，跟着它那一套。source 是建在哪一套（共用的是 nil）
    func create(_ name: String, under parent: Int64? = nil, in source: String? = nil, at time: Date) throws -> CategoryAPI.Category {
        let name = try Self.checked(name)
        return try database.transaction {
            if let parent { try requireTop(parent) }
            let source = try parent.map { try one($0).source } ?? source
            try requireFree(name, under: parent, in: source, except: nil)
            let order = try all().map(\.id)
            try database.execute("INSERT INTO categories (name, parent_id, source, position, created_at) VALUES (?, ?, ?, 0, ?)",
                                 [.text(name), parent.map { .integer($0) } ?? .null, source.map { .text($0) } ?? .null, .text(CoreDatabase.timestamp(time))])
            let id = try database.rows("SELECT last_insert_rowid()")[0][0].integer ?? 0
            try arrange(order + [id])
            return Self.category(id, name, parent: parent, source: source)
        }
    }

    func rename(_ id: Int64, to name: String) throws -> CategoryAPI.Category {
        let name = try Self.checked(name)
        return try database.transaction {
            let now = try one(id)
            try requireFree(name, under: now.parent, in: now.source, except: id)
            try database.execute("UPDATE categories SET name = ? WHERE id = ?", [.text(name), .integer(id)])
            return try one(id)
        }
    }

    /// 换图标；nil 是改回照名字自动配
    func setIcon(_ id: Int64, to icon: String?) throws -> CategoryAPI.Category {
        try database.transaction {
            try requireExists(id)
            try database.execute("UPDATE categories SET icon = ? WHERE id = ?", [icon.map { .text($0) } ?? .null, .integer(id)])
            return try one(id)
        }
    }

    /// 改说明；nil 是删掉
    func setNote(_ id: Int64, to note: String?) throws -> CategoryAPI.Category {
        try database.transaction {
            try requireExists(id)
            try database.execute("UPDATE categories SET note = ? WHERE id = ?", [note.map { .text($0) } ?? .null, .integer(id)])
            return try one(id)
        }
    }

    func one(_ id: Int64) throws -> CategoryAPI.Category {
        guard let row = try database.rows("SELECT name, icon, parent_id, note, source FROM categories WHERE id = ?", [.integer(id)]).first,
              let name = row[0].text else { throw Problem.missing }
        return Self.category(id, name, icon: row[1].text, parent: row[2].integer, note: row[3].text, source: row[4].text)
    }

    /// 删掉一个：里面的收藏不删，只是不在这个分类里了。children 是连子分类一起删，不然子分类升到最上层、留在原来的位置。
    /// 回原来在里面的那几条，照列表的顺序（从新到旧）
    func remove(_ id: Int64, children: Bool = false) throws -> [Int64] {
        try database.transaction { try removing(id, children: children) }
    }

    /// 不自己开一笔的，停用时（ItemCategories+Shelf）和别的几步一起做
    func removing(_ id: Int64, children: Bool) throws -> [Int64] {
        try requireExists(id)
        // 子分类留着就挪到最上层（外键的 ON DELETE SET NULL）：撞了那里的名字先说清，不让核心库的唯一索引报一句看不懂的错
        if !children, let clash = try database.rows("""
            SELECT name FROM categories WHERE parent_id = ?1
              AND name IN (SELECT name FROM categories WHERE parent_id IS NULL AND id != ?1
                AND source IS (SELECT source FROM categories WHERE id = ?1)) ORDER BY position LIMIT 1
            """, [.integer(id)]).first?[0].text {
            throw Problem.liftClash(clash)
        }
        let doomed = [id] + (children ? try self.children(of: id) : [])
        let marks = Array(repeating: "?", count: doomed.count).joined(separator: ",")
        let had = try database.rows("""
            SELECT id FROM items WHERE id IN (SELECT item_id FROM item_categories WHERE category_id IN (\(marks))) ORDER BY saved_at DESC, id DESC
            """, doomed.map { .integer($0) }).compactMap { $0[0].integer }
        // 子分类先删：上一层先删的话，子分类先被挪到最上层（ON DELETE SET NULL），和那里同名的就撞了唯一索引
        for one in doomed.reversed() { try database.execute("DELETE FROM categories WHERE id = ?", [.integer(one)]) }
        return had
    }

    /// 照 ids 的顺序排（子分类总收在自己的上一层后面）；ids 要正好是现在这一套里的全部分类，别的几套原地不动
    func order(_ ids: [Int64]) throws -> [CategoryAPI.Category] {
        try database.transaction {
            let now = try all()
            guard let first = ids.first, let set = now.first(where: { $0.id == first }) else { throw Problem.stale }
            let mine = now.filter { $0.source == set.source }.map(\.id)
            guard ids.count == mine.count, Set(ids) == Set(mine) else { throw Problem.stale }
            var next = ids.makeIterator()
            try arrange(now.map { $0.source == set.source ? next.next() ?? $0.id : $0.id })
            return try all()
        }
    }

    /// 几条放进（add）、移出一个分类，回真的变了的那几条（本来就在、本来就不在、已经没有了的不算），照问的顺序
    func file(_ filing: CategoryAPI.Filing, at time: Date) throws -> [Int64] {
        let ids = filing.ids.reduce(into: [Int64]()) { kept, id in if !kept.contains(id) { kept.append(id) } }
        return try database.transaction {
            let category = try one(filing.category)
            if filing.add { try requireSame(category, ids) }
            var changed: [Int64] = []
            for id in ids {
                // 用户动过就是用户说了算：放进来（AI 已经放在里面的也算）从此是用户放的，移出去 AI 不再放回
                if filing.add { try self.filing.claim(id, in: filing.category) }
                if filing.add {
                    try database.execute("INSERT OR IGNORE INTO item_categories (category_id, item_id, added_at) SELECT ?, id, ? FROM items WHERE id = ?",
                                         [.integer(filing.category), .text(CoreDatabase.timestamp(time)), .integer(id)])
                } else {
                    try database.execute("DELETE FROM item_categories WHERE category_id = ? AND item_id = ?", [.integer(filing.category), .integer(id)])
                }
                guard try database.rows("SELECT changes()")[0][0].integer == 1 else { continue }
                changed.append(id)
                if !filing.add { try self.filing.refuse(id, in: filing.category, at: time) }
            }
            return changed
        }
    }

    /// 这几条各在哪几个分类里（照侧栏的顺序）；一个都不在的不写
    func of(_ ids: [Int64]) throws -> [Int64: [Int64]] {
        guard !ids.isEmpty else { return [:] }
        let marks = Array(repeating: "?", count: ids.count).joined(separator: ",")
        return try database.rows("""
            SELECT ic.item_id, ic.category_id FROM item_categories ic JOIN categories c ON c.id = ic.category_id
            WHERE ic.item_id IN (\(marks)) ORDER BY c.position, c.id
            """, ids.map { .integer($0) }).reduce(into: [:]) { filed, row in
            if let item = row[0].integer, let category = row[1].integer { filed[item, default: []].append(category) }
        }
    }

    /// 各来源每个分类几条，子分类里的也算进上一层（两处都在的只算一条）；一条都没有的不写
    func tallies() throws -> [MarkAPI.CategoryTally] {
        try database.rows("""
            SELECT m.category_id, i.source, COUNT(*) FROM (
              SELECT category_id, item_id FROM item_categories
              UNION SELECT c.parent_id, ic.item_id FROM item_categories ic JOIN categories c ON c.id = ic.category_id WHERE c.parent_id IS NOT NULL
            ) m JOIN items i ON i.id = m.item_id
            WHERE i.trashed_at IS NULL GROUP BY m.category_id, i.source ORDER BY m.category_id, i.source
            """).compactMap { row in
            guard let category = row[0].integer, let source = row[1].text else { return nil }
            return MarkAPI.CategoryTally(category: category, source: source, count: Int(row[2].integer ?? 0))
        }
    }

    // MARK: - 撤销

    /// 删掉以前的一个分类：编号、名字、自己挑的图标、说明、排第几（从 0 数）、新建时间、在谁下面，和里面每一条什么时候放进来的
    struct Snapshot: Codable, Equatable, Sendable {
        var id: Int64
        var name: String
        var icon: String? = nil
        var note: String? = nil
        var rank: Int
        var createdAt: String
        var members: [Int64: String]
        var parent: Int64? = nil
        /// 是哪个来源自己那一套里的；共用的是 nil
        var source: String? = nil
        /// 里面哪几条是 AI 放的，用户从里面移出去过哪几条（FilingRecords）
        var filing = FilingRecords.Kept()
        /// 跟着一起删的子分类
        var children: [Snapshot] = []
        /// 升到最上层的子分类
        var lifted: [Int64] = []

        /// 拿掉已经彻底删除的收藏
        func without(_ gone: Set<Int64>) -> Snapshot {
            var left = self
            left.members = members.filter { !gone.contains($0.key) }
            left.filing = filing.without(gone)
            left.children = children.map { $0.without(gone) }
            return left
        }
    }

    /// children：删的时候子分类一起删
    func snapshot(_ id: Int64, children: Bool = false) throws -> Snapshot {
        guard let row = try database.rows("SELECT name, created_at, icon, parent_id, note, source FROM categories WHERE id = ?", [.integer(id)]).first,
              let name = row[0].text, let created = row[1].text, let rank = try all().firstIndex(where: { $0.id == id }) else { throw Problem.missing }
        let under = try self.children(of: id)
        return Snapshot(id: id, name: name, icon: row[2].text, note: row[4].text, rank: rank, createdAt: created,
                        members: try addedAt(category: id, items: nil), parent: row[3].integer, source: row[5].text, filing: try filing.kept(in: id),
                        children: children ? try under.map { try snapshot($0) } : [], lifted: children ? [] : under)
    }

    /// 放回删掉的分类：插回原来排的第几个（照新原型，删掉以后新建的排在它后面），里面还在的那几条照原来的时间放回去。
    /// 编号尽量用原来的；删掉以后新建的分类可能用上了这个编号（核心库的编号会被再用），那就换一个新编号。
    /// 原来在谁下面还放回谁下面，那个已经没有了就放在最上层；一起删的子分类跟着回来，升到最上层的收回它下面（又挪到别处去了的不动）。
    /// 回放回去的那几条；名字已经被别的分类用了回 taken（用户先把那个改名再撤）
    func restore(_ snapshot: Snapshot) throws -> [Int64] {
        try database.transaction { try putBack(snapshot).changed }
    }

    /// 不自己开一笔的；id 是放回去以后的编号
    func putBack(_ snapshot: Snapshot) throws -> (id: Int64, changed: [Int64]) {
        let homes = try all().filter { $0.parent == nil && $0.source == snapshot.source }.map(\.id)
        return try restoring(snapshot, under: snapshot.parent.flatMap { homes.contains($0) ? $0 : nil })
    }

    private func restoring(_ snapshot: Snapshot, under parent: Int64?) throws -> (id: Int64, changed: [Int64]) {
        try requireFree(snapshot.name, under: parent, in: snapshot.source, except: nil)
        let now = try all()
        let reused = now.contains { $0.id == snapshot.id }
        let icon: SQLite.Value = snapshot.icon.map { .text($0) } ?? .null
        let note: SQLite.Value = snapshot.note.map { .text($0) } ?? .null
        let above: SQLite.Value = parent.map { .integer($0) } ?? .null
        let source: SQLite.Value = snapshot.source.map { .text($0) } ?? .null
        try database.execute("INSERT INTO categories (id, name, icon, note, parent_id, source, position, created_at) VALUES (?, ?, ?, ?, ?, ?, 0, ?)",
                             [reused ? .null : .integer(snapshot.id), .text(snapshot.name), icon, note, above, source, .text(snapshot.createdAt)])
        let id = reused ? try database.rows("SELECT last_insert_rowid()")[0][0].integer ?? 0 : snapshot.id
        let tops = Set(now.filter { $0.parent == nil && $0.source == snapshot.source }.map(\.id)).subtracting(now.compactMap(\.parent))
        for child in snapshot.lifted where tops.contains(child) {
            try database.execute("UPDATE categories SET parent_id = ? WHERE id = ?", [.integer(id), .integer(child)])
        }
        // 插回原来排的第几个，大家从 0 重新排
        var order = now.map(\.id)
        order.insert(id, at: min(snapshot.rank, order.count))
        try arrange(order)
        var changed = try putting(snapshot.members, into: id)
        try filing.putBack(snapshot.filing, into: id)
        for child in snapshot.children { changed += try restoring(child, under: id).changed.filter { !changed.contains($0) } }
        return (id, changed)
    }

    /// 这个分类里这几条（nil 是全部）是什么时候放进来的
    func addedAt(category: Int64, items: [Int64]?) throws -> [Int64: String] {
        var sql = "SELECT item_id, added_at FROM item_categories WHERE category_id = ?"
        var values: [SQLite.Value] = [.integer(category)]
        if let items {
            guard !items.isEmpty else { return [:] }
            sql += " AND item_id IN (\(Array(repeating: "?", count: items.count).joined(separator: ",")))"
            values += items.map { .integer($0) }
        }
        return try database.rows(sql, values).reduce(into: [:]) { added, row in
            if let item = row[0].integer, let at = row[1].text { added[item] = at }
        }
    }

    /// 撤销移出：照原来放进来的时间放回去；分类或那一条已经没有了的跳过。移出时记的「不再放回」一起撤，原来是 AI 放的还是 AI 放的。回放回去的那几条
    func put(_ members: [Int64: String], into category: Int64) throws -> [Int64] {
        try database.transaction {
            for item in members.keys { try filing.forgive(item, in: category) }
            return try putting(members, into: category)
        }
    }

    func putting(_ members: [Int64: String], into category: Int64) throws -> [Int64] {
        var changed: [Int64] = []
        for (item, at) in members.sorted(by: { $0.key < $1.key }) {
            try database.execute("""
                INSERT OR IGNORE INTO item_categories (category_id, item_id, added_at)
                SELECT ?, id, ? FROM items WHERE id = ? AND EXISTS (SELECT 1 FROM categories WHERE id = ?)
                """, [.integer(category), .text(at), .integer(item), .integer(category)])
            if try database.rows("SELECT changes()")[0][0].integer == 1 { changed.append(item) }
        }
        return changed
    }

    /// 撤销放进：这几条从这个分类里拿出来。回拿出来的那几条
    func take(_ items: [Int64], from category: Int64) throws -> [Int64] {
        try database.transaction {
            var changed: [Int64] = []
            for item in items {
                try database.execute("DELETE FROM item_categories WHERE category_id = ? AND item_id = ?", [.integer(category), .integer(item)])
                if try database.rows("SELECT changes()")[0][0].integer == 1 { changed.append(item) }
            }
            return changed
        }
    }

    // MARK: - 核对

    /// 头尾的空白去掉；提示词的分类也用它（PromptChanges）
    static func checked(_ name: String) throws -> String {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw Problem.emptyName }
        guard name.count <= CategoryAPI.maxName else { throw Problem.longName }
        return name
    }

    private func requireExists(_ id: Int64) throws {
        guard try !database.rows("SELECT 1 FROM categories WHERE id = ?", [.integer(id)]).isEmpty else { throw Problem.missing }
    }

    /// 同一套、同一层里没有别的叫这个名字（parent：在哪个分类下面，最上层是 nil）。不同的上一层下面可以同名：「提示词 › 写作」「Skill › 写作」（待定第 150 张）
    func requireFree(_ name: String, under parent: Int64?, in source: String?, except id: Int64?) throws {
        let others = try database.rows("SELECT 1 FROM categories WHERE name = ? AND COALESCE(parent_id, 0) = ? AND source IS ? AND id != ?",
                                       [.text(name), .integer(parent ?? 0), source.map { .text($0) } ?? .null, .integer(id ?? 0)])
        guard others.isEmpty else { throw Problem.taken(name, under: try parent.flatMap { try one($0).name }) }
    }
}
