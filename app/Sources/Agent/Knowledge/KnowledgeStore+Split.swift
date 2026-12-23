import Foundation

/// 拆好了一份（后台排着的拆解那一步交来）。原话回全文里逐句核对，原文里没有的不收：一句说法的原话全没了，这句说法也不收。
/// 再拆一回时和上回的一份份对上：是同一份的号不变，用户改过的字、标的星、长到树上的几句都还在；
/// 上回有、这回没有的，用户动过、撑着树上的话的留着，别的收起来。整份都移出去过的，再拆就是用户要它回来。
extension KnowledgeStore {
    /// stats：这一刻多少人看过、存了，记在这条收藏上
    func split(_ split: Knowledge.Split, item: Int64, text: KnowledgeText, stats: Knowledge.Item.Stats? = nil,
               at: Date) throws -> (reply: Knowledge.SplitReply, turn: KnowledgeTurn) {
        guard try directions.file(split.direction) != nil else { throw Rejection(status: 404, message: "这个拆解方向已经不在了") }
        guard !split.entries.isEmpty || split.none?.isEmpty == false else { throw Rejection(status: 400, message: "没有条目，也没说为什么没有可拆的") }
        guard split.entries.allSatisfy({ !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            throw Rejection(status: 400, message: "有一份条目没写标题")
        }
        var reply = Knowledge.SplitReply(entries: [], claims: [], refused: [])
        let turn = try turn(.ai, at: at, model: split.model) { turn in
            let kept = try enroll(item)
            try recheck(kept, text)
            reply = try KnowledgeSplitting(turn, split, kept, text).run()
            try database.execute("""
                INSERT INTO kb_splits (item, direction, direction_version, text_version, model, at, none) VALUES (?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT (item, direction) DO UPDATE SET direction_version = excluded.direction_version, text_version = excluded.text_version,
                  model = excluded.model, at = excluded.at, none = excluded.none
                """, [.integer(kept), .text(split.direction), .text(split.directionVersion), .text(split.textVersion), .text(split.model), .text(turn.stamp),
                      split.entries.isEmpty ? .text(split.none ?? "") : .null])
            try database.execute("UPDATE kb_items SET filed = NULL, views = ?, saves = ? WHERE id = ?",
                                 [stats?.views, stats?.saves].map { $0.map { .integer(Int64($0)) } ?? .null } + [.integer(kept)])
        }
        return (reply, turn)
    }

    /// 原文变过以后，这条收藏的原话照现在的全文再对一遍：还在、字改了、没有了，各记清楚。对过这一版的不再对。
    /// 这几格跟着原文走，不算谁改的，不记进那一回里
    func recheck(_ item: Int64, _ text: KnowledgeText) throws {
        guard try database.rows("SELECT checked FROM kb_items WHERE id = ?", [.integer(item)]).first?[0].text != text.version else { return }
        let finder = QuoteFinder(text.quotable)
        for (table, filter) in [("kb_entries", "item = ?"), ("kb_sayings", "entry IN (SELECT id FROM kb_entries WHERE item = ?)")] {
            for row in try database.rows("SELECT id, quotes FROM \(table) WHERE \(filter)", [.integer(item)]) {
                guard let old = Self.read([KeptQuote].self, row[1]), !old.isEmpty else { continue }
                let new = old.map { quote in
                    let found = finder.find(quote.text, before: quote.before, after: quote.after)
                    var quote = quote
                    (quote.state, quote.now) = (found.state == .found ? nil : found.state, found.now)
                    return quote
                }
                if new != old { try database.execute("UPDATE \(table) SET quotes = ? WHERE id = ?", [try Self.json(new), row[0]]) }
            }
        }
        try database.execute("UPDATE kb_items SET checked = ? WHERE id = ?", [.text(text.version), .integer(item)])
    }

    /// 这几条收藏里，原文动过、原话还没照新的对过的（kb_items 的编号和收藏的编号）
    func unchecked(_ filter: String, _ values: [SQLite.Value]) throws -> [(kept: Int64, item: Int64)] {
        try database.rows("SELECT DISTINCT k.id, k.item_id FROM kb_items k \(filter) AND k.checked IS NULL AND k.item_id IS NOT NULL", values)
            .compactMap { row in row[0].integer.flatMap { kept in row[1].integer.map { (kept, $0) } } }
    }
}

private final class KnowledgeSplitting {
    /// 这回的一份：核对过、短栏长栏分好了
    private struct Fresh {
        let title: String
        let summary: String
        let stake: String?
        let fields: [Knowledge.Field]
        let body: String
        let media: [KeptMedia]
        let quotes: [KeptQuote]
        let claims: [(claim: Knowledge.Split.Claim, quotes: [KeptQuote])]
        /// 拿来认是不是同一份：标题、引过的话、头一个网址
        var said: [String] { (quotes + claims.flatMap(\.quotes)).map { KnowledgeSplitting.squeezed($0.text) } }
    }

