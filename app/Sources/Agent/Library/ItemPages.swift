import Foundation
import Shared

// 窗口的列表按段取（规格「列表与规模」，WindowAPI.items）：按保存时间从新到旧排，同一刻存的编号大的在前。
// 几十万条也不一次全读出来：每次只取一段，告诉窗口这一段排在第几、一共几条；时间轴要的条数用一条按时间分段的查询数出来。
// 条件都写成「保存时间的一个范围 ＋ 同一刻再比编号」，好让按保存时间排的索引直接找到那一段，不从头翻。
// 只要未读、标星的（Scope.filter，第 12 张工单）：条件写死在 SQL 里，和核心库那两个只收这一类的索引一字不差，SQLite 才用得上。
// 只要一个分类里的（Scope.category，第 13 张工单）：再加一句「编号在这个分类里」，照样顺着保存时间的索引取一段。
// 只要一个作者的（Scope.author，第 14 张工单）：作者页按发布时间排（规格「资料库」），用来源＋作者＋发布时间的索引；
// 排序用的时间（order）换成发布时间，取一段、数第几条、时间轴分段都照它。
// 废纸篓（Scope.trash，第 15 张工单）：平时都不要废纸篓里的；只要废纸篓里的走只收它们的索引，归档的（Scope.archived）也走它。
// 搜索（Scope.search，第 18 张工单）：几个词都要有（ItemSearch 定每个词怎么找）、收藏时间在一段里；照样按保存时间从新到旧（作者也写了时也是：
// 那是搜索结果，不是作者页）。有词时不数一共几条（total 是 nil）：常见的词数一遍要几百毫秒，「共几条」另外用 counts 数，不挡第一屏。
// 一个来源（或全部）里不在废纸篓的（Scope.tallied，第 1 段第 42 张）：一共几条、排第几、时间轴每段几条从每 15 分钟的小表加（ItemSlots），
// 不把比它新的几十万条数一遍；只要未读、标星、一个分类、一个作者、废纸篓里的、搜索的照旧一条条数（这些本来就少）。
final class ItemPages {
    /// 要哪一些：哪个来源（nil 是全部）、只要哪一类（nil 是全部）、只要哪个分类里的（nil 是不管分类）、只要哪个作者的（nil 是不管作者）
    struct Scope: Equatable {
        var source: String?
        var filter: WindowAPI.Filter?
        var category: Int64?
        /// 尚未归类（?category=none，待定第 31 张）：只要一个分类都没进的；和 category 不一起写
        var unsorted: Bool
        var author: String?
        /// true 只要废纸篓里的，false 只要不在废纸篓里的
        var trash: Bool
        /// 只要归档的（GitHub这条线第 14 张）；和 trash 不一起写
        var archived: Bool
        /// 搜索：nil 是不搜
        var search: Search?
        /// 只要能给其他 AI 看的（知识库第 07 张）
        var open: Bool
        /// 按文件名排（?order=name，文件列表；ItemPages+Names.swift）；不写是按时间
        var byName: Bool

        init(source: String?, filter: WindowAPI.Filter? = nil, category: Int64? = nil, unsorted: Bool = false, author: String? = nil, trash: Bool = false,
             archived: Bool = false, search: Search? = nil, open: Bool = false, byName: Bool = false) {
            self.source = source
            self.filter = filter
            self.category = category
            self.unsorted = unsorted
            self.author = author
            self.trash = trash
            self.archived = archived
            self.search = search
            self.open = open
            self.byName = byName
        }

        /// 按哪个时间排：作者页按发布时间，别的（搜索结果也是）按保存时间。只会是这两个栏名之一，不拼外部值
        var order: String { author == nil || search != nil ? "saved_at" : "published_at" }

        /// 几条能从每 15 分钟的小表加（ItemSlots）：一个来源（或全部）里不在废纸篓的，不挑未读、标星、分类、作者，不搜
        var tallied: Bool { filter == nil && category == nil && !unsorted && author == nil && !trash && !archived && !open && search == nil }

