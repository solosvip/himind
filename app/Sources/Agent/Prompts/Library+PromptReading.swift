import Foundation
import Shared

// 其他 AI 找提示词、读一条（提示词第 09 张）：标了「不给其他 AI 看」的、在废纸篓里的，一律当没有。写成字在 Reading/ReaderPages+Prompts.swift。

/// 找提示词的那一句，拆成要对的几样
struct PromptQuery: Sendable, Equatable {
    /// 每个都要有；「提示词」这几个字自己不算，每条都是。汉字挨着英文、数字的拆开：原文里空不空格都对得上
    let words: [String]
    /// 写明了「图片提示词」这样的，只要这几类；没写是空的，几类都要
    let kinds: [PromptAPI.Kind]
    /// 说了是在找提示词
    let asks: Bool
    var source: String?
    /// 照提示词自己存进来的时间（毫秒），to 那一刻不算在内
    var from: Int64?
    var to: Int64?

    init(_ query: String, source: String? = nil, from: Int64? = nil, to: Int64? = nil) {
        let low = ItemSearch.asciiLower(query)
        let rest = low.replacing(/的?(?:图片|视频|前端|文字)?提示词|\b(?:(?:image|video|web|text)\s+)?prompts?\b/, with: " ")
        words = ItemSearch.words(ChineseText.spaced(rest)).map { $0.trimmingCharacters(in: .punctuationCharacters) }.filter { !$0.isEmpty }
        kinds = PromptAPI.Kind.allCases.filter { low.contains($0.name + "提示词") || low.contains($0.rawValue + " prompt") }
        asks = rest != low
        (self.source, self.from, self.to) = (source, from, to)
    }
}

/// 找到的，最对得上的在前
struct PromptHits: Sendable, Equatable {
    struct Hit: Sendable, Equatable {
        let prompt: PromptAPI.Prompt
        let category: String
    }

    var hits: [Hit] = []
    /// 每个词都有的一共几条，排在前面；是 0 时列的都是按意思找到的
    var exact = 0
}

extension Library {
    /// 一次最多列几条；按意思找到的，一条收藏里最多拿几条
    static let promptsListed = 8, promptsBeside = 3

