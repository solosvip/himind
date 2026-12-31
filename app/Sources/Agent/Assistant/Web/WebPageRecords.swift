import Foundation

/// 助手上网见过的网页（核心库的 assistant_pages，docs/adr/0032）：一个网址一个编号，给模型看、写在答话和报告里都是 w 加编号。
struct WebPageRecords {
    struct Page: Equatable, Sendable {
        let id: Int64, url: String, title: String

        var key: String { "w\(id)" }
        /// 哪个网站
        var site: String { WebPageRecords.site(url) }
    }

    let database: SQLite

    /// 「w12」是第几页；不是这么写的是 nil
    static func number(_ key: String) -> Int64? { key.wholeMatch(of: /w([0-9]{1,15})/).flatMap { Int64($0.output.1) } }

    static func site(_ url: String) -> String {
        let host = URL(string: url, encodingInvalidCharacters: true)?.host() ?? url
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// 见过的照原来的编号。opened 是真打开过：标题换成网页自己写的，结果页上的常常只有半截
    func keep(_ url: String, title: String, opened: Bool = false, at time: Date) throws -> Page {
        let title = title.isEmpty ? Self.site(url) : String(title.prefix(200))
        let id = try database.rows("""
            INSERT INTO assistant_pages (url, title, seen_at) VALUES (?, ?, ?)
            ON CONFLICT(url) DO UPDATE SET seen_at = excluded.seen_at, title = CASE WHEN ? THEN excluded.title ELSE title END RETURNING id
            """, [.text(url), .text(title), .text(CoreDatabase.timestamp(time)), .integer(opened ? 1 : 0)])[0][0].integer ?? 0
        guard let page = try page(id) else { throw SQLite.Failure(description: "网页没有记上") }
        return page
    }

    func page(_ id: Int64) throws -> Page? { try page("id", .integer(id)) }

    func page(at url: String) throws -> Page? { try page("url", .text(url)) }

    private func page(_ column: String, _ value: SQLite.Value) throws -> Page? {
        try database.rows("SELECT id, url, title FROM assistant_pages WHERE \(column) = ?", [value]).first.flatMap { row in
            row[0].integer.map { .init(id: $0, url: row[1].text ?? "", title: row[2].text ?? "") }
        }
    }
}

extension Library {
    func keepWebPage(_ url: String, title: String, opened: Bool = false) throws -> WebPageRecords.Page {
        try database.webPages.keep(url, title: title, opened: opened, at: now())
    }

    func webPage(_ id: Int64) throws -> WebPageRecords.Page? { try database.webPages.page(id) }

    func webPage(at url: String) throws -> WebPageRecords.Page? { try database.webPages.page(at: url) }
}
