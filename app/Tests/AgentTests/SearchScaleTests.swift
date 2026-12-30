import CryptoKit
import Foundation
import Shared
import Testing
@testable import Agent

/// 关键词搜索的规模检查（第 1 段第 18 张工单验收）：五十万条编的中英文混排（和 实验/中文搜索/测搜索.py 一个造法、一样的词表，
/// 每个词都比真数据常见得多，是偏难的情况），走真本地接口：
///   matches：搜到的和「原文里包含这个词」逐条一致（全部命中的都比，不只第一屏）；
///   firstScreen：列表第一屏（最新 50 条）多在 0.1 秒内，最慢的也不过 maxFirstScreen；「共几条」另外数，印出来看。
/// 拆成两条（2026-12-02 用户要求极致优化 CI）：造五十万条、建索引（一个多分钟，只用一个核）和逐条核对不怕和别的检查挤，
/// 工具/跑检查.py 在同时跑的那段先跑 matches，把造好的留在 HIMIND_SCALE_KEEP；firstScreen 量速度，等机器空下来再跑，拿留下的直接用。
/// 没给 HIMIND_SCALE_KEEP、或者留下的不在（matches 没过），firstScreen 自己造一份。
/// 留下的也存进 GitHub 的缓存，下一回接着用（2026-12-23：造一份要好几分钟，核对只要一分来钟）：造法没变（recipe）才用；
/// 表结构变了不用重造，打开时照升级的步子补上，和用户的资料库一样；用存着的对不上，从头造一份再比，两回都对不上才算没过。
@Suite(.enabled(if: ProcessInfo.processInfo.environment["HIMIND_LIST_SCALE"] == "1", "量规模那台才跑：工具/跑Swift测试.py 跑 规模"))
struct SearchScaleTests {
    /// 平时五十万条；按需跑的「百万条」用一百万（ListScaleFixture.swift 里的 ScaleCount）
    static let count = ScaleCount.from(environment: 500_000)
    static let queries = ["鲸", "鲸鹦", "鹦鲸", "鲸鹦研究", "猫", "的", "模型", "代码", "大模型", "提示词工程", "向量检索",
                          "prompt", "prom", "gpt", "AI", "Claude", "@karpathy", "karpathy", "#大模型",
                          "Claude 代码", "苹果 Swift", "睡眠 跑步 咖啡", "鲸鹦 模型"]
    /// 第一屏多数要在这么多毫秒以内（Debug 真 HTTP，含编码）
    static let usualFirstScreen = 100.0
    /// 至少这么多比例的词在 usualFirstScreen 以内
    static let usualShare = 0.8
    /// 最慢的词也不能超过（本机实测最慢 42 毫秒，跑检查的机器慢一些，留出余地）
    static let maxFirstScreen = 250.0
    /// 「共几条」另外数，最慢不能超过（本机实测最慢是一两个字母的英文，约 0.4 秒：只能一条条比）
    static let maxCount = 1500.0
    /// 一句话的（搜索第 10 张），没开语义搜索时走的那条路；一句里全是哪条都有的词、夹着少见的、英文的各一句。规模和词表都比真数据难，宽一些
    static let sentences = ["今天我们的模型训练需要多少成本", "鲸鹦研究用了什么开源数据库", "how to design a better prompt for coding agents"]
    static let maxSentence = 600.0
    /// matches 造好的资料库留在这里给 firstScreen 用（工具/跑检查.py 给的；条数写进名字，五十万和一百万的不混）
    static let kept = ProcessInfo.processInfo.environment["HIMIND_SCALE_KEEP"].map {
        URL(filePath: $0, directoryHint: .isDirectory).appending(path: "搜索-\(count)", directoryHint: .isDirectory)
    }
    static let recipeFile = "造法.txt"
    /// 造法：这个文件里造字、写库的代码，条数，还有搜索把字拆开、变小写的规矩。有一样变了，留下的就不是现在会造出来的那份
    static let recipe: String = {
        let source = (try? String(contentsOfFile: #filePath, encoding: .utf8)) ?? UUID().uuidString
        var random = SearchText.Random(20261024)
        let words = (ScaleText.chinese + ScaleText.english + ScaleText.accounts + ScaleText.topics + ScaleText.rareChars).joined(separator: " ")
        let parts = [source.components(separatedBy: "\nstruct ScaleText {").last ?? "", "\(count)", "\(ItemSearch.version)",
                     ItemSearch.spaced(words), ItemSearch.asciiLower(words), "\((0..<8).map { _ in random.below(1_000_000) })"]
        return SHA256.hash(data: Data(parts.joined(separator: "\n").utf8)).map { String(format: "%02x", $0) }.joined()
    }()

    static func reusable(_ folder: URL) -> Bool {
        (try? String(contentsOf: folder.appending(path: recipeFile), encoding: .utf8)) == recipe
    }

    @Test("五十万条（按需一百万条）：搜到的和原文逐条一致（全部命中的都比，不只第一屏）") func matches() throws {
        let root = TestTemp.root.appending(path: "himind-search-scale-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        var wrong: [String]?
        if let kept = Self.kept, Self.reusable(kept) {
            // 复制一份再用（APFS 上是克隆，一下就好）
            try FileManager.default.copyItem(at: kept, to: root)
            print("SEARCH_SCALE_REUSED \(kept.path)")
            wrong = try? Self.compare(ScaleText(kept: root), at: root)
            if wrong?.isEmpty != true { print("SEARCH_SCALE_REBUILD 用存着的那份对不上，从头造一份再比：\(wrong ?? ["打不开"])") }
        }
        if wrong?.isEmpty != true {
            try? FileManager.default.removeItem(at: root)
            wrong = try Self.compare(Self.build(at: root), at: root)
        }
        #expect(wrong == [])
        // 都对了才留下：数据库已经关上、写回主文件，整个文件夹挪过去
        if let kept = Self.kept, wrong == [] {
            try? FileManager.default.removeItem(at: kept)
            try FileManager.default.createDirectory(at: kept.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: root, to: kept)
            print("SEARCH_SCALE_KEPT \(kept.path)")
        }
    }

    /// 用 ItemPages 写出的同一句条件查出全部命中的，和逐个字节比对的答案一条条比；回对不上的几句
    private static func compare(_ fixture: ScaleText, at root: URL) throws -> [String] {
        let began = ContinuousClock.now
        let path = file(in: root).path
        let database = try CoreDatabase(path: path), raw = try SQLite(path: path)
        try raw.execute("PRAGMA busy_timeout = 5000")
        var wrong: [String] = []
        for query in queries {
            let words = ItemSearch.words(query)
            let clause = try database.pages.clause(ItemPages.Scope(source: "x", search: .init(words: words)))
            let found = try raw.rows("SELECT id FROM items WHERE \(clause.sql) ORDER BY saved_at DESC, id DESC", clause.values).compactMap { $0[0].integer }
            let expected = fixture.matching(words)
            let routes = try words.map { try database.search.route($0, total: count) }
            if found != expected { wrong.append("\(query)（\(routes)）：应有 \(expected.count) 条，搜到 \(found.count) 条") }
            print("SEARCH_SCALE_MATCH \(query) \(routes) \(expected.count)")
        }
        try raw.execute("PRAGMA wal_checkpoint(TRUNCATE)")
        print("SEARCH_SCALE_COMPARE_MS \(milliseconds(began.duration(to: .now)))")
        return wrong
    }

    @Test("五十万条（按需一百万条）：第一屏多在 0.1 秒内，数一共几条不过 1.5 秒") func firstScreen() async throws {
        let began = ContinuousClock.now
        let root = TestTemp.root.appending(path: "himind-search-scale-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        if let kept = Self.kept, Self.reusable(kept) {
            // 复制一份再用（APFS 上是克隆，一下就好）：后台起来会往库里写，留下的那份不动
            try FileManager.default.copyItem(at: kept, to: root)
            print("SEARCH_SCALE_REUSED \(kept.path)")
        } else {
            _ = try Self.build(at: root)
        }

        // 第一屏：真本地接口，取最新 50 条
        let agent = try await TestAgent.start(library: root)
        defer { agent.stop(keepLibrary: true) }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 30
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        var firstScreens: [Double] = []
        for query in Self.queries {
            let q = SearchRoutesTests.encoded(query)
            let first = try Self.url(agent, "/v1/items?q=\(q)&limit=50")
            let filtered = try Self.url(agent, "/v1/items?q=\(q)&limit=50&source=x&filter=unread&from=\(ScaleText.yearAgo * 1000)")
            let counted = try Self.url(agent, "/v1/items/counts?q=\(q)")
            let screen = try await Self.settled(session, first, within: Self.maxFirstScreen)
            firstScreens.append(screen)
            // 数几条的上限宽（平时不到三分之一），热过以后量一回就够，超了 settled 会再量；加筛选的只印出来看，也量一回
            let counting = try await Self.settled(session, counted, runs: 1, within: Self.maxCount)
            let narrowed = try await Self.median(session, filtered, runs: 1)
            let record = ["query": query, "first_ms": screen, "filtered_ms": narrowed, "count_ms": counting] as [String: Any]
            print("SEARCH_SCALE \(String(decoding: try JSONSerialization.data(withJSONObject: record, options: [.sortedKeys]), as: UTF8.self))")
            #expect(screen <= Self.maxFirstScreen, "\(query)：第一屏 \(screen) ms，最慢不能超过 \(Self.maxFirstScreen) ms")
            #expect(counting <= Self.maxCount, "\(query)：数一共几条 \(counting) ms，最慢不能超过 \(Self.maxCount) ms")
        }
        for query in Self.sentences {
            let asked = try Self.url(agent, "\(SemanticAPI.path)?q=\(SearchRoutesTests.encoded(query))")
            let took = try await Self.settled(session, asked, runs: 3, within: Self.maxSentence)
            print("SEARCH_SCALE_SENTENCE \(query) \(took)")
            #expect(took <= Self.maxSentence, "\(query)：一句话 \(took) ms，最慢不能超过 \(Self.maxSentence) ms")
        }
        let usual = Double(firstScreens.filter { $0 <= Self.usualFirstScreen }.count) / Double(firstScreens.count)
        #expect(usual >= Self.usualShare, "第一屏在 \(Self.usualFirstScreen) ms 以内的只有 \(Int(usual * 100))%（\(firstScreens)）")
        print("SEARCH_SCALE_TOTAL_MS \(Self.milliseconds(began.duration(to: .now)))")
    }

    private static func file(in root: URL) -> URL { root.appending(path: "数据库/\(CoreDatabase.fileName)") }

    /// 在 root 下建临时资料库、造五十万条、建好索引；数据库关上、写前日志并回主文件再返回（留给别的进程拷），造的字也写一份在旁边
    private static func build(at root: URL) throws -> ScaleText {
        let began = ContinuousClock.now
        let path = file(in: root)
        try FileManager.default.createDirectory(at: path.deletingLastPathComponent(), withIntermediateDirectories: true)
        // 缓存目录在：不触发和搜索无关的缩略图重建（同 ListScaleTests）
        try FileManager.default.createDirectory(at: root.appending(path: "缓存/缩略图"), withIntermediateDirectories: true)
        _ = try CoreDatabase(path: path.path)
        let raw = try SQLite(path: path.path)
        try raw.execute("PRAGMA busy_timeout = 5000")
        var fixture = ScaleText(count: count)
        try fixture.seed(raw)
        try raw.execute("PRAGMA wal_checkpoint(TRUNCATE)")
        try fixture.keep(in: root)
        try recipe.write(to: root.appending(path: recipeFile), atomically: true, encoding: .utf8)
        print("SEARCH_SCALE_BUILD_MS \(milliseconds(began.duration(to: .now))) \(fixture.timings)")
        print("SEARCH_SCALE_DATABASE_MB \(Double((try FileManager.default.attributesOfItem(atPath: path.path)[.size] as? Int) ?? 0) / 1e6)")
        return fixture
    }

    private static func url(_ agent: TestAgent, _ path: String) throws -> URL {
        try #require(URL(string: "http://127.0.0.1:\(agent.agent.port)\(path)"))
    }

    /// 先热一次，再取 runs 次的中位数（毫秒）
    /// 超了隔两秒再量，最多三回，取最快的一回。平时最慢的词 106 毫秒、离上限很远；2026-12-01 有一回宿主机在跑别的重活，
    /// 两个词一下量到 300 毫秒（待定第 75 张）。真变慢了三回都会超，照样没过
    private static func settled(_ session: URLSession, _ url: URL, runs: Int = 7, within limit: Double) async throws -> Double {
        var best = try await median(session, url, runs: runs)
        for _ in 0..<2 where best > limit {
            print("SEARCH_SCALE_AGAIN \(best) ms 超过 \(limit) ms，隔两秒再量")
            try await Task.sleep(for: .seconds(2))
            best = min(best, try await median(session, url, runs: runs))
        }
        return best
    }

    private static func median(_ session: URLSession, _ url: URL, runs: Int = 7) async throws -> Double {
        let (warm, response) = try await session.data(from: url)
        try #require((response as? HTTPURLResponse)?.statusCode == 200, "\(url)：\(String(decoding: warm, as: UTF8.self))")
        var elapsed: [Double] = []
        for _ in 0..<runs {
            let started = ContinuousClock.now
            _ = try await session.data(from: url)
            elapsed.append(milliseconds(started.duration(to: .now)))
        }
        return elapsed.sorted()[runs / 2]
    }

    static func milliseconds(_ duration: Duration) -> Double {
        Double(duration.components.seconds) * 1000 + Double(duration.components.attoseconds) / 1e15
    }
}

/// 五十万条编的要搜的字，按字节造（Debug 下拼字符串太慢）：每个词的原样、单字索引用的加空格的样子、小写的样子各算一次，拼起来就是整条的
struct ScaleText {
    static let start: Int64 = 1_700_000_000
    /// 筛选检查用的「最近一年」从这里起（秒）
    static let yearAgo = start + 2 * 365 * 86_400

    static let chinese = ("大模型 模型 提示词 提示词工程 智能体 向量 检索 知识库 推理 训练 微调 开源 代码 编程 前端 后端 数据库 服务器 "
        + "产品 设计 体验 用户 增长 创业 投资 融资 公司 团队 招聘 远程 效率 工具 插件 浏览器 手机 电脑 苹果 安卓 "
        + "读书 写作 笔记 学习 方法 习惯 时间 健康 睡眠 跑步 咖啡 旅行 城市 北京 上海 深圳 杭州 东京 猫 狗 "
        + "的 了 是 在 有 的 了 是 今天 昨天 明天 周末 早上 晚上 发现 觉得 其实 真的 非常 特别 一直 已经 还是 可以 应该 "
        + "需要 如果 因为 所以 但是 我们 你们 他们 这个 那个 什么 怎么 为什么 问题 答案 经验 教训 分享 推荐 收藏 转发 "
        + "评论 视频 图片 文章 算法 论文 实验 结果 指标 评测 排行榜 显卡 芯片 内存 速度 成本 价格 免费 付费 订阅 会员 "
        + "上线 发布 更新 版本").split(separator: " ").map(String.init)
    static let english = ("AI LLM GPT ChatGPT GPT-4o Claude Gemini prompt prompts prompting agent agents RAG embedding vector "
        + "model models open source code coding Python Swift JavaScript React iOS macOS Apple Google OpenAI "
        + "OpenAI's Anthropic startup product design growth the and of to in is for with this that it on you").split(separator: " ").map(String.init)
    static let accounts = "@karpathy @sama @elonmusk @ming_notes @amu_tools @AnthropicAI @OpenAI @swyx @levelsio @naval".split(separator: " ").map(String.init)
    static let topics = "#AI #大模型 #独立开发 #读书 #Claude #提示词 #创业".split(separator: " ").map(String.init)
    static let marks = "，。！？、：；".map(String.init)
    static let rareChars = Array("鲸鹦鹉翡翠瑰珀琥麒麟魑魅饕餮磬箫琵琶鼋鼍蝾螈貘獭鸮鹳鹭鸢鹞隼鲲鳐鲟鳗蜥蜴蚺蝮").map(String.init)

    /// 一个词的三种样子
    struct Piece {
        let plain: [UInt8]
        let spaced: [UInt8]
        let lower: [UInt8]
        var length: Int

        init(_ text: String) {
            plain = Array(text.utf8)
            spaced = Array(ItemSearch.spaced(text).utf8)
            lower = Array(ItemSearch.asciiLower(text).utf8)
            length = text.count
        }
    }

    let count: Int
    /// 全部的原样、小写样子接在一起，每条从哪到哪
    private var plain: [UInt8] = []
    private var lower: [UInt8] = []
    private var spaced: [UInt8] = []
    private var ranges: [Range<Int>] = []
    private var spacedRanges: [Range<Int>] = []
    var timings: [String: Double] = [:]

    init(count: Int) {
        self.count = count
        let began = ContinuousClock.now
        var random = SearchText.Random(20261024)
        let pick = { (list: [String]) in list.map(Piece.init) }
        let chinese = pick(Self.chinese), english = pick(Self.english.map { " \($0) " }), accounts = pick(Self.accounts.map { " \($0) " })
        let topics = pick(Self.topics.map { " \($0) " }), marks = pick(Self.marks)
        let rare = pick(Self.rareChars.flatMap { a in Self.rareChars.filter { $0 != a }.map { a + $0 } })
        let rareLong = rare.prefix(200).map { Piece(String(decoding: $0.plain, as: UTF8.self) + "研究") }
        plain.reserveCapacity(count * 200)
        lower.reserveCapacity(count * 200)
        spaced.reserveCapacity(count * 260)
        for _ in 0..<count {
            var pieces: [Piece] = []
            let target = random.chance(0.05) ? 1000 + random.below(2001) : 20 + random.below(141)
            var length = 0
            while length < target {
                let r = Double(random.below(1000)) / 1000
                let piece = r < 0.62 ? random.pick(chinese) : r < 0.85 ? random.pick(english) : r < 0.88 ? random.pick(accounts)
                    : r < 0.90 ? random.pick(topics) : random.pick(marks)
                pieces.append(piece)
                length += piece.length
            }
            if random.chance(0.3) { pieces.insert(random.pick(rare), at: random.below(pieces.count + 1)) }
            if random.chance(0.02) { pieces.insert(random.pick(Array(rareLong)), at: random.below(pieces.count + 1)) }
            let from = plain.count, spacedFrom = spaced.count
            for piece in pieces {
                plain.append(contentsOf: piece.plain)
                lower.append(contentsOf: piece.lower)
                spaced.append(contentsOf: piece.spaced)
            }
            ranges.append(from..<plain.count)
            spacedRanges.append(spacedFrom..<spaced.count)
        }
        timings["generate"] = SearchScaleTests.milliseconds(began.duration(to: .now))
    }

    /// 小写的原文和每条多长写成两个文件；核对只用这两样
    private static let files = ["原文-小写.txt", "原文-每条多长"]

    func keep(in folder: URL) throws {
        try Data(lower).write(to: folder.appending(path: Self.files[0]))
        try ranges.map { UInt32($0.count) }.withUnsafeBytes { Data($0) }.write(to: folder.appending(path: Self.files[1]))
    }

    /// 上回造好写下的那份：只能拿来核对，不能再写库
    init(kept folder: URL) throws {
        lower = [UInt8](try Data(contentsOf: folder.appending(path: Self.files[0])))
        let sizes = try Data(contentsOf: folder.appending(path: Self.files[1])).withUnsafeBytes { Array($0.bindMemory(to: UInt32.self)) }
        count = sizes.count
        ranges.reserveCapacity(count)
        var end = 0
        for size in sizes {
            ranges.append(end..<end + Int(size))
            end += Int(size)
        }
        guard end == lower.count else { throw CocoaError(.fileReadCorruptFile) }
    }

    /// 第 n 条（从 1 数）的编号就是 n，保存时间随机散在三年里
    mutating func seed(_ database: SQLite) throws {
        var began = ContinuousClock.now
        try database.transaction {
            try database.execute("""
                WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < ?),
                dated AS (SELECT i, strftime('%Y-%m-%dT%H:%M:%fZ', ? + ((i * 7919 + (i % 101) * 104729) % (3 * 365 * 86400)), 'unixepoch') AS saved FROM n)
                INSERT INTO items (id, source, source_id, url, author_id, author_handle, published_at, saved_at, updated_at, folder, lead, read_state)
                SELECT i, CASE WHEN i % 10 < 8 THEN 'x' ELSE 'other' END, 'scale-' || i, 'https://x.com/i/status/' || i, 'a' || (i % 1000), 'a' || (i % 1000),
                       saved, saved, saved, '收藏/X/搜索规模检查/' || i, '', CASE WHEN i % 3 = 0 THEN 'read' ELSE 'unread' END FROM dated
                """, [.integer(Int64(count)), .integer(Self.start)])
            try database.execute("INSERT INTO item_previews (item_id, author_name) SELECT id, author_handle FROM items")
        }
        timings["items"] = SearchScaleTests.milliseconds(began.duration(to: .now))
        began = .now
        // 建索引时不边写边合并、缓存开大、不等写盘：最后 optimize 照样并成一整块，建出来的和原来一样，少花约三成（2026-12-02 本机量的 42 秒 → 30 秒）。
        // 建完把合并改回默认（4），后台起来以后照常；缓存、写盘两样只管检查自己这个连接（之后只拿它读），不进库
        try database.execute("PRAGMA cache_size = -524288")
        try database.execute("PRAGMA synchronous = OFF")
        for table in ["search_tri", "search_uni"] { try database.execute("INSERT INTO \(table) (\(table), rank) VALUES ('automerge', 0)") }
        try database.transaction {
            for chunk in stride(from: 0, to: count, by: 400) {
                let rows = chunk..<min(chunk + 400, count)
                let marks = rows.map { _ in "(?, ?, \(ItemSearch.version))" }.joined(separator: ", ")
                try database.execute("INSERT INTO item_search (item_id, body, version) VALUES \(marks)",
                                     rows.flatMap { [.integer(Int64($0 + 1)), .text(String(decoding: plain[ranges[$0]], as: UTF8.self))] })
            }
            try database.execute("INSERT INTO search_tri (rowid, body) SELECT item_id, body FROM item_search")
            for chunk in stride(from: 0, to: count, by: 400) {
                let rows = chunk..<min(chunk + 400, count)
                let marks = rows.map { _ in "(?, ?)" }.joined(separator: ", ")
                try database.execute("INSERT INTO search_uni (rowid, body) VALUES \(marks)",
                                     rows.flatMap { [.integer(Int64($0 + 1)), .text(String(decoding: spaced[spacedRanges[$0]], as: UTF8.self))] })
            }
            try database.execute("INSERT INTO search_tri (search_tri) VALUES ('optimize')")
            try database.execute("INSERT INTO search_uni (search_uni) VALUES ('optimize')")
        }
        timings["index"] = SearchScaleTests.milliseconds(began.duration(to: .now))
        for table in ["search_tri", "search_uni"] { try database.execute("INSERT INTO \(table) (\(table), rank) VALUES ('automerge', 4)") }
        try database.execute("ANALYZE")
    }

    /// 标准答案：来源是 x、小写的原文里包含每个词的小写样子（逐个字节比，UTF-8 不会在字中间对上），从新到旧
    func matching(_ words: [String]) -> [Int64] {
        let needles = words.map { Array(ItemSearch.asciiLower($0).utf8) }
        var hits: [Int] = []
        lower.withUnsafeBytes { all in
            for (index, range) in ranges.enumerated() where (index + 1) % 10 < 8 {
                let body = UnsafeRawBufferPointer(rebasing: all[range])
                if needles.allSatisfy({ needle in needle.withUnsafeBytes { memmem(body.baseAddress!, body.count, $0.baseAddress!, $0.count) != nil } }) {
                    hits.append(index + 1)
                }
            }
        }
        // 保存时间照 seed 的算法：从新到旧，同一刻编号大的在前
        let saved = { (i: Int) in (Int64(i) * 7919 + Int64(i % 101) * 104_729) % (3 * 365 * 86_400) }
        return hits.sorted { saved($0) == saved($1) ? $0 > $1 : saved($0) > saved($1) }.map(Int64.init)
    }
}