    /// kept 是按意思搜到的几条收藏，和各自搜到的那一段：每个词都有的不够列，从它们里面补
    func promptsForReader(_ query: PromptQuery, beside kept: [(item: Int64, passage: String?)]) throws -> PromptHits {
        guard query.asks || !query.words.isEmpty else { return .init() }
        let exact = try database.prompts.found(query)
        var ids = Array(exact.prefix(Self.promptsListed))
        if ids.count < Self.promptsListed, !query.words.isEmpty {
            let near = Dictionary(grouping: try database.prompts.open(of: kept.map(\.item), query.kinds), by: \.item)
            for one in kept {
                let rows = (near[one.item] ?? []).filter { !exact.contains($0.id) }
                var some = rows.filter { row in one.passage.map { PromptFinding.touches($0, row.text) } == true }
                // 搜到的是文章里介绍它们的那一段：说了是在找提示词、又没有一条每个词都有，才算
                if query.asks, exact.isEmpty { some += rows.filter { row in !some.contains { $0.id == row.id } } }
                ids += some.prefix(Self.promptsBeside).map(\.id)
            }
        }
        let names = Dictionary(try database.prompts.categories().map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        let rows = Dictionary(try database.prompts.list(only: ids).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let hits = ids.prefix(Self.promptsListed).compactMap { id in rows[id].map { PromptHits.Hit(prompt: $0, category: names[$0.category] ?? "") } }
        return .init(hits: hits, exact: exact.count)
    }

    /// 读一条。item 是它那条收藏的编号，收藏读不到了（删了、在废纸篓里）是 nil；steps 是要先做的那几条里读得到的
    func promptForReader(_ id: Int64) throws -> (hit: PromptHits.Hit, item: String?, steps: [(id: Int64, title: String)]) {
        guard try database.prompts.isOpen(id), let one = try database.prompts.list(only: [id]).first else {
            throw Rejection(status: 404, message: "找不到这条提示词，可能已被删除")
        }
        let category = try database.prompts.categories().first { $0.id == one.category }?.name ?? ""
        let steps = try (one.steps ?? []).filter(database.prompts.isOpen), titles = try database.prompts.titles(steps)
        return (.init(prompt: one, category: category), try one.item.flatMap(database.prompts.readableItem), zip(steps, titles).map { ($0, $1) })
    }
}

extension PromptRecords {
    private static let shown = "p.withheld = 0 AND p.trashed_at IS NULL"
    private static let order = "p.made_at DESC, p.item_id DESC, p.position, p.id"

    func isOpen(_ id: Int64) throws -> Bool { try !database.rows("SELECT 1 FROM prompts p WHERE p.id = ? AND \(Self.shown)", [.integer(id)]).isEmpty }

    /// 其他 AI 读得到的一条收藏，它的编号「来源/平台编号」；在废纸篓里的是 nil
    func readableItem(_ item: Int64) throws -> String? {
        try database.rows("SELECT source || '/' || source_id FROM items WHERE id = ? AND withheld = 0 AND trashed_at IS NULL", [.integer(item)]).first?[0].text
    }

    /// 这几条收藏里的，照原文的先后
    func open(of items: [Int64], _ kinds: [PromptAPI.Kind]) throws -> [(id: Int64, item: Int64, text: String)] {
        try database.rows("""
            SELECT p.id, p.item_id, p.text FROM prompts p
            WHERE \(Self.shown) AND p.item_id IN (SELECT value FROM json_each(?))\(Self.only(kinds)) ORDER BY p.item_id, p.position, p.id
            """, Self.bound(items)).compactMap { row in
            guard let id = row[0].integer, let item = row[1].integer, let text = row[2].text else { return nil }
            return (id, item, text)
        }
    }

    /// 每个词都有的：名字、分类这些里就有的在前，再是原文里才有的；各自新的在前。一个词都没写的，全部
    func found(_ query: PromptQuery) throws -> [Int64] {
        var filters = [Self.shown], values: [SQLite.Value] = []
        func add(_ filter: String, _ value: SQLite.Value?) {
            guard let value else { return }
            filters.append(filter)
            values.append(value)
        }
        add("p.source = ?", query.source.map { .text($0) })
        add("p.made_at >= ?", query.from.map { .text(CoreDatabase.timestamp(milliseconds: $0)) })
        add("p.made_at < ?", query.to.map { .text(CoreDatabase.timestamp(milliseconds: $0)) })
        let words = query.words.map { _ in "instr(lower(named || char(10) || body), ?) > 0" }
        let rows = try database.rows("""
            SELECT id, named, body FROM (
              SELECT p.id, p.made_at, p.item_id, p.position,
                p.title || char(10) || COALESCE(p.line, '') || char(10) || c.name || char(10) || COALESCE(p.model, '') || char(10)
                  || p.author || char(10) || COALESCE(p.handle, '') AS named,
                p.text || char(10) || COALESCE(json_extract(p.chinese, '$.text'), '') || char(10) || COALESCE(p.translation, '') || char(10)
                  || COALESCE(p.collection, '') AS body
              FROM prompts p JOIN prompt_categories c ON c.id = p.category_id WHERE \(filters.joined(separator: " AND "))\(Self.only(query.kinds))
            ) p \(words.isEmpty ? "" : "WHERE " + words.joined(separator: " AND ")) ORDER BY \(Self.order)
            """, values + query.words.map { .text($0) })
        var first: [Int64] = [], rest: [Int64] = []
        for row in rows {
            guard let id = row[0].integer else { continue }
            let named = ItemSearch.asciiLower(row[1].text ?? ""), body = ItemSearch.asciiLower(row[2].text ?? "")
            let missing = query.words.filter { !Self.has(named, $0) }
            if missing.isEmpty { first.append(id) } else if missing.allSatisfy({ Self.has(body, $0) }) { rest.append(id) }
        }
        return first + rest
    }

    private static func only(_ kinds: [PromptAPI.Kind]) -> String {
        kinds.isEmpty ? "" : " AND p.kind IN (\(kinds.map { "'\($0.rawValue)'" }.joined(separator: ", ")))"
    }

    /// 英文从词头对起，搜 arrow 不带出 narrowly；中文哪儿对上都算。和窗口里搜的一样（web/src/prompts/lib/match.ts）
    private static func has(_ low: String, _ word: String) -> Bool {
        guard isLatin(word.first) else { return low.contains(word) }
        var from = low.startIndex
        while let hit = low.range(of: word, options: .literal, range: from..<low.endIndex) {
            if hit.lowerBound == low.startIndex || !isLatin(low[low.index(before: hit.lowerBound)]) { return true }
            from = low.index(after: hit.lowerBound)
        }
        return false
    }

    private static func isLatin(_ one: Character?) -> Bool { one.map { $0.isASCII && ($0.isLetter || $0.isNumber) } == true }
}

extension PromptFinding {
    /// 原文里的两截重着：有一头落在对方里面。搜到的那一段两头截过的带着「…」
    static func touches(_ passage: String, _ text: String) -> Bool {
        let a = key(passage.trimmingCharacters(in: CharacterSet(charactersIn: "…"))), b = key(text), most = 24
        guard !a.isEmpty, !b.isEmpty else { return false }
        return b.contains(a.prefix(most)) || b.contains(a.suffix(most)) || a.contains(b.prefix(most)) || a.contains(b.suffix(most))
    }
}
