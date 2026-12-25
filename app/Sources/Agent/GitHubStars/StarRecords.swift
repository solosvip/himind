import Foundation

// 点过星的 GitHub 项目（核心库的 github_stars 表，GitHub这条线第 07 张）：一个项目一行，看见过就一直记着，himind 里删掉的才不会自己回来。
// 名字不分大小写；GitHub 的项目编号改名、转让都不变，有编号的先按编号认（从网页上看来的没有编号，收的时候补上）。
// state 是走到哪了：
//   waiting 排着要收　　got 跟着星标收下的　　had 收的时候 himind 里已经有（用户自己存过）
//   skipped 用户选了「只收以后点的」，当时没收　　failed 没收成，problem 写为什么，在收件箱里等用户点「重试」　　dropped 用户把没收成的移出了收件箱
// 没收成过的带着 failed_at：点了「重试」又排着的（waiting）收件箱里接着列，看得出走到哪了。
// starred_by 是上回在谁的星标名单里看到它（第 14 张）：同一个人的名单从头看完却没有它了，才算取消了星标；换了用户名的不算。
// old 是头一回从头数时就有的那一批；again 是取消以后又重新点的：himind 里删掉的，重新点了星就再收一回。
final class StarRecords {
    enum State: String, Sendable { case waiting, got, had, skipped, failed, dropped }

    /// 排着要收的一个
    struct Waiting: Equatable, Sendable {
        let link: GitHubLink
        /// 点星的时间；从网页上看来的是第一次看见的时间
        let at: Date
        let old: Bool
        let again: Bool
    }

    /// 收件箱里列着的一个；problem 是 nil 是点了「重试」、又排着了
    struct Failed: Equatable, Sendable {
        let link: GitHubLink
        let at: Date
        let problem: String?
    }

    /// 名单上没有了的一个：收藏的编号、GitHub 的项目编号
    struct Missing: Equatable, Sendable {
        let item: Int64
        let id: String
    }

    let database: SQLite
    init(_ database: SQLite) { self.database = database }

    /// 记下在 user 的名单里看到的（最近点的在前），已经记着的只补缺的；重新点了星的再排上。回新看见几个。
    /// first 是头一回从头数：这一批是以前点的
    func record(_ stars: [GitHubClient.Star], of user: String, first: Bool, at time: Date) throws -> Int {
        var fresh = 0
        for (index, star) in stars.enumerated() {
            if let row = try known(star) {
                try update(row, with: star, first: first)
            } else {
                // 网页上没有点星时间：照排的先后往前错开一秒，收下以后先后才对
                let seen = CoreDatabase.timestamp(time.addingTimeInterval(-Double(index)))
                try database.execute("INSERT INTO github_stars (name, repo_id, starred_at, seen_at, state, old) VALUES (?, ?, ?, ?, 'waiting', ?)",
                                     [.text(star.link.fullName), Self.text(star.id), Self.text(star.at.map(CoreDatabase.timestamp)), .text(seen),
                                      .integer(first ? 1 : 0)])
                fresh += 1
            }
            try database.execute("UPDATE github_stars SET starred_by = ?1 WHERE name = ?2 OR (?3 IS NOT NULL AND repo_id = ?3)",
                                 [.text(user.lowercased()), .text(star.link.fullName), Self.text(star.id)])
        }
        return fresh
    }

    /// 上回在 user 的名单里、这一回名单从头看完却没有了的，还在墙上的那几个。只算点星收来的：保存时间就是点星的时间；用户自己存的不算
    func missing(from stars: [GitHubClient.Star], of user: String) throws -> [Missing] {
        let seen = Set(stars.compactMap(\.id))
        return try database.rows("""
            SELECT items.id, source_id FROM github_stars JOIN items ON source = 'github' AND source_id = repo_id
            WHERE starred_by = ? AND trashed_at IS NULL AND (state = 'got' OR saved_at = starred_at) ORDER BY saved_at DESC
            """, [.text(user.lowercased())]).compactMap { row in
            guard let item = row[0].integer, let id = row[1].text, !seen.contains(id) else { return nil }
            return Missing(item: item, id: id)
        }
    }

    /// 取消了星标归档的里，名单上又有了的
    func returned(in stars: [GitHubClient.Star]) throws -> [Missing] {
        let ids = Set(stars.compactMap(\.id)), keys = Set(stars.map(\.link.key))
        return try database.rows("SELECT id, source_id, url FROM items WHERE source = 'github' AND trashed_at IS NOT NULL AND archived = 'unstarred'")
            .compactMap { row in
                guard let item = row[0].integer, let id = row[1].text,
                      ids.contains(id) || row[2].text.flatMap(GitHubLink.init).map({ keys.contains($0.key) }) == true else { return nil }
                return Missing(item: item, id: id)
            }
    }

