import Foundation

// 还不支持的网站的链接（核心库的 kept_links 表）：手机发来、himind 还存不了的，悄悄记着，哪儿都不提（2026-12-03 用户定），
// 哪天支持了那个网站再从这里存。收件箱里那个小文件记完就删（PhoneInbox，2026-12-14 用户定）。
extension Library {
    /// 一起记下；已经记过的不动（收到的时间照第一回）
    func keepLinks(_ links: [String]) throws {
        guard !links.isEmpty else { return }
        let time = SQLite.Value.text(CoreDatabase.timestamp(now()))
        try database.keptLinks.add(links, at: time)
    }

    /// 记着的，先收到的在前
    func keptLinks() throws -> [String] { try database.keptLinks.all() }
}

final class KeptLinkRecords {
    private let database: SQLite

    init(_ database: SQLite) {
        self.database = database
    }

    func add(_ links: [String], at time: SQLite.Value) throws {
        try database.transaction {
            for link in links { try database.execute("INSERT OR IGNORE INTO kept_links (url, received_at) VALUES (?, ?)", [.text(link), time]) }
        }
    }

    func all() throws -> [String] {
        try database.rows("SELECT url FROM kept_links ORDER BY received_at, url").compactMap { $0[0].text }
    }
}