        /// 一个分类都没进（尚未归类；侧栏那一行的数 ItemMarks.tallies 也用它）
        static let unsortedSQL = "id NOT IN (SELECT item_id FROM item_categories)"

        /// 有来源时直接等值匹配，让来源＋保存时间索引能定位范围；可空参数的 OR 会让 SQLite 扫描时间索引再逐行过滤。
        /// 几种固定写法都不把外部值拼进 SQL；没写来源仍是全部
        var sql: String {
            let place = archived ? "trashed_at IS NOT NULL AND archived IS NOT NULL"
                : trash ? "trashed_at IS NOT NULL AND archived IS NULL" : "trashed_at IS NULL"
            var parts = [source == nil ? "1" : "source = ?", place]
            if author != nil { parts.append("author_id = ?") }
            if category != nil { parts.append("id IN (SELECT item_id FROM item_categories WHERE category_id IN (\(ItemCategories.withChildrenSQL)))") }
            if unsorted { parts.append(Self.unsortedSQL) }
            if open { parts.append("withheld = 0") }
            switch filter {
            case nil: break
            case .unread: parts.append("read_state = 'unread'")
            case .starred: parts.append("starred = 1")
            }
            if search?.from != nil { parts.append("saved_at >= ?") }
            if search?.to != nil { parts.append("saved_at < ?") }
            return parts.joined(separator: " AND ")
        }

        /// 和 sql 里的问号一样的顺序：来源、作者、分类、收藏时间从、到
        var values: [SQLite.Value] {
            (source.map { [.text($0)] } ?? []) + (author.map { [.text($0)] } ?? []) + (category.map { [.integer($0)] } ?? [])
                + [search?.from, search?.to].compactMap { $0.map { .text(CoreDatabase.timestamp(milliseconds: $0)) } }
        }
    }

    /// 搜什么：这几个词都要有（ItemSearch.words 拆好的），收藏时间在 from（含）到 to（不含）之间（毫秒，不写是不管）
    struct Search: Equatable {
        var words: [String]
        var from: Int64?
        var to: Int64?

        init(words: [String] = [], from: Int64? = nil, to: Int64? = nil) {
            self.words = words
            self.from = from
            self.to = to
        }
    }

    /// 照 Scope 写好的 WHERE（连同搜索的词）和排序用的时间：一次取一段只写一回（词怎么找要先查一下索引）。
    /// 有词时取一段和数几条的写法不一样（ItemSearch.condition）：sql 是数的，listSQL 是从新往旧取一段的。
    /// 规模检查（SearchScaleTests）直接拿它查出全部命中的，和逐条比对的对答案
    struct Clause {
        var order: String
        var sql: String
        var values: [SQLite.Value]
        var listSQL: String
        var listValues: [SQLite.Value]
    }

    /// 一段从哪里开始取
    enum Position: Equatable {
        case newest
        /// 比这一条早的
        case before(Int64)
        /// 比这一条晚、挨着它的
        case after(Int64)
        /// 以这一条为中心
        case around(Int64)
        /// 这一刻（毫秒）以前存的
        case until(Int64)
    }

    /// 排序用的那一对：排序用的时间（保存时间，作者页是发布时间）、编号
    private struct Key {
        var at: String
        var id: Int64
    }

    let database: SQLite
    private let previews: ItemPreviews
    private let categories: ItemCategories
    private let search: ItemSearch
    private let slots: ItemSlots

    init(_ database: SQLite, previews: ItemPreviews, categories: ItemCategories, search: ItemSearch, slots: ItemSlots) {
        self.database = database
        self.previews = previews
        self.categories = categories
        self.search = search
        self.slots = slots
    }

    /// 这个范围里的全部编号（搜索第 05 张：按意思搜先照范围过一遍再挑最像的，范围小时也挑得满）；搜索的词不管，收藏时间照管
    func ids(in scope: Scope) throws -> Set<Int64> {
        var ids = Set<Int64>()
        try database.each("SELECT id FROM items WHERE \(scope.sql)", scope.values) { row in
            if let id = row[0].integer { ids.insert(id) }
        }
        return ids
    }

