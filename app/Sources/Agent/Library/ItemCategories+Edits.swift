import Foundation

// 助手替用户改分类（助手第 07 张，docs/adr/0028）：每一处记下够撤回去、够再改一次的样子（Edit）。过几天、重开以后还要撤，编号可能已经给了别人
// （核心库的编号会被再用），所以记着的分类带上建它的时间，照两样一起认（Place）。
extension ItemCategories {
    /// 记着的一个分类
    struct Place: Codable, Equatable, Hashable, Sendable {
        var id: Int64
        var name: String
        /// 在哪个分类下面，那时候叫什么；最上层的没有
        var up: String?
        var born: String

        /// 「AI › 教程」
        var path: String { up.map { "\($0) › \(name)" } ?? name }
    }

    /// 一条收藏从几类里拿出来、放进几类
    struct Refiled: Codable, Equatable, Sendable {
        /// at 是原来什么时候放进去的，by 是哪个模型放的（用户自己放的没有）
        struct Out: Codable, Equatable, Sendable {
            var place: Place
            var at: String
            var by: FilingRecords.Kept.Mark?
        }
        /// refused 是用户以前把它从这一类移出去的时间
        struct Into: Codable, Equatable, Sendable {
            var place: Place
            var refused: String?
        }
        var out: [Out] = []
        var into: [Into] = []
        /// 放进去的是哪个模型挑的；用户点名放哪的没有
        var by: String?
        var isEmpty: Bool { out.isEmpty && into.isEmpty }
    }

    /// 并进另一类：原来的样子（连小类），和新放进那一类的几条（以前移出去过的写着时间）
    struct Merged: Codable, Equatable, Sendable {
        var snapshot: Snapshot
        var into: Place
        var moved: [Int64: String?]
    }

    /// 挪到别的分类下面；order 是挪以前这一套的先后
    struct Moved: Codable, Equatable, Sendable {
        var place: Place
        var from: Place?
        var to: Place?
        var order: [Int64]
    }

    // MARK: - 认

    func place(_ id: Int64) throws -> Place {
        guard let row = try database.rows("""
            SELECT name, created_at, (SELECT name FROM categories up WHERE up.id = categories.parent_id) FROM categories WHERE id = ?
            """, [.integer(id)]).first, let name = row[0].text, let born = row[1].text else { throw Problem.missing }
        return Place(id: id, name: name, up: row[2].text, born: born)
    }

    /// 记着的那个分类现在是几号：改了名的照编号认，删了又放回来、换了号的照名字认。没有了的是 nil
    func now(_ place: Place) throws -> Int64? {
        try database.rows("SELECT id FROM categories WHERE created_at = ?1 AND (id = ?2 OR name = ?3) ORDER BY id = ?2 DESC LIMIT 1",
                          [.text(place.born), .integer(place.id), .text(place.name)]).first?[0].integer
    }

    /// 这一条在哪几类里，什么时候放进去的
    func homes(of item: Int64) throws -> [Int64: String] {
        try database.rows("SELECT category_id, added_at FROM item_categories WHERE item_id = ?", [.integer(item)]).reduce(into: [:]) { homes, row in
            if let id = row[0].integer, let at = row[1].text { homes[id] = at }
        }
    }

    /// 每一类直接放着几条（不连小类，不算废纸篓里的）；一条都没有的不写
    func counts() throws -> [Int64: Int] {
        try database.rows("""
            SELECT category_id, COUNT(*) FROM item_categories JOIN items ON items.id = item_id WHERE trashed_at IS NULL GROUP BY category_id
            """).reduce(into: [:]) { counts, row in if let id = row[0].integer { counts[id] = Int(row[1].integer ?? 0) } }
    }

    // MARK: - 收藏放在哪几类

    /// 本来就不在的不用拿、本来就在的不用放；一样都没动的回空的。放在一笔里调
    func refile(_ item: Int64, out: [Int64], into: [Int64], by model: String?, at time: Date) throws -> Refiled {
        let homes = try homes(of: item), stamp = SQLite.Value.text(CoreDatabase.timestamp(time)), this = SQLite.Value.integer(item)
        var done = Refiled(by: model)
        // 先放的先说
        for (id, at) in homes.filter({ out.contains($0.key) }).sorted(by: { ($0.value, $0.key) < ($1.value, $1.key) }) {
            done.out.append(try leaving(item, id, at))
            try database.execute("DELETE FROM item_categories WHERE category_id = ? AND item_id = ?", [.integer(id), this])
            try filing.refuse(item, in: id, at: time)
        }
        for id in into where homes[id] == nil {
            try requireSame(try one(id), [item])
            let refused = try database.rows("SELECT refused_at FROM filing_refusals WHERE category_id = ? AND item_id = ?", [.integer(id), this]).first
            try filing.claim(item, in: id)
            try database.execute("INSERT INTO item_categories (category_id, item_id, added_at) VALUES (?, ?, ?)", [.integer(id), this, stamp])
            if let model {
                try database.execute("INSERT OR REPLACE INTO ai_filings (category_id, item_id, model, filed_at) VALUES (?, ?, ?, ?)",
                                     [.integer(id), this, .text(model), stamp])
            }
            done.into.append(.init(place: try place(id), refused: refused?[0].text))
        }
        return done
    }