    /// 名单从头看完，没有了、也不在墙上的：不再算在 user 的名单里。以后收进来、放回来的不会马上又被归档
    func forgetUnseen(_ stars: [GitHubClient.Star], of user: String) throws {
        let ids = Set(stars.compactMap(\.id)), keys = Set(stars.map(\.link.key))
        for row in try database.rows("""
            SELECT name, repo_id FROM github_stars WHERE starred_by = ?
              AND NOT EXISTS (SELECT 1 FROM items WHERE source = 'github' AND source_id = repo_id AND trashed_at IS NULL)
            """, [.text(user.lowercased())]) {
            guard let name = row[0].text, let link = Self.link(row[0]), !keys.contains(link.key), row[1].text.map(ids.contains) != true else { continue }
            try database.execute("UPDATE github_stars SET starred_by = NULL WHERE name = ?", [.text(name)])
        }
    }

    /// 归档了：不再算在谁的名单里。用户自己恢复的，要等再点一回星、又取消了才又归档
    func leave(_ ids: [String]) throws {
        for id in ids { try database.execute("UPDATE github_stars SET starred_by = NULL WHERE repo_id = ?", [.text(id)]) }
    }

    /// 又点了星、已经放回墙上的：不用再去收一回，照旧算跟着星标收的
    func back(_ ids: [String]) throws {
        for id in ids { try database.execute("UPDATE github_stars SET state = 'got', again = 0, problem = NULL WHERE repo_id = ?", [.text(id)]) }
    }

    func knows(_ star: GitHubClient.Star) throws -> Bool { try known(star) != nil }

    private typealias Row = (name: String, at: String?)

    private func known(_ star: GitHubClient.Star) throws -> Row? {
        let rows = try database.rows("""
            SELECT name, starred_at FROM github_stars WHERE name = ?1 OR (?2 IS NOT NULL AND repo_id = ?2) ORDER BY repo_id IS NOT ?2 LIMIT 1
            """,
                                     [.text(star.link.fullName), Self.text(star.id)])
        return rows.first.flatMap { row in row[0].text.map { ($0, row[1].text) } }
    }

    private func update(_ row: Row, with star: GitHubClient.Star, first: Bool) throws {
        try database.execute("UPDATE github_stars SET repo_id = COALESCE(repo_id, ?), starred_at = COALESCE(starred_at, ?) WHERE name = ?",
                             [Self.text(star.id), Self.text(star.at.map(CoreDatabase.timestamp)), .text(row.name)])
        // 点星的时间比记着的晚：取消以后又点了一次。头一回从头数时不算：换了用户名，是另一个人点的
        if let at = star.at.map(CoreDatabase.timestamp), let before = row.at, at > before {
            let again = first ? "" : ", state = 'waiting', again = 1, old = 0, problem = NULL"
            try database.execute("UPDATE github_stars SET starred_at = ?\(again) WHERE name = ?", [.text(at), .text(row.name)])
        }
        // 改过名、转让过：换成现在的名字（另一行已经叫这个名字的不动）
        try database.execute("UPDATE OR IGNORE github_stars SET name = ? WHERE name = ?", [.text(star.link.fullName), .text(row.name)])
    }

    /// 排着的里 himind 早就有的（在废纸篓里的也算，重新点了星的除外）划掉，不用去取
    func settleKnown() throws {
        try database.execute("""
            UPDATE github_stars SET state = 'had' WHERE state = 'waiting' AND EXISTS (
              SELECT 1 FROM items WHERE source = 'github' AND (trashed_at IS NULL OR again = 0)
                AND (source_id = repo_id OR (repo_id IS NULL AND url = 'https://github.com/' || name COLLATE NOCASE)))
            """)
    }

    /// 下一个要收的：点了「重试」的先收，再是最近点的
    func next() throws -> Waiting? {
        try database.rows("""
            SELECT name, COALESCE(starred_at, seen_at), old, again FROM github_stars WHERE state = 'waiting'
            ORDER BY failed_at IS NULL, COALESCE(starred_at, seen_at) DESC, name LIMIT 1
            """).first.flatMap { row in
            guard let link = Self.link(row[0]), let at = row[1].text.flatMap(CoreDatabase.date(from:)) else { return nil }
            return Waiting(link: link, at: at, old: row[2].integer == 1, again: row[3].integer == 1)
        }
    }

    /// 收了、不用收：记下走到哪了、什么时候，顺带补上编号
    func settle(_ link: GitHubLink, id: String?, _ state: State, at time: Date) throws {
        try database.execute("UPDATE github_stars SET state = ?, repo_id = COALESCE(repo_id, ?), again = 0, problem = NULL, settled_at = ? WHERE name = ?",
                             [.text(state.rawValue), Self.text(id), .text(CoreDatabase.timestamp(time)), .text(link.fullName)])
    }