    private struct Old {
        let id: String
        let row: OwnedRow
        let said: [String]
        var removed: Bool { row.has("removed_at") }
    }

    private let turn: KnowledgeTurn
    private let split: Knowledge.Split
    private let item: Int64
    private let text: KnowledgeText
    private let finder: QuoteFinder
    private var database: SQLite { turn.database }
    private var refused: [Knowledge.SplitReply.Refused] = []
    private var claims: [String] = []

    init(_ turn: KnowledgeTurn, _ split: Knowledge.Split, _ item: Int64, _ text: KnowledgeText) {
        (self.turn, self.split, self.item, self.text) = (turn, split, item, text)
        finder = QuoteFinder(text.quotable)
    }

    func run() throws -> Knowledge.SplitReply {
        let fresh = split.entries.map(checked)
        var old = try before()
        let back = !old.isEmpty && old.allSatisfy(\.removed)
        let pairs = Self.pairs(fresh, old)
        var ids: [String] = []
        for (index, entry) in fresh.enumerated() {
            let there = pairs[index].map { old[$0] }
            ids.append(try write(entry, at: index, over: there, back: back))
        }
        let used = Set(pairs.values)
        old = old.enumerated().filter { !used.contains($0.offset) }.map(\.element)
        for entry in old where !entry.removed { try retire(entry) }
        return .init(entries: ids, claims: claims, refused: refused)
    }

    // MARK: - 核对

    private func checked(_ entry: Knowledge.Split.Entry) -> Fresh {
        var fields: [Knowledge.Field] = [], body = entry.body.trimmingCharacters(in: .whitespacesAndNewlines)
        for field in entry.fields {
            let name = field.name.trimmingCharacters(in: .whitespacesAndNewlines), text = field.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, !text.isEmpty, !fields.contains(where: { $0.name == name }) else { continue }
            // 短栏只放得下一行四十个字，长的写进正文
            if text.count <= Knowledge.Field.limit, !text.contains(where: \.isNewline) { fields.append(.init(name: name, text: text)) } else {
                body += (body.isEmpty ? "" : "\n\n") + "## \(name)\n\n\(text)"
            }
        }
        let media = (entry.media ?? []).compactMap { one in
            text.media.first { $0.kind == one.kind && $0.n == one.n }.map { KeptMedia(kind: $0.kind, n: $0.n, url: $0.url, cover: $0.cover) }
        }
        let claims = entry.claims.compactMap { claim -> (Knowledge.Split.Claim, [KeptQuote])? in
            let found = claim.quotes.compactMap(kept)
            guard found.isEmpty else {
                for quote in claim.quotes where kept(quote) == nil { refused.append(.init(text: quote, why: Self.missing)) }
                return (claim, found)
            }
            refused.append(.init(text: claim.text, why: claim.quotes.isEmpty ? "没引原话" : Self.missing))
            return nil
        }
        let quotes = entry.quotes.compactMap { quote -> KeptQuote? in
            if let found = kept(quote) { return found }
            refused.append(.init(text: quote, why: Self.missing))
            return nil
        }
        let stake = entry.stake?.trimmingCharacters(in: .whitespacesAndNewlines)
        return .init(title: entry.title.trimmingCharacters(in: .whitespacesAndNewlines), summary: entry.summary.trimmingCharacters(in: .whitespacesAndNewlines),
                     stake: stake?.isEmpty == false ? stake : nil, fields: fields, body: body, media: media, quotes: quotes, claims: claims)
    }

