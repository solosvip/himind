import Foundation
import Shared
import Testing
@testable import Agent

/// 单独启动，避免和应用的小测试争 CPU、重复造十万条。条数见 ListScaleFixture.count（按需跑一百万条）。
@Suite(.enabled(if: ProcessInfo.processInfo.environment["HIMIND_LIST_SCALE"] == "1", "量规模那台才跑：工具/跑Swift测试.py 跑 规模"))
struct ListScaleTests {
    private struct Route {
        let name: String
        let path: String
        let maximumP90: Double
        var ids: [Int64]? = nil
        var start: Int? = nil
        var counts: [Int]? = nil
    }

    @Test("十万条（按需一百万条）：真实 HTTP 回话正确，比较保存时间索引与来源＋保存时间索引")
    func hundredThousand() async throws {
        let began = ContinuousClock.now
        let fixture = ListScaleFixture()
        let root = TestTemp.root.appending(path: "himind-list-scale-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = root.appending(path: "数据库")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let path = folder.appending(path: CoreDatabase.fileName).path
        _ = try CoreDatabase(path: path)
        let database = try SQLite(path: path)
        try database.execute("PRAGMA busy_timeout = 5000")
        try fixture.seed(database)
        // 模拟已有缩略图的资料库。这个目录缺失表示整个缓存被清掉，真后台会撤销所有版本并重建图片。
        // 此检查只测列表里的地址，不测图片字节；不应触发与测速无关的四十万张图片重建。
        try FileManager.default.createDirectory(at: root.appending(path: "缓存/缩略图"), withIntermediateDirectories: true)
        // 即使将来正式迁移加入这个索引，比较的第一组仍只在临时库中撤掉候选索引。
        try database.execute("DROP INDEX IF EXISTS \(ListScaleFixture.indexName)")
        try #require(try database.rows("SELECT COUNT(*) FROM items")[0][0].integer == Int64(ListScaleFixture.count))
        let agent = try await TestAgent.start(library: root)
        defer { agent.stop(keepLibrary: true) }
        #expect(!FileManager.default.fileExists(atPath: root.appending(path: "收藏/X/规模检查").path))
        let routes = Self.routes(fixture)
        let configuration = URLSessionConfiguration.ephemeral
        // 每次都向真实后台收完整回话，不能让客户端的内存缓存代答。
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 30
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        var original: [String: Data] = [:]
        let ruler = try MachineRuler()
        for phase in ["saved_only", "source_saved"] {
            if phase == "source_saved" { try database.execute(ListScaleFixture.indexSQL) }
            // 两组都用这份编造数据的统计量，避免 SQLite 将唯一来源误估为少数行而选错索引。
            try database.execute("ANALYZE")
            let plans = try ListScaleFixture.plans(database)
            print("LIST_SCALE_PLAN \(phase) \(plans)")
            for route in routes {
                let url = try #require(URL(string: "http://127.0.0.1:\(agent.agent.port)\(route.path)"))
                let (warm, response) = try await session.data(from: url)
                try Self.check(warm, response, route: route, fixture: fixture)
                if let previous = original[route.name] {
                    try #require(warm == previous, "加索引前后每条回话完全相同：\(route.name)")
                } else {
                    original[route.name] = warm
                }
                // 机器有快有慢，上限照尺子折算（MachineRuler）；超了再等一等重量，回回都超才算没过
                var verdict = MachineRuler.Verdict.fine
                var p90 = 0.0
                for wait in phase == "source_saved" ? Self.waits : [0] {
                    try await Task.sleep(for: .seconds(wait))
                    // 没加索引的那组只作对照、不判快慢：平时各量一回，专门跑一百万条时才也量十回
                    let runs = phase == "source_saved" || ListScaleFixture.count > 100_000 ? 10 : 1
                    // 量前量后各量一回尺子，取慢的：机器中途变慢也算得进去
                    let before = try ruler.measure()
                    let values = try await Self.measure(url, on: session, expecting: warm, route: route, runs: runs)
                    let machine = max(before, try ruler.measure())
                    let count = values.count
                    p90 = values[Int(ceil(Double(count) * 0.9)) - 1]
                    verdict = MachineRuler.judge(p90, limit: route.maximumP90, ruler: machine)
                    let record: [String: Any] = [
                        "phase": phase, "route": route.name, "samples": count, "waited_s": wait,
                        "median_ms": (values[(count - 1) / 2] + values[count / 2]) / 2,
                        "ruler_ms": machine, "p90_ms": p90, "p90_limit_ms": route.maximumP90,
                        "max_ms": values[count - 1], "body_bytes": warm.count,
                    ]
                    let json = try JSONSerialization.data(withJSONObject: record, options: [.sortedKeys])
                    print("LIST_SCALE \(String(decoding: json, as: UTF8.self))")
                    if verdict == .fine { break }
                }
                guard phase == "source_saved" else { continue }
                switch verdict {
                case .fine: break
                case .slow(let limit):
                    Issue.record("""
                        \(route.name): 量了 \(Self.waits.count) 回都超，最后一回 P90 \(p90) ms，照这台机器的快慢折算后上限 \(limit) ms，\
                        原来 \(route.maximumP90) ms（Debug 真 HTTP，含编码、不含网页）
                        """)
                case .unsure(let times):
                    // 不算过也不算没过：在检查页上挂一条提醒（看检查.py 也印）
                    print("::warning title=量不准::\(route.name)：这台机器慢到平时的 \(times) 倍，P90 \(p90) ms 说明不了代码快慢，这一样没判")
                }
            }
        }
        print("LIST_SCALE_TOTAL_MS \(Self.milliseconds(began.duration(to: .now)))")
    }

    /// 第一回马上量；超了等这么多秒再量。机器快慢由尺子管，这里只躲旁边一阵一阵的活
    private static let waits = [0, 5, 10]

    /// 同一个地址连问 runs 次，每次多少毫秒，从小到大排好
    private static func measure(_ url: URL, on session: URLSession, expecting warm: Data, route: Route, runs: Int) async throws -> [Double] {
        var elapsed: [Double] = []
        for _ in 0..<runs {
            let started = ContinuousClock.now
            let (data, response) = try await session.data(from: url)
            elapsed.append(milliseconds(started.duration(to: .now)))
            // 计时止于收完 HTTP 字节，不把检查端解码、断言的耗时混进后台速度。
            try #require((response as? HTTPURLResponse)?.statusCode == 200)
            try #require(data == warm, "重复请求的回话完整一致：\(route.name)")
        }
        return elapsed.sorted()
    }

    private static func routes(_ fixture: ListScaleFixture) -> [Route] {
        let rows = fixture.rows
        // 深处：排第九成的那条（十万条时第 90000 条）
        let at = rows.count / 10 * 9 - 1
        let deep = rows[at].id
        let days = ListScaleFixture.edges(component: .day)
        let months = ListScaleFixture.edges(component: .month)
        let lookup = stride(from: 0, to: rows.count, by: rows.count / 40).map { rows[$0].id }
        // 审定的统一门槛（平时的机器上；慢的机器照 MachineRuler 折算）：本机和 CI 的 Debug 真 HTTP，含查询、编码及收全字节，不含网页。
        // 每路十次样本的 P90；仅约束加索引后的正式路径，无候选索引的一组用于对照回退（平时只量一回）。
        return [
            Route(name: "newest_3000", path: "/v1/items?source=x&limit=3000", maximumP90: 400, ids: rows.prefix(3000).map(\.id), start: 0),
            Route(name: "around_\(at + 1)_3000", path: "/v1/items?source=x&limit=3000&around=\(deep)",
                  maximumP90: 400, ids: rows[at - 1499...at + 1500].map(\.id), start: at - 1499),
            Route(name: "around_\(at + 1)_1000", path: "/v1/items?source=x&limit=1000&around=\(deep)",
                  maximumP90: 150, ids: rows[at - 499...at + 500].map(\.id), start: at - 499),
            Route(name: "around_\(at + 1)_50", path: "/v1/items?source=x&limit=50&around=\(deep)",
                  maximumP90: 30, ids: rows[at - 24...at + 25].map(\.id), start: at - 24),
            Route(name: "oldest_3000", path: "/v1/items?source=x&limit=3000&around=\(rows.last!.id)",
                  maximumP90: 500, ids: rows.suffix(3000).map(\.id), start: rows.count - 3000),
            Route(name: "rank_\(at + 1)", path: "/v1/items?source=x&limit=1&around=\(deep)", maximumP90: 25, ids: [deep], start: at),
            Route(name: "counts_365_days", path: "/v1/items/counts?source=x&edges=\(days.map(String.init).joined(separator: ","))", maximumP90: 35, counts: fixture.counts(edges: days)),
            Route(name: "counts_60_months", path: "/v1/items/counts?source=x&edges=\(months.map(String.init).joined(separator: ","))", maximumP90: 35, counts: fixture.counts(edges: months)),
            Route(name: "lookup_40", path: "/v1/items/lookup?ids=\(lookup.reversed().map(String.init).joined(separator: ","))", maximumP90: 15, ids: lookup),
        ]
    }

    private static func check(_ data: Data, _ response: URLResponse, route: Route, fixture: ListScaleFixture) throws {
        try #require((response as? HTTPURLResponse)?.statusCode == 200, "\(route.name)")
        if let counts = route.counts {
            let result = try WindowAPI.decoder.decode(WindowAPI.Counts.self, from: data)
            try #require(result.total == ListScaleFixture.count)
            try #require(result.counts == counts, "天、月的每一段都与编造清单相同")
            try #require(result.newest == Date(timeIntervalSince1970: Double(fixture.rows.first!.seconds)))
            try #require(result.oldest == Date(timeIntervalSince1970: Double(fixture.rows.last!.seconds)))
            return
        }
        let items: [WindowAPI.Item]
        if let start = route.start {
            let result = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: data)
            try #require(result.start == start)
            try #require(result.total == ListScaleFixture.count)
            items = result.items
        } else {
            items = try WindowAPI.decoder.decode(WindowAPI.Items.self, from: data).items
        }
        try #require(items.map(\.id) == route.ids)
        let complete = items.allSatisfy { item in
            item.source == "x" && item.authorName == "规模作者\(item.id % 1000)" && item.avatar != nil &&
                item.lead == ListScaleFixture.lead && item.needsCompletion == (item.id % 19 == 0) &&
                item.stats?.views == item.id * 101 && item.media.count == 4 &&
                item.media.enumerated().allSatisfy { index, media in
                    media.thumb != nil && media.width == 640 + index * 100 && media.height == 480 + index * 50
                }
        }
        try #require(complete, "条数再多也要带完整作者、四图、互动数和待补全状态")
    }

    private static func milliseconds(_ duration: Duration) -> Double {
        let parts = duration.components
        return Double(parts.seconds) * 1000 + Double(parts.attoseconds) / 1e15
    }
}