    /// 取一段；位置用的那一条已经没有了是 nil
    func page(_ scope: Scope, at position: Position, limit: Int) throws -> WindowAPI.Page? {
        if scope.byName { return try namedPage(scope, at: position, limit: limit) }
        let clause = try self.clause(scope)
        // 有词时不数（见最上面）；空的一段要摆在最后时还是得数
        let counted = scope.search?.words.isEmpty == false ? nil : try count(scope, clause)
        let total = { try counted ?? self.count(scope, clause) }
        let items: [WindowAPI.Item]
        let emptyStart: () throws -> Int
        switch position {
        case .newest:
            items = try older(than: nil, including: false, clause, limit: limit)
            emptyStart = { 0 }
        case .before(let id):
            guard let key = try key(of: id, clause) else { return nil }
            items = try older(than: key, including: false, clause, limit: limit)
            emptyStart = total
        case .after(let id):
            guard let key = try key(of: id, clause) else { return nil }
            items = try newer(than: key, clause, limit: limit)
            emptyStart = { 0 }
        case .around(let id):
            guard let key = try key(of: id, clause) else { return nil }
            // 前面一半、这一条和后面的；一头不够时另一头多取，凑满一段
            var above = try newer(than: key, clause, limit: (limit - 1) / 2)
            let below = try older(than: key, including: true, clause, limit: limit - above.count)
            if above.count + below.count < limit { above = try newer(than: key, clause, limit: limit - below.count) }
            items = above + below
            emptyStart = { 0 }
        case .until(let moment):
            // 编号比谁都小：同一刻的一条都不算进来，只要更早的
            items = try older(than: Key(at: CoreDatabase.timestamp(milliseconds: moment), id: .min), including: false, clause, limit: limit)
            emptyStart = total
        }
        // 用库里存的那串时间去数：拿日期再写回成文字，毫秒有时少一（.004 写成 .003），会差一。最新的一段不用数（搜常见的词时数一回也要几十毫秒）
        let start = position == .newest ? 0 : try items.first.flatMap { try key(of: $0.id, clause) }.map { try countNewer(than: $0, scope, clause) } ?? emptyStart()
        return WindowAPI.Page(items: try withSnippets(items, scope.search?.words ?? []), start: start, total: counted)
    }

    /// 关键词搜索时每条带上搜到的那句（ItemSearch.snippet；作者名字、@账号那两行不算）
    func withSnippets(_ items: [WindowAPI.Item], _ words: [String]) throws -> [WindowAPI.Item] {
        guard !words.isEmpty, !items.isEmpty else { return items }
        let bodies = try search.bodies(items.map(\.id))
        return items.map { item in
            var item = item
            item.snippet = bodies[item.id].flatMap { ItemSearch.snippet(of: $0, words: words, skipping: [item.authorName, "@" + item.authorHandle]) }
            return item
        }
    }

    /// 按编号要几条，照列表的顺序（从新到旧）；已经没有了的不在里面
    func lookup(_ ids: [Int64]) throws -> [WindowAPI.Item] {
        guard !ids.isEmpty else { return [] }
        let marks = Array(repeating: "?", count: ids.count).joined(separator: ", ")
        return try items("WHERE id IN (\(marks)) ORDER BY saved_at DESC, id DESC", ids.map { .integer($0) })
    }

