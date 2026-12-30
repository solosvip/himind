import Foundation

// 打开知识库的一页（知识库第 37 张）：编号、名字、别的叫法都打得开；一回给不完的写明一共几条说法、给到第几条。
// 问话里写着哪一页的名字，那一页整页排在搜到的最前面，看一眼就能答。
extension ReaderTools {
    /// 问一句话时，那一页先给这么多个字：再多，后面搜到的就挤没了
    static let glance = 4000
    /// 前面给了一整页的，收藏少列几条
    static let fewer = 5

    /// 那一页的开头一截
    struct Glance: Sendable {
        var id: String
        var text: String
        /// 从第几个字起接着读；0 是都在这儿了
        var next = 0
        var left = 0
        /// 问话只写了它的名字，没有说到哪一句
        var bare = false
    }

    func page(_ id: String) async throws -> ReaderPages.Page {
        let topic = try await gate(after: finder.topic(id), ReaderGate.topic)
        return ReaderPages.topic(topic, beside: try await library.readerMentions(of: topic, most: 8), timeZone: library.timeZone)
    }

    /// 叫这个名字的一页；同名的有几页，列出来让它挑；没有是 nil
    func page(named name: String) async throws -> ReaderPages.Page? {
        let found = try await library.readerPages(named: name)
        guard let only = found.first else { return nil }
        guard found.count > 1 else { return try await page(only.id) }
        let lines = found.map { "- \($0.name)（\($0.path.joined(separator: " › "))）　编号 \($0.id)" }
        return .init(text: "叫「\(name)」的有 \(found.count) 页，照编号读：\n\n" + lines.joined(separator: "\n"))
    }

    /// 问话里写着名字的那一页。写着好几页的，挑最像在问的（order 是搜到的主题，最像的在前）
    func glance(_ query: String, _ order: [String]) async throws -> Glance? {
        let named = try await library.readerPages(in: query)
        guard let id = order.first(where: named.contains) ?? named.first else { return nil }
        let page = try await page(id), end = Self.end(of: page.text, from: 0, room: min(Self.glance, page.core))
        return .init(id: id, text: String(page.text.prefix(end)).trimmingCharacters(in: .newlines), next: end < page.text.count ? end : 0,
                     left: page.text.count - end, bare: try await library.readerPages(named: query).contains { $0.id == id })
    }

    /// 从第几个字起给一段；没给完的在末尾写明接着读要写几
    static func part(of text: String, from: Int) throws -> String { try part(of: .init(text: text), from: from) }

    static func part(of page: ReaderPages.Page, from: Int) throws -> String {
        let text = page.text, all = text.count
        guard from > 0 || all > Self.page else { return text }
        guard (0..<all).contains(from) else { throw Rejection.badRequest("from 超过了全文的长度（一共 \(all) 个字）") }
        let end = end(of: text, from: from, room: Self.page), part = String(text.dropFirst(from).prefix(end - from))
        guard end < all else { return part }
        let given = Set(text.prefix(end).dropFirst(page.body).matches(of: /，说法 (\d+)〕/).map { String($0.1) }).count
        let count = page.claims > 0 ? "一共 \(page.claims) 条说法，到这里给了 \(given) 条；" : ""
        return part + "\n\n（\(count)还有 \(all - end) 个字，from 写 \(end) 接着读）"
    }

    /// 从 from 起至多 room 个字，到第几个字为止：断在一行的末尾，不把一条说法切成两截；一行就有这么长的才从中间断
    private static func end(of text: String, from: Int, room: Int) -> Int {
        guard text.count > from + room else { return text.count }
        let part = text.dropFirst(from).prefix(room)
        guard let line = part.lastIndex(where: \.isNewline) else { return from + room }
        let whole = part.distance(from: part.startIndex, to: line) + 1
        return from + (whole * 2 > room ? whole : room)
    }
}
