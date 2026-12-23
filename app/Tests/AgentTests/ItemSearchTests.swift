import Foundation
import Testing
@testable import Agent

// 关键词搜索（第 1 段第 18 张工单，ItemSearch）：每个词走哪条路、搜到的和「原文里包含这个词」逐条一致、几个词都要有、
// 英文不分大小写、改了原文跟着换、收藏删掉了索引跟着删。用编的中英文混排（和 实验/中文搜索/测搜索.py 一个造法，条数少）；
// 五十万条的速度和逐条一致在 SearchScaleTests。
@Suite struct ItemSearchTests {
    /// 编的一份：count 条，每条一段要搜的字
    struct Fixture {
        let database: CoreDatabase
        let path: URL
        var bodies: [Int64: String] = [:]

        init(count: Int, seed: UInt64 = 20261118) throws {
            path = TestTemp.root.appending(path: "himind-search-\(UUID().uuidString).sqlite")
            database = try CoreDatabase(path: path.path)
            let raw = try SQLite(path: path.path)
            var random = SearchText.Random(seed)
            try raw.transaction {
                for n in 1...count {
                    let body = SearchText.make(&random)
                    let saved = CoreDatabase.timestamp(Date(timeIntervalSince1970: 1_700_000_000 + Double(n) * 600))
                    try raw.execute("""
                        INSERT INTO items (id, source, source_id, url, author_id, author_handle, published_at, saved_at, updated_at, folder, lead)
                        VALUES (?, 'x', ?, 'https://x.com/i/status/1', 'a', 'a', ?, ?, ?, ?, '')
                        """, [.integer(Int64(n)), .text("s\(n)"), .text(saved), .text(saved), .text(saved), .text("收藏/X/搜索检查/\(n)")])
                    bodies[Int64(n)] = body
                }
            }
            // 一起写完再落盘（真后台也是和收藏一起写的）：一条条各自落盘，1500 条要写七千多回硬盘
            let index = ItemSearch(raw)
            try raw.transaction { for (id, body) in bodies { try index.record(item: id, text: body) } }
        }

        func remove() { try? FileManager.default.removeItem(at: path) }

        /// 搜到的编号（取一大段，全拿回来）
        func search(_ query: String, limit: Int = 3000) throws -> [Int64] {
            let scope = ItemPages.Scope(source: "x", search: .init(words: ItemSearch.words(query)))
            return try database.pages.page(scope, at: .newest, limit: limit)?.items.map(\.id) ?? []
        }

        /// 标准答案：原文里包含每个词的，从新到旧
        func expected(_ query: String) -> [Int64] {
            let words = ItemSearch.words(query).map(ItemSearch.asciiLower)
            return bodies.filter { _, body in words.allSatisfy(ItemSearch.asciiLower(body).contains) }.keys.sorted(by: >)
        }
    }

    @Test("每个词走哪条路：三个字以上走三字索引，少见的一两个汉字走单字索引，常见的和短英文逐条比对") func routes() throws {
        let fixture = try Fixture(count: 1500)
        defer { fixture.remove() }
        let route = { (word: String) in try fixture.database.search.route(word, total: 1500) }
        #expect(try route("gpt") == .trigram)
        #expect(try route("提示词") == .trigram)
        #expect(try route("@karpathy") == .trigram)
        #expect(try route("鲸") == .unigram)
        #expect(try route("鲸鹦") == .unigram)
        #expect(try route("的") == .scan)
        #expect(try route("模型") == .scan)
        #expect(try route("AI") == .scan)
        #expect(try route("4o") == .scan)
        // 一个常见、一个少见：照少见的那个算
        #expect(try route("的鲸") == .unigram)
    }

    // 一份 1500 条的，这些词挨个搜。原来一个词编一份，二十九份一起编，霸着全部线程好一阵：
    // 忙的时候，同时跑的别的检查要后台回句话，两分钟都轮不到（2026-12-23 CI，SettingsRoutesTests「120 秒没等到回话」）
    @Test("搜到的和「原文里包含这个词」逐条一致：几个词都要有，英文不分大小写，顺序从新到旧") func matchesText() throws {
        let fixture = try Fixture(count: 1500)
        defer { fixture.remove() }
        for query in [
            "鲸", "鲸鹦", "鹦鲸", "鲸鹦研究", "猫", "的", "模型", "代码", "大模型", "提示词工程", "向量检索",
            "prompt", "prom", "gpt", "GPT", "AI", "ai", "Claude", "claude", "@karpathy", "karpathy", "#大模型", "4o",
            "Claude 代码", "苹果 Swift", "睡眠 跑步 咖啡", "鲸鹦 模型", "qt", "鲸 AI",
        ] {
            // 防：走索引的漏掉、跨标点连上的多搜，常见的词逐条比对比漏
            #expect(try fixture.search(query) == fixture.expected(query), "\(query)")
        }
    }