    /// 一共几条、最近和最早的时间，和 edges（毫秒，从早到晚）夹出来的每一段里各几条；时间是排序用的那个（作者页是发布时间）
    func counts(_ scope: Scope, edges: [Int64]) throws -> WindowAPI.Counts {
        let clause = try self.clause(scope)
        let at = clause.order
        if scope.tallied {
            // 最近、最早的各取一条（顺着来源＋保存时间的索引，一下就到），一共几条、每段几条从小表加
            let newest = try database.rows("SELECT \(at) FROM items WHERE \(clause.sql) ORDER BY \(at) DESC LIMIT 1", clause.values).first?[0].text
            let oldest = try database.rows("SELECT \(at) FROM items WHERE \(clause.sql) ORDER BY \(at) ASC LIMIT 1", clause.values).first?[0].text
            return WindowAPI.Counts(total: try slots.count(source: scope.source), newest: newest.flatMap(CoreDatabase.date(from:)),
                                    oldest: oldest.flatMap(CoreDatabase.date(from:)), counts: try slots.counts(source: scope.source, edges: edges))
        }
        let summary = try database.rows("SELECT COUNT(*), MAX(\(at)), MIN(\(at)) FROM items WHERE \(clause.sql)", clause.values)[0]
        var counts: [Int] = []
        if edges.count >= 2 {
            // 一条查询数完：每一段一行（第几段、从、到），各自在按这个时间排的索引里数那一段
            let segments = (0..<edges.count - 1).map { _ in "(?, ?, ?)" }.joined(separator: ", ")
            var values: [SQLite.Value] = []
            for index in 0..<edges.count - 1 {
                values += [.integer(Int64(index)), .text(CoreDatabase.timestamp(milliseconds: edges[index])),
                           .text(CoreDatabase.timestamp(milliseconds: edges[index + 1]))]
            }
            let sql = """
                WITH segments(i, low, high) AS (VALUES \(segments))
                SELECT (SELECT COUNT(*) FROM items WHERE \(at) >= low AND \(at) < high AND \(clause.sql)) FROM segments ORDER BY i
                """
            counts = try database.rows(sql, values + clause.values).map { Int($0[0].integer ?? 0) }
        }
        return WindowAPI.Counts(total: Int(summary[0].integer ?? 0), newest: summary[1].text.flatMap(CoreDatabase.date(from:)),
                                oldest: summary[2].text.flatMap(CoreDatabase.date(from:)), counts: counts)
    }

    /// 搜索的词接在 Scope 的条件后面
    func clause(_ scope: Scope) throws -> Clause {
        guard let words = try search.condition(scope.search?.words ?? []) else {
            return Clause(order: scope.order, sql: scope.sql, values: scope.values, listSQL: scope.sql, listValues: scope.values)
        }
        return Clause(order: scope.order, sql: scope.sql + " AND " + words.count.sql, values: scope.values + words.count.values,
                      listSQL: scope.sql + " AND " + words.list.sql, listValues: scope.values + words.list.values)
    }

    // MARK: - 几种取法

    /// 比 key 早的（including：连 key 那一条也要），从新到旧；key 是 nil 从最新的取
    private func older(than key: Key?, including: Bool, _ clause: Clause, limit: Int) throws -> [WindowAPI.Item] {
        let at = clause.order
        guard let key else {
            return try items("WHERE \(clause.listSQL) ORDER BY \(at) DESC, id DESC LIMIT ?", clause.listValues + [.integer(Int64(limit))])
        }
        let id = including ? "id <= ?" : "id < ?"
        return try items("WHERE \(at) <= ? AND (\(at) < ? OR \(id)) AND \(clause.listSQL) ORDER BY \(at) DESC, id DESC LIMIT ?",
                         [.text(key.at), .text(key.at), .integer(key.id)] + clause.listValues + [.integer(Int64(limit))])
    }

    /// 比 key 晚、挨着它的 limit 条，照列表的顺序（从新到旧）
    private func newer(than key: Key, _ clause: Clause, limit: Int) throws -> [WindowAPI.Item] {
        guard limit > 0 else { return [] }
        let at = clause.order
        return try items("WHERE \(at) >= ? AND (\(at) > ? OR id > ?) AND \(clause.listSQL) ORDER BY \(at) ASC, id ASC LIMIT ?",
                         [.text(key.at), .text(key.at), .integer(key.id)] + clause.listValues + [.integer(Int64(limit))]).reversed()
    }