    private static let missing = "原文里找不到这句原话"

    /// 原文里的那一句（空白、标点照原文的）；AI 在外面多包了一对引号的，去掉再找
    private func kept(_ quote: String) -> KeptQuote? {
        let quote = quote.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !quote.isEmpty else { return nil }
        var place = finder.exact(quote)
        if place == nil, quote.count > 2, let pair = ["「」", "“”", "\"\"", "『』", "‘’"].first(where: { quote.first == $0.first && quote.last == $0.last }) {
            place = finder.exact(String(quote.dropFirst().dropLast()).trimmingCharacters(in: CharacterSet(charactersIn: pair)))
        }
        return place.map { KeptQuote(text: $0.text, before: $0.before, after: $0.after) }
    }

    fileprivate static func squeezed(_ text: String) -> String {
        String(String.UnicodeScalarView(QuoteFinder.Squeezed(Array(text.unicodeScalars)).letters.compactMap(Unicode.Scalar.init)))
    }

    // MARK: - 和上回的对上

    private func before() throws -> [Old] {
        let columns = KnowledgeTable.entries.columns
        return try database.rows("""
            SELECT \(columns.joined(separator: ", ")) FROM kb_entries WHERE item = ? AND direction = ? ORDER BY aside_at IS NOT NULL, position, id
            """, [.integer(item), .text(split.direction)]).map { row in
            let row = OwnedRow(Dictionary(uniqueKeysWithValues: zip(columns, row))), id = row["id"] ?? ""
            let quotes = try database.rows("SELECT quotes FROM kb_sayings WHERE entry = ?", [.text(id)]).map { $0[0] } + [row.row["quotes"] ?? .null]
            return .init(id: id, row: row, said: quotes.flatMap { KnowledgeStore.read([KeptQuote].self, $0) ?? [] }.map { Self.squeezed($0.text) })
        }
    }

    /// 这回第几份 → 上回第几份：最像的先配，一份只配一份
    private static func pairs(_ fresh: [Fresh], _ old: [Old]) -> [Int: Int] {
        var scored: [(score: Int, new: Int, old: Int)] = []
        for (n, entry) in fresh.enumerated() {
            let title = squeezed(entry.title), url = address(entry.fields, entry.body), said = entry.said
            for (o, was) in old.enumerated() {
                let old = squeezed(was.row.row["title"]?.text ?? "")
                var score = title == old ? 40 : QuoteFinder.alike(title, old) >= 0.6 ? 20 : 0
                score += min(40, 20 * said.count { quote in was.said.contains { $0.contains(quote) || quote.contains($0) } })
                if let url, url == address(KnowledgeStore.read([Knowledge.Field].self, was.row.row["fields"]) ?? [], was.row.row["body"]?.text ?? "") {
                    score += 30
                }
                if score >= 20 { scored.append((score, n, o)) }
            }
        }
        var pairs: [Int: Int] = [:], used: Set<Int> = []
        for one in scored.sorted(by: { ($1.score, $0.old, $0.new) < ($0.score, $1.old, $1.new) }) where pairs[one.new] == nil && !used.contains(one.old) {
            pairs[one.new] = one.old
            used.insert(one.old)
        }
        return pairs
    }

    private static func address(_ fields: [Knowledge.Field], _ body: String) -> String? { KnowledgeStore.take(.open, fields, body, whole: true)?.url }

    // MARK: - 写

