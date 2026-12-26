import Foundation
import Shared

// 收件箱的名单（核心库的 wechat_pending 表，名字是只收公众号那时起的）：手机发来、要在 Chrome 里打开才存得了的链接，一条一行，插件存下就划掉。
// - 公众号的文章（公众号这条线第 09 张）：himind 自己不去取，都进名单。对得上的规矩：长链接按文章编号，短链接按地址（WechatLink）。
// - X 的推文（第 17 张）：himind 拿不全的才进名单（XLinkCollector），按推文编号对；插件存下的整串里哪一条对得上都划掉。
// - 小红书的笔记（小红书这条线第 05 张）：都进名单，按笔记编号对；短链接先问到是哪篇再记（ShortLinks），问不到的照短链接记、只能手动移出。
// - 抖音的视频（抖音这条线第 05 张）：和小红书一样，按作品编号对。
// - Reddit 的帖子（Reddit这条线第 06 张）：和小红书一样，按帖子编号对。
// - YouTube 的视频（YouTube这条线第 07 张）：链接里都写着视频编号，按视频编号对。
// - GitHub 的项目（GitHub这条线第 05 张）：himind 自己去收（GitHubCollector），排着的就是名单里还没划掉的；按「作者/名字」对，不分大小写。
//   没收成的在 problem 里写着为什么，等用户点「重试」；himind 自己不去收的不写这一列。
// - 哔哩哔哩的视频、动态、专栏（哔哩哔哩这条线第 10 张）：和 GitHub 一样 himind 自己去收（BiliCollector），按 BiliLink 的 key 对。
// - Instagram 的帖子（Instagram这条线第 08 张）：公开的 himind 自己去收（InsCollector），按帖子编号对；App 给的分享链接先问到是哪一条再记（ShortLinks）。
// - 普通网页（网页这条线第 05 张）：记发来的那个地址和认出的那一页（跳转的记跳到的那一页，WebLink 的 key），两样哪个对上都算。
// 划掉是记下存下的时间和编号、不删这一行：短链接要打开才知道是哪篇，以后再发来照它认出存过了；
// 那篇后来删了（废纸篓里的、彻底删除的），再发来照新的记。用户移出收件箱的也只记时间（撤销就是去掉它），再发来重新进名单。
// file 那一列是以前「小文件留到存下那一篇」时用的，不再写（2026-12-14 起读过就删）。
final class WaitingRecords {
    /// 要记进名单的一条
    struct Link: Equatable, Sendable {
        let source: Source
        /// 在 Chrome 里打开的地址（WechatLink.url、XLink.url、XhsLink.url、DouyinLink.url、RedditLink.url、YouTubeLink.url、GitHubLink.url、BiliLink.url、
        /// InsLink.url、WebLink.url）
        let url: String
        /// 文章编号、推文编号、笔记编号、作品编号、帖子编号、视频编号、网页认出的那一页；公众号的短链接、没问到是哪条的小红书、抖音、Reddit、Instagram 短链接没有
        let article: String?

        static func wechat(_ link: WechatLink) -> Link { Link(source: .wechat, url: link.url, article: link.article) }
        static func x(_ link: XLink) -> Link { Link(source: .x, url: link.url, article: link.id) }
        static func xhs(_ link: XhsLink) -> Link { Link(source: .xhs, url: link.url, article: link.note) }
        static func douyin(_ link: DouyinLink) -> Link { Link(source: .douyin, url: link.url, article: link.aweme) }
        static func reddit(_ link: RedditLink) -> Link { Link(source: .reddit, url: link.url, article: link.post) }
        static func youtube(_ link: YouTubeLink) -> Link { Link(source: .youtube, url: link.url, article: link.video) }
        static func github(_ link: GitHubLink) -> Link { Link(source: .github, url: link.url, article: link.key) }
        static func bili(_ link: BiliLink) -> Link { Link(source: .bili, url: link.url, article: link.key) }
        static func ins(_ link: InsLink) -> Link { Link(source: .ins, url: link.url, article: link.code) }
        static func web(_ page: LinkText.Web) -> Link { Link(source: .web, url: page.url, article: page.key) }
    }

    struct Row: Equatable, Sendable {
        let source: String
        let url: String
        let article: String?
        let receivedAt: Date
        let via: PhoneAPI.Via
        /// himind 自己去收、没收成的，为什么
        var problem: String?
    }