    @Test("单字索引里挨着、原文里隔着标点的不算：「鼋，鼍」搜「鼋鼍」搜不到") func punctuation() throws {
        var fixture = try Fixture(count: 200)
        defer { fixture.remove() }
        for (id, text) in [(Int64(1), "看到一只鼋，鼍在旁边"), (2, "鼋鼍是编出来的词")] {
            try fixture.database.search.record(item: id, text: text)
            fixture.bodies[id] = text
        }
        #expect(try fixture.database.search.route("鼋鼍", total: 200) == .unigram)
        #expect(try fixture.search("鼋鼍") == [2])
        #expect(try fixture.search("鼋鼍") == fixture.expected("鼋鼍"))
    }

    @Test("改了原文跟着换：旧词搜不到、新词搜得到；收藏删掉了两份索引都跟着删") func updatesAndDeletes() throws {
        let fixture = try Fixture(count: 200)
        defer { fixture.remove() }
        try fixture.database.search.record(item: 5, text: "原来写的是麒麟和 Zebrafish")
        #expect(try fixture.search("麒麟") == [5])
        #expect(try fixture.search("zebrafish") == [5])
        try fixture.database.search.record(item: 5, text: "改成了貘獭和 Okapi")
        #expect(try fixture.search("麒麟") == [])
        #expect(try fixture.search("zebrafish") == [])
        #expect(try fixture.search("貘獭") == [5])
        #expect(try fixture.search("okapi") == [5])
        // 彻底删除、合并删掉一行收藏：要搜的字跟着删（foreign_keys），两份索引也跟着删（触发器），不留找得到却取不出来的
        let raw = try SQLite(path: fixture.path.path)
        try raw.execute("PRAGMA foreign_keys = ON")
        try raw.execute("DELETE FROM items WHERE id = 5")
        #expect(try raw.rows("SELECT COUNT(*) FROM item_search WHERE item_id = 5")[0][0].integer == 0)
        #expect(try raw.rows("SELECT COUNT(*) FROM search_tri WHERE search_tri MATCH '\"Okapi\"'")[0][0].integer == 0)
        #expect(try raw.rows("SELECT COUNT(*) FROM search_uni WHERE search_uni MATCH '\"貘 獭\"'")[0][0].integer == 0)
    }

