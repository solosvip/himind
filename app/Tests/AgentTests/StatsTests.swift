import Foundation
import Shared
import Testing
@testable import Agent

// 设置「统计」（StatsAPI，统计页第 01 张）：编一个资料库，「现在」定在上海 2026-12-02（周三）10:00——本周从上个月的 11-30（周一）起，
// 今年、本月、本周、今天的分界各放一条正好压线的、一条差一秒的，核对每样数得对、废纸篓里的不算、作者照来源分开数。
@Suite struct StatsTests {
    static let zone = TimeZone(identifier: "Asia/Shanghai")!
    /// 上海时间写的一刻
    static func at(_ text: String) -> Date {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = zone
        format.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return format.date(from: text)!
    }

    /// 编的一条：来源、作者编号（空字是还不知道是谁）、什么时候存的；读过、标星、在废纸篓
    struct Made {
        var id: Int64
        var source: String
        var author: String
        var saved: String
        var read = false
        var starred = false
        var trashed = false
    }

    static let made: [Made] = [
        Made(id: 1, source: "x", author: "alice", saved: "2026-12-02 09:59:59", read: true),     // 今天
        Made(id: 2, source: "x", author: "alice", saved: "2026-12-02 00:00:00", read: true),     // 今天，正好压线
        Made(id: 3, source: "wechat", author: "wx1", saved: "2026-12-01 23:59:59", starred: true),  // 昨天，本周、本月
        Made(id: 4, source: "x", author: "bob", saved: "2026-11-30 00:00:00"),                    // 本周第一刻，上个月
        Made(id: 5, source: "x", author: "bob", saved: "2026-11-29 23:59:59"),                    // 上周，今年
        Made(id: 6, source: "web", author: "", saved: "2026-01-01 00:00:00"),                     // 今年第一刻，没有作者
        Made(id: 7, source: "web", author: "alice", saved: "2025-12-31 23:59:59"),                // 去年；和 X 的 alice 是两位
        Made(id: 8, source: "x", author: "carol", saved: "2026-12-02 08:00:00", trashed: true),   // 废纸篓里的
        Made(id: 9, source: "reddit", author: "dan", saved: "2026-12-02 08:00:00", trashed: true),  // 只剩废纸篓里有的来源
    ]