    /// 记一条的结果
    enum Added: Equatable, Sendable {
        /// 记进名单了
        case added
        /// 名单里已经有这一条（同一个地址，或者同一个编号）
        case listed
        /// 已经存过这一条（废纸篓里的不算）
        case saved
    }

    private let database: SQLite

    init(_ database: SQLite) {
        self.database = database
    }

    /// 一起记进名单（要么都记上，要么都没记）；已经存过、名单里已经有的不再记。回每条怎样（照 links 的顺序）
    func add(_ links: [Link], via: PhoneAPI.Via, at time: Date) throws -> [Added] {
        try database.transaction {
            try links.map { try add($0, via: via, at: time) }
        }
    }

    /// 还没存、没移出的，最近收到的在前
    func waiting() throws -> [Row] {
        let sql = """
            SELECT source, url, article, received_at, COALESCE(came_from, via), problem FROM wechat_pending
              WHERE saved_at IS NULL AND removed_at IS NULL ORDER BY received_at DESC, url
            """
        return try database.rows(sql).compactMap { row in
            guard let source = row[0].text, let url = row[1].text, let time = row[3].text.flatMap(CoreDatabase.date(from:)),
                  let via = row[4].text.flatMap(PhoneAPI.Via.init(rawValue:)) else { return nil }
            return Row(source: source, url: url, article: row[2].text, receivedAt: time, via: via, problem: row[5].text)
        }
    }

    /// 一个来源里最早发来、还等着收的那一条的地址；没收成的不算
    func next(_ source: Source) throws -> String? {
        try database.rows("""
            SELECT url FROM wechat_pending WHERE source = ? AND saved_at IS NULL AND removed_at IS NULL AND problem IS NULL ORDER BY received_at, url LIMIT 1
            """, [.text(source.id)]).first?[0].text
    }

    /// 没收成，记下为什么；nil 是重新排上
    func setProblem(_ url: String, _ problem: String?) throws {
        try database.execute("UPDATE wechat_pending SET problem = ? WHERE url = ?", [problem.map(SQLite.Value.text) ?? .null, .text(url)])
    }

    /// 这一条（来源、编号）在名单里等着：还没存、没移出（插件问要不要自动存时用，第 17 张）
    func isWaiting(source: Source, article: String) throws -> Bool {
        try !database.rows("SELECT 1 FROM wechat_pending WHERE source = ? AND article = ? AND saved_at IS NULL AND removed_at IS NULL LIMIT 1",
                           [.text(source.id), .text(article)]).isEmpty
    }

    /// 用户把这一条移出收件箱（removed 是 false 是撤销，放回去）；回名单里有没有这一条
    func setRemoved(_ url: String, _ removed: Bool, at time: Date) throws -> Bool {
        guard try !database.rows("SELECT 1 FROM wechat_pending WHERE url = ? AND saved_at IS NULL", [.text(url)]).isEmpty else { return false }
        try database.execute("UPDATE wechat_pending SET removed_at = ? WHERE url = ?",
                             [removed ? .text(CoreDatabase.timestamp(time)) : .null, .text(url)])
        return true
    }

    /// 存下了 source 的 articles 这几条（公众号是一篇的文章编号；推文是整串里的每一条）：划掉对得上的（移出去的也划）。
    /// addresses 只有公众号用：插件这回交来的短链接（WechatLink.url 的写法），划掉时记下文章编号
    func crossOff(source: Source, articles: [String], addresses: [String], at time: Date) throws {
        guard !articles.isEmpty else { return }
        let ids = articles.map { _ in "?" }.joined(separator: ", ")
        let marks = addresses.map { _ in "?" }.joined(separator: ", ")
        var other = addresses.isEmpty || articles.count != 1 ? "" : " OR (article IS NULL AND url IN (\(marks)))"
        var values = other.isEmpty ? [] : addresses
        // 网页：记着的那一页是跳转问到的，Chrome 里打开没跟着跳时存下的是发来的那个地址
        let same = source == .web ? try waitingAddresses(source, keys: Set(articles)) : []
        if !same.isEmpty {
            other += " OR url IN (\(same.map { _ in "?" }.joined(separator: ", ")))"
            values += same
        }
        try database.execute("""
            UPDATE wechat_pending SET saved_at = ?, article = COALESCE(article, ?) WHERE source = ? AND saved_at IS NULL AND (article IN (\(ids))\(other))
            """, [.text(CoreDatabase.timestamp(time)), .text(articles[0]), .text(source.id)] + articles.map(SQLite.Value.text)
                + values.map(SQLite.Value.text))
    }