    /// 从一类里拿出来要记的：哪一类、什么时候放的、哪个模型放的
    func leaving(_ item: Int64, _ id: Int64, _ at: String) throws -> Refiled.Out {
        let mark = try database.rows("SELECT model, filed_at FROM ai_filings WHERE category_id = ? AND item_id = ?", [.integer(id), .integer(item)]).first
        let by = mark.flatMap { row in row[0].text.flatMap { model in row[1].text.map { FilingRecords.Kept.Mark(model: model, at: $0) } } }
        return .init(place: try place(id), at: at, by: by)
    }

    /// 退回去。现在不是改完那时候的样子（用户又动过、分类没了）回 false，什么都不动
    func undo(_ done: Refiled, of item: Int64) throws -> Bool {
        let homes = try homes(of: item), this = SQLite.Value.integer(item)
        let into = try done.into.map { try now($0.place) }, out = try done.out.map { try now($0.place) }
        guard into.allSatisfy({ $0.map { homes[$0] != nil } ?? false }), out.allSatisfy({ $0.map { homes[$0] == nil } ?? false }) else { return false }
        for (id, one) in zip(into.compactMap(\.self), done.into) {
            try database.execute("DELETE FROM item_categories WHERE category_id = ? AND item_id = ?", [.integer(id), this])
            try database.execute("DELETE FROM ai_filings WHERE category_id = ? AND item_id = ?", [.integer(id), this])
            if let refused = one.refused { try setRefused(refused, item, in: id) }
        }
        for (id, one) in zip(out.compactMap(\.self), done.out) {
            try filing.claim(item, in: id)
            _ = try putting([item: one.at], into: id)
            if let by = one.by { try filing.putBack(.init(byAI: [item: by]), into: id) }
        }
        return true
    }

    private func setRefused(_ at: String, _ item: Int64, in category: Int64) throws {
        try filing.putBack(.init(refused: [item: at]), into: category)
    }

    // MARK: - 分类自己

    /// 并进另一类：连小类里的一起搬过去，原来那个（连小类）删掉。用户自己放的照旧算用户放的
    func merge(_ id: Int64, into: Int64, at time: Date) throws -> Merged {
        let snapshot = try snapshot(id, children: true), all = [snapshot] + snapshot.children
        guard into != id, !snapshot.children.contains(where: { $0.id == into }) else { throw Problem.missing }
        guard try one(into).source == snapshot.source else { throw Problem.otherSet }
        let target = try place(into), had = try addedAt(category: into, items: nil), refused = try filing.kept(in: into).refused
        var members: [Int64: String] = [:], marks: [Int64: FilingRecords.Kept.Mark] = [:]
        for one in all {
            members.merge(one.members) { min($0, $1) }
            for (item, mark) in one.filing.byAI where one.members[item] != nil { marks[item] = mark }
        }
        // 有一处是用户放的，就算用户放的
        for one in all { for item in one.members.keys where one.filing.byAI[item] == nil { marks[item] = nil } }
        members = members.filter { had[$0.key] == nil }
        _ = try removing(id, children: true)
        for item in members.keys { try filing.claim(item, in: into) }
        let moved = try putting(members, into: into)
        try filing.putBack(.init(byAI: marks.filter { members[$0.key] != nil }), into: into)
        return Merged(snapshot: snapshot, into: target, moved: Dictionary(uniqueKeysWithValues: moved.map { ($0, refused[$0]) }))
    }

    /// 分开：搬过去的拿回来，原来那个照原样放回。那以后又从那一类里拿走的，不替它放回。回变了的那几条；并进去的那一类没了是 nil
    func undo(_ done: Merged) throws -> [Int64]? {
        guard let into = try now(done.into) else { return nil }
        let still = Set(try addedAt(category: into, items: Array(done.moved.keys)).keys)
        for (item, refused) in done.moved where still.contains(item) {
            try database.execute("DELETE FROM item_categories WHERE category_id = ? AND item_id = ?", [.integer(into), .integer(item)])
            try database.execute("DELETE FROM ai_filings WHERE category_id = ? AND item_id = ?", [.integer(into), .integer(item)])
            if let refused { try setRefused(refused, item, in: into) }
        }
        let back = try putBack(done.snapshot.without(Set(done.moved.keys).subtracting(still))).changed
        return back + still.subtracting(back)
    }

    /// 挪到 parent 下面（nil 是最上层）；本来就在那儿的是 nil
    func moving(_ id: Int64, under parent: Int64?) throws -> Moved? {
        let one = try one(id)
        guard one.parent != parent else { return nil }
        let was = try place(id), from = try one.parent.map(place), order = try all().filter { $0.source == one.source }.map(\.id)
        _ = try move(id, under: parent)
        return Moved(place: was, from: from, to: try parent.map(place), order: order)
    }

    /// 挪回去；别的分类一个没多没少的，先后也照原来的。又被挪过的、原来那个大类没了的回 false
    func undo(_ done: Moved) throws -> Bool {
        guard let id = try now(done.place), try one(id).parent == done.to.flatMap({ try now($0) }) else { return false }
        let from = try done.from.map { try now($0) }
        if case .some(nil) = from { return false }
        _ = try move(id, under: from ?? nil)
        let set = try one(id).source
        if Set(try all().filter { $0.source == set }.map(\.id)) == Set(done.order) { _ = try order(done.order) }
        return true
    }
}