    /// 比 key 晚的有几条：key 那一条排第几。能用小表的：和它同一格里比它晚的一条条数，往后的整格从小表加
    private func countNewer(than key: Key, _ scope: Scope, _ clause: Clause) throws -> Int {
        let at = clause.order
        var bound = "", values: [SQLite.Value] = [], later = 0
        if scope.tallied {
            let next = try slots.slot(of: key.at) + 1
            bound = " AND \(at) < ?"
            values = [.text(CoreDatabase.timestamp(milliseconds: next * ItemSlots.size))]
            later = try slots.count(source: scope.source, from: next * ItemSlots.size)
        }
        let rows = try database.rows("SELECT COUNT(*) FROM items WHERE \(at) >= ? AND (\(at) > ? OR id > ?)\(bound) AND \(clause.sql)",
                                     [.text(key.at), .text(key.at), .integer(key.id)] + values + clause.values)
        return Int(rows[0][0].integer ?? 0) + later
    }

    private func count(_ scope: Scope, _ clause: Clause) throws -> Int {
        if scope.tallied { return try slots.count(source: scope.source) }
        return Int(try database.rows("SELECT COUNT(*) FROM items WHERE \(clause.sql)", clause.values)[0][0].integer ?? 0)
    }

    private func key(of id: Int64, _ clause: Clause) throws -> Key? {
        guard let at = try database.rows("SELECT \(clause.order) FROM items WHERE id = ?", [.integer(id)]).first?[0].text else { return nil }
        return Key(at: at, id: id)
    }

    // MARK: - 读成列表里的一条

    /// 第一条翻过的（第 23 张工单），lead 是它的译文、标 translated
    func items(_ rest: String, _ values: [SQLite.Value]) throws -> [WindowAPI.Item] {
        let items = try database.rows("""
            SELECT id, source, url, author_handle, COALESCE(lead_translated, lead), saved_at, published_at, needs_completion, read_state, starred, author_id,
                   trashed_at IS NOT NULL, lead_translated IS NOT NULL, source_id, archived, withheld FROM items \(rest)
            """, values).map { row in
            guard let id = row[0].integer, let source = row[1].text, let url = row[2].text, let handle = row[3].text, let lead = row[4].text,
                  let saved = row[5].text.flatMap(CoreDatabase.date(from:)), let published = row[6].text.flatMap(CoreDatabase.date(from:)) else {
                throw SQLite.Failure(description: "核心库里第 \(row[0].integer ?? 0) 条收藏这一行坏了")
            }
            var item = WindowAPI.Item(id: id, source: source, url: url, authorHandle: handle, lead: lead, savedAt: saved, publishedAt: published,
                                      authorId: row[10].text ?? "", needsCompletion: row[7].integer == 1, read: row[8].text == "read",
                                      starred: row[9].integer == 1, trashed: row[11].integer == 1, translated: row[12].integer == 1)
            item.sourceId = row[13].text
            item.withheld = row[15].integer == 1
            item.archived = row[14].text.flatMap(TrashAPI.Why.init(rawValue:))
            return item
        }
        let filed = try categories.of(items.map(\.id)), byAI = try categories.filing.byAI(items.map(\.id))
        let maybe = try categories.filing.maybe(items.filter { !$0.trashed && filed[$0.id] == nil }.map(\.id))
        let reasons = try ReasonRecords(database: database).of(items.map(\.id))
        let files = try LocalFileRecords(database).facts(of: items.map(\.id))
        let enriched = try previews.enrich(items.map { item in
            var item = item
            item.file = files[item.id].map {
                WindowAPI.File(name: $0.name, ext: LocalFileRecord.kindText($0.name), size: LocalFileRecord.sizeText($0.bytes), pages: $0.pages)
            }
            item.categories = filed[item.id] ?? []
            if let ai = byAI[item.id] { item.aiCategories = item.categories.filter(ai.contains) }
            item.maybeCategories = maybe[item.id] ?? []
            item.reasons = reasons[item.id] ?? []
            return item
        })
        // 文件的那一句跟着文件那几样走（网页读 file.summary；summary 是文章那一行的）
        return enriched.map { item in
            guard item.file != nil else { return item }
            var item = item
            item.file?.summary = item.summary
            item.summary = nil
            return item
        }
    }
}