    @Test("各时间段、各来源、最近 30 天、整理、作者都数得对：分界压线的落在对的一边，废纸篓里的不算，只剩废纸篓里有的来源不列")
    func counts() async throws {
        let library = try Self.library()
        let stats = try await library.stats()
        #expect(stats.saved == StatsAPI.Periods(today: 2, week: 4, month: 3, year: 6, all: 7))
        let sources = Dictionary(uniqueKeysWithValues: stats.sources.map { ($0.source, $0.saved) })
        #expect(sources == [
            "x": StatsAPI.Periods(today: 2, week: 3, month: 2, year: 4, all: 4),
            "wechat": StatsAPI.Periods(today: 0, week: 1, month: 1, year: 1, all: 1),
            "web": StatsAPI.Periods(today: 0, week: 0, month: 0, year: 1, all: 2),
        ])
        // 最近 30 天：11-03 到 12-02，最后一个是今天
        #expect(stats.days.count == StatsAPI.days)
        #expect(Array(stats.days.suffix(4)) == [1, 1, 1, 2])
        #expect(stats.days.dropLast(4).allSatisfy { $0 == 0 })
        // 第 4 条进了一个分类；另一个分类是空的也算一个
        #expect(stats.tidy == StatsAPI.Tidy(unread: 5, starred: 1, unsorted: 6, trashed: 2, categories: 2, authors: 4))
        // 一样多的最近存过的在前；X 的 alice 和网页的 alice 分开
        #expect(stats.topAuthors.map { "\($0.source)/\($0.author.id)/\($0.author.count)" } == ["x/alice/2", "x/bob/2", "wechat/wx1/1", "web/alice/1"])
        #expect(stats.topAuthors.first?.author.name == "alice_h")
    }

    @Test("一条都还没收过：都是 0，30 天每天都是 0，没有来源、没有作者")
    func empty() async throws {
        let library = try Library(root: try Self.root(), now: { Self.at("2026-12-02 10:00:00") }, timeZone: Self.zone)
        let stats = try await library.stats()
        #expect(stats.saved == StatsAPI.Periods(today: 0, week: 0, month: 0, year: 0, all: 0))
        #expect(stats.days == Array(repeating: 0, count: StatsAPI.days))
        #expect(stats.sources.isEmpty && stats.topAuthors.isEmpty)
        #expect(stats.tidy == StatsAPI.Tidy(unread: 0, starred: 0, unsorted: 0, trashed: 0, categories: 0, authors: 0))
    }

    @Test("周日晚上：本周还是从这周一起（不从周日起）；1 号零点：本月就是今天，只算一段；30 天从 29 天前的零点起")
    func edges() {
        let ms = { (text: String) in Int64((Self.at(text).timeIntervalSince1970 * 1000).rounded()) }
        let sunday = StatsEdges(now: Self.at("2026-12-06 23:00:00"), timeZone: Self.zone)
        #expect(sunday.periods == ["2026-01-01", "2026-11-30", "2026-12-01", "2026-12-06", "2026-12-07"].map { ms("\($0) 00:00:00") })
        // 每段 1、2、3、4 条：今天 4，本周从 11-30 起 2+3+4，本月从 12-01 起 3+4，今年全部
        #expect(sunday.periods([1, 2, 3, 4], all: 20) == StatsAPI.Periods(today: 4, week: 9, month: 7, year: 10, all: 20))
        let first = StatsEdges(now: Self.at("2026-12-01 00:00:00"), timeZone: Self.zone)
        #expect(first.periods == ["2026-01-01", "2026-11-30", "2026-12-01", "2026-12-02"].map { ms("\($0) 00:00:00") })
        #expect(first.periods([5, 6, 7], all: 30) == StatsAPI.Periods(today: 7, week: 13, month: 7, year: 18, all: 30))
        #expect(first.days.count == StatsAPI.days + 1 && first.days.first == ms("2026-11-02 00:00:00") && first.days.last == ms("2026-12-02 00:00:00"))
    }

    @Test("接口只给窗口：带 Origin 的不收，只收 GET")
    func route() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        #expect(try await agent.get(StatsAPI.stats, origin: TestAgent.pluginOrigin).status == 403)
        #expect(try await agent.send("POST", StatsAPI.stats, origin: nil).status == 405)
        let reply = try await agent.get(StatsAPI.stats)
        #expect(reply.status == 200)
        // 新的资料库：30 天每天都是 0
        #expect(reply.body["days"] == .array(Array(repeating: .int(0), count: StatsAPI.days)))
    }

    static func root() throws -> URL {
        let root = TestTemp.root.appending(path: "himind-stats-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    /// 照 made 编好的资料库：直接写核心库（小表 item_slots 由触发器跟着改）
    static func library() throws -> Library {
        let root = try root()
        let library = try Library(root: root, now: { at("2026-12-02 10:00:00") }, timeZone: zone)
        let database = try SQLite(path: root.appending(path: Library.Area.database.rawValue).appending(path: CoreDatabase.fileName).path)
        for one in made {
            let saved = CoreDatabase.timestamp(at(one.saved))
            try database.execute("""
                INSERT INTO items (id, source, source_id, url, author_id, author_handle, published_at, saved_at, updated_at, folder, lead,
                                   needs_completion, read_state, starred, trashed_at)
                VALUES (?, ?, ?, 'https://example.invalid', ?, ?, ?, ?, ?, ?, '编的', 0, ?, ?, ?)
                """, [.integer(one.id), .text(one.source), .text("made-\(one.id)"), .text(one.author), .text(one.author.isEmpty ? "" : "\(one.author)_h"),
                      .text(saved), .text(saved), .text(saved), .text("收藏/编的/\(one.id)"), .text(one.read ? "read" : "unread"),
                      .integer(one.starred ? 1 : 0), one.trashed ? .text(saved) : .null])
        }
        try database.execute("""
            INSERT INTO categories (id, name, position, created_at)
            VALUES (1, '读书', 0, '2026-12-01T00:00:00.000Z'), (2, '空的', 1, '2026-12-01T00:00:00.000Z')
            """)
        try database.execute("INSERT INTO item_categories (category_id, item_id, added_at) VALUES (1, 4, '2026-12-01T00:00:00.000Z')")
        return library
    }
}