    /// 还没存的网页里，发来的地址认出来是 keys 里某一页的
    private func waitingAddresses(_ source: Source, keys: Set<String>) throws -> [String] {
        try database.rows("SELECT url FROM wechat_pending WHERE source = ? AND saved_at IS NULL", [.text(source.id)])
            .compactMap { $0[0].text }.filter { WebLink($0).map { keys.contains($0.key) } ?? false }
    }

    private func add(_ link: Link, via: PhoneAPI.Via, at time: Date) throws -> Added {
        let same = "url = ? OR (source = ? AND article IS NOT NULL AND article = ?)"
        let known = try database.rows("SELECT url, article, saved_at IS NULL AND removed_at IS NULL FROM wechat_pending WHERE \(same)",
                                      [.text(link.url), .text(link.source.id), link.article.map(SQLite.Value.text) ?? .null])
        if known.contains(where: { $0[2].integer == 1 }) {
            // 上回没收成的又发来一回：重新排上
            for row in known { try database.execute("UPDATE wechat_pending SET problem = NULL WHERE url = ?", [row[0]]) }
            return .listed
        }
        // 网页发来的地址自己认出的那一页也算：跳到别处的，Chrome 里打开可能存的是原来这一页
        let own = link.source == .web ? WebLink(link.url)?.key : nil
        let articles = Set(([link.article, own] + known.map { $0[1].text }).compactMap { $0 })
        if try inLibrary(link.source, articles: articles, url: link.url) { return .saved }
        // 从没存过，存过的那条后来删了，或者移出去以后又发来：照新的记，原来留下的那几行换掉
        for row in known { try database.execute("DELETE FROM wechat_pending WHERE url = ?", [row[0]]) }
        // via 那一列只认建表时的两种，别的来路写在 came_from（第 59 步）
        let old = [PhoneAPI.Via.inbox, .telegram].contains(via)
        try database.execute("INSERT INTO wechat_pending (url, article, received_at, via, came_from, source) VALUES (?, ?, ?, ?, ?, ?)",
                             [.text(link.url), link.article.map(SQLite.Value.text) ?? .null, .text(CoreDatabase.timestamp(time)),
                              .text((old ? via : .inbox).rawValue), old ? .null : .text(via.rawValue), .text(link.source.id)])
        return .added
    }

    /// 这个链接存下的那一条，写成「来源/平台编号」；没存过是 nil
    func key(of link: Link) throws -> String? {
        let id = link.article.map(SQLite.Value.text) ?? .null, same = link.source == .github ? "url = ? COLLATE NOCASE" : "url = ?"
        let rows = try database.rows("""
            SELECT source_id FROM items WHERE source = ? AND trashed_at IS NULL
              AND (\(same) OR id IN (SELECT item_id FROM item_members WHERE member_id = ?)) ORDER BY id DESC LIMIT 1
            """, [.text(link.source.id), .text(link.url), id])
        return rows.first?[0].text.map { link.source.id + "/" + $0 }
    }

    /// 资料库里有这一条（废纸篓里的、只有链接的半截不算）：编号对得上整串里的哪一条（长链接自己带的、划掉时记下的），或者存下时记的原文链接就是它
    private func inLibrary(_ source: Source, articles: Set<String>, url: String) throws -> Bool {
        let marks = articles.map { _ in "?" }.joined(separator: ", ")
        // GitHub 的编号是一串数字，手机上只有名字：照地址认，不分大小写
        let match = (source == .github ? "url = ? COLLATE NOCASE" : "url = ?")
            + (articles.isEmpty ? "" : " OR id IN (SELECT item_id FROM item_members WHERE member_id IN (\(marks)))")
        return try !database.rows("SELECT 1 FROM items WHERE source = ? AND trashed_at IS NULL AND needs_completion = 0 AND (\(match)) LIMIT 1",
                                  [.text(source.id), .text(url)] + articles.sorted().map(SQLite.Value.text)).isEmpty
    }
}