    /// 这个编号另有一行、早就办完了：从网页上看来的名字是它改过以后的名字
    func handled(id: String, except link: GitHubLink) throws -> Bool {
        try !database.rows("SELECT 1 FROM github_stars WHERE repo_id = ? AND name != ? AND state IN ('got', 'had', 'dropped') LIMIT 1",
                           [.text(id), .text(link.fullName)]).isEmpty
    }

    func fail(_ link: GitHubLink, _ problem: String, at time: Date) throws {
        try database.execute("UPDATE github_stars SET state = 'failed', problem = ?, failed_at = ? WHERE name = ?",
                             [.text(problem), .text(CoreDatabase.timestamp(time)), .text(link.fullName)])
    }

    /// 没收成的、点了「重试」还没收好的，最近的在前
    func failed() throws -> [Failed] {
        try database.rows("""
            SELECT name, failed_at, problem FROM github_stars WHERE state IN ('failed', 'waiting') AND failed_at IS NOT NULL ORDER BY failed_at DESC, name
            """).compactMap { row in
            guard let link = Self.link(row[0]), let at = row[1].text.flatMap(CoreDatabase.date(from:)) else { return nil }
            return Failed(link: link, at: at, problem: row[2].text)
        }
    }

    /// 用户点了「重试」：再排上
    func retry(_ link: GitHubLink) throws {
        try database.execute("UPDATE github_stars SET state = 'waiting', problem = NULL WHERE name = ? AND state = 'failed'", [.text(link.fullName)])
    }

    /// 把没收成的移出收件箱；撤销放回去，点过「重试」的接着收
    func drop(_ link: GitHubLink) throws {
        try database.execute("UPDATE github_stars SET state = 'dropped' WHERE name = ? AND state IN ('failed', 'waiting') AND failed_at IS NOT NULL",
                             [.text(link.fullName)])
    }
    func restore(_ link: GitHubLink) throws {
        try database.execute("UPDATE github_stars SET state = CASE WHEN problem IS NULL THEN 'waiting' ELSE 'failed' END WHERE name = ? AND state = 'dropped'",
                             [.text(link.fullName)])
    }

    /// 从 HiGitHub 搬来的（第 06 张）：记成早就有的，点星时间照那边的；已经记着的只补缺的，排着、没收成的不用再收
    func keep(_ link: GitHubLink, id: String, at: Date, seen: Date) throws {
        let given: [SQLite.Value] = [.text(CoreDatabase.timestamp(at)), .text(id)]
        try database.execute("""
            UPDATE github_stars SET starred_at = COALESCE(starred_at, ?), repo_id = COALESCE(repo_id, ?),
              state = CASE WHEN state IN ('got', 'dropped') THEN state ELSE 'had' END, problem = NULL, failed_at = NULL
            WHERE repo_id = ? OR name = ?
            """, given + [.text(id), .text(link.fullName)])
        guard try database.rows("SELECT changes()")[0][0].integer == 0 else { return }
        try database.execute("INSERT INTO github_stars (starred_at, repo_id, name, seen_at, state) VALUES (?, ?, ?, ?, 'had')",
                             given + [.text(link.fullName), .text(CoreDatabase.timestamp(seen))])
    }

    /// 没收成的，用户自己存下了（小圆钮、手机发来的）
    func crossOff(_ link: GitHubLink) throws {
        try database.execute("UPDATE github_stars SET state = 'had', problem = NULL WHERE name = ? AND state = 'failed'", [.text(link.fullName)])
    }

    /// 用户选了「只收以后点的」：头一回数出来、还没收的先不收；又说要收就放回去
    func skipOld() throws { try database.execute("UPDATE github_stars SET state = 'skipped' WHERE state = 'waiting' AND old = 1") }
    func takeSkipped() throws { try database.execute("UPDATE github_stars SET state = 'waiting' WHERE state = 'skipped'") }

    /// 换了用户名、不跟了：没收的都忘掉；收过的、删过的记着，以后不自己回来
    func forgetUnfinished() throws { try database.execute("DELETE FROM github_stars WHERE state IN ('waiting', 'skipped', 'failed')") }

    func count(_ state: State) throws -> Int {
        Int(try database.rows("SELECT COUNT(*) FROM github_stars WHERE state = ?", [.text(state.rawValue)]).first?[0].integer ?? 0)
    }

    private static func link(_ value: SQLite.Value) -> GitHubLink? { value.text.flatMap { GitHubLink("https://github.com/" + $0) } }
    private static func text(_ value: String?) -> SQLite.Value { value.map(SQLite.Value.text) ?? .null }
}