    private func write(_ entry: Fresh, at index: Int, over old: Old?, back: Bool) throws -> String {
        var row: KnowledgeTable.Row = [
            "position": .integer(Int64(index)), "title": .text(entry.title), "summary": .text(entry.summary),
                "stake": entry.stake.map(SQLite.Value.text) ?? .null,
            "fields": try KnowledgeStore.json(entry.fields), "body": .text(entry.body),
                "media": entry.media.isEmpty ? .null : try KnowledgeStore.json(entry.media),
            "quotes": try KnowledgeStore.json(entry.quotes), "direction_version": .text(split.directionVersion), "model": .text(split.model),
            "made_at": .text(turn.stamp), "updated_at": .text(turn.stamp), "aside_at": .null,
        ]
        let id = old?.id ?? KnowledgeID.new(.entry)
        if old == nil {
            row.merge(["id": .text(id), "item": .integer(item), "direction": .text(split.direction)]) { $1 }
            try turn.insert(.entries, row)
        } else {
            if back { row["removed_at"] = .null }
            try turn.update(.entries, id, row, under: true)
        }
        try say(entry, in: id)
        try turn.regroup(id)
        return id
    }

    /// 条目附带的几句：和上回是同一句的号不变，长在树上的还长着
    private func say(_ entry: Fresh, in id: String) throws {
        var old = try database.rows("SELECT id, text, quotes, state FROM kb_sayings WHERE entry = ? ORDER BY position, id", [.text(id)]).map { row in
            (id: row[0].text ?? "", text: Self.squeezed(row[1].text ?? ""),
                said: (KnowledgeStore.read([KeptQuote].self, row[2]) ?? []).map { Self.squeezed($0.text) }, state: row[3].text ?? "")
        }
        for (index, one) in entry.claims.enumerated() {
            let text = Self.squeezed(one.claim.text), said = one.quotes.map { Self.squeezed($0.text) }
            var row: KnowledgeTable.Row = [
                "position": .integer(Int64(index)), "text": .text(one.claim.text), "kind": .text(one.claim.kind.rawValue),
                    "origin": one.claim.from.map { .text($0.rawValue) } ?? .null,
                "who": one.claim.who.map(SQLite.Value.text) ?? .null, "quotes": try KnowledgeStore.json(one.quotes),
            ]
            let same = old.indices.map { at in
                (at: at, alike: QuoteFinder.alike(text, old[at].text),
                    quoted: old[at].said.contains { was in said.contains { $0.contains(was) || was.contains($0) } })
            }
                .filter { $0.alike >= ($0.quoted ? 0.5 : 0.85) }.max { $0.alike < $1.alike }
            if let same {
                let was = old.remove(at: same.at)
                if was.state == "aside" { row["state"] = .text("pending") }
                try turn.update(.sayings, was.id, row)
                claims.append(was.id)
            } else {
                let new = KnowledgeID.new(.saying)
                try turn.insert(.sayings, row.merging(["id": .text(new), "entry": .text(id), "state": .text("pending")]) { $1 })
                claims.append(new)
            }
        }
        for was in old where !["settled", "waiting", "aside"].contains(was.state) { try turn.move(was.id, to: "aside") }
    }

    /// 上回有、这回没有的一份：用户动过的、撑着树上的话的留着，别的收起来
    private func retire(_ entry: Old) throws {
        let states = try database.rows("SELECT id, state FROM kb_sayings WHERE entry = ?", [.text(entry.id)]).map { ($0[0].text ?? "", $0[1].text ?? "") }
        for (id, state) in states where !["settled", "waiting", "aside"].contains(state) { try turn.move(id, to: "aside") }
        guard entry.row.mine.isEmpty, entry.row.int("starred") == 0, !states.contains(where: { ["settled", "waiting"].contains($0.1) }),
            !entry.row.has("aside_at") else {
            return
        }
        try turn.update(.entries, entry.id, ["aside_at": .text(turn.stamp)])
        try turn.regroup(entry.id)
    }
}