    @Test("打的字拆成词：空格隔开，去掉重复的（不分大小写），太多太长的截掉；符号也当字找") func words() throws {
        #expect(ItemSearch.words("  Claude   代码 claude\t代码 ") == ["Claude", "代码"])
        #expect(ItemSearch.words("") == [])
        #expect(ItemSearch.words((1...20).map(String.init).joined(separator: " ")).count == ItemSearch.maxWords)
        #expect(ItemSearch.words(String(repeating: "字", count: 300)) == [String(repeating: "字", count: ItemSearch.maxWordLength)])
        let fixture = try Fixture(count: 50)
        defer { fixture.remove() }
        try fixture.database.search.record(item: 3, text: #"他说 "a*b" 和 C++ (还有 %_ 这些)"#)
        // 防：引号、星号、百分号被当成全文索引、LIKE 的语法，搜不到或报错
        for word in [#""a*b""#, "C++", "%_", "(还有"] { #expect(try fixture.search(word) == [3], "\(word)") }
    }

    // 假外框照这几个例子算（web/src/bridge/lib/fake/fakeSnippet.test.ts），改了两边一起改
    @Test("搜到的那句（待定第 44 张）：第一处有词的那一行，作者名字、@账号不算；词前留几个字，太长截掉、两头写「…」；英文不分大小写；只在名字里搜到是 nil") func snippet() {
        let author: Set<String> = ["Claude 粉丝", "@fan"]
        // 防：名字里有词，每一行下面都露出名字（行上本来就看得见）
        #expect(ItemSearch.snippet(of: "Claude 粉丝\n@fan\n今天天气", words: ["claude"], skipping: author) == nil)
        #expect(ItemSearch.snippet(of: "Claude 粉丝\n@fan\n长文标题\n正文里说 CLAUDE code 很好用", words: ["claude"], skipping: author) == "正文里说 CLAUDE code 很好用")
        // 词在很长的一段中间：前面留 16 个字，一共 120 个字，两头写「…」（防：露出来的那句看不到词）
        let long = String(repeating: "甲", count: 40) + "Claude" + String(repeating: "乙", count: 200)
        let cut = ItemSearch.snippet(of: long, words: ["claude"], skipping: [])
        #expect(cut == "…" + String(repeating: "甲", count: 16) + "Claude" + String(repeating: "乙", count: 98) + "…")
        // 几个词：哪个先出现从哪个起；没有词、没搜到是 nil
        #expect(ItemSearch.snippet(of: "前面没有\n乙在前 甲在后", words: ["甲", "乙"], skipping: []) == "乙在前 甲在后")
        #expect(ItemSearch.snippet(of: "什么都没有", words: ["claude"], skipping: []) == nil)
        #expect(ItemSearch.snippet(of: "claude", words: [], skipping: []) == nil)
    }
}

/// 编的中英文混排：和 实验/中文搜索/测搜索.py 一个造法（词表短一点）；少见的字只在少数几条里
enum SearchText {
    struct Random {
        var state: UInt64
        init(_ seed: UInt64) { state = seed }
        mutating func next() -> UInt64 {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return state >> 33
        }
        mutating func below(_ n: Int) -> Int { Int(next() % UInt64(n)) }
        mutating func chance(_ p: Double) -> Bool { Double(next() % 1_000_000) / 1_000_000 < p }
        mutating func pick<T>(_ list: [T]) -> T { list[below(list.count)] }
    }

    static let chinese = ("大模型 模型 提示词 提示词工程 智能体 向量 检索 知识库 推理 训练 开源 代码 编程 数据库 产品 设计 用户 创业 工具 插件 "
        + "读书 写作 笔记 学习 效率 睡眠 跑步 咖啡 城市 北京 上海 猫 狗 苹果 的 了 是 在 有 的 了 今天 其实 真的 可以 我们 这个 问题 "
        + "经验 分享 推荐 视频 图片 文章 算法 论文 结果 评测 显卡 芯片 速度 价格 免费 发布 更新 版本").split(separator: " ").map(String.init)
    static let english = ("AI LLM GPT ChatGPT GPT-4o Claude Gemini prompt prompts prompting agent agents RAG embedding vector model models "
        + "open source code coding Python Swift JavaScript React iOS macOS Apple Google OpenAI the and of to in is for with this that").split(separator: " ").map(String.init)
    static let accounts = "@karpathy @sama @ming_notes @amu_tools @AnthropicAI @swyx @levelsio".split(separator: " ").map(String.init)
    static let topics = "#AI #大模型 #独立开发 #读书 #Claude #提示词".split(separator: " ").map(String.init)
    static let marks = "，。！？、：；".map(String.init)
    static let rareChars = Array("鲸鹦鹉翡翠瑰珀琥麒麟貘獭鸮鹳").map(String.init)
    static let rareWords = rareChars.flatMap { a in rareChars.filter { $0 != a }.map { a + $0 } }

    static func make(_ random: inout Random) -> String {
        var pieces: [String] = []
        let target = random.chance(0.05) ? 600 + random.below(1000) : 20 + random.below(140)
        var length = 0
        while length < target {
            let r = Double(random.below(1000)) / 1000
            let piece = r < 0.62 ? random.pick(chinese)
                : r < 0.85 ? " \(random.pick(english)) "
                : r < 0.88 ? " \(random.pick(accounts)) "
                : r < 0.90 ? " \(random.pick(topics)) "
                : random.pick(marks)
            pieces.append(piece)
            length += piece.count
        }
        if random.chance(0.12) { pieces.insert(random.pick(rareWords), at: random.below(pieces.count + 1)) }
        if random.chance(0.02) { pieces.insert(random.pick(rareWords) + "研究", at: random.below(pieces.count + 1)) }
        if random.chance(0.01) { pieces.insert(" Qt ", at: random.below(pieces.count + 1)) }
        return pieces.joined().trimmingCharacters(in: .whitespaces)
    }
}
