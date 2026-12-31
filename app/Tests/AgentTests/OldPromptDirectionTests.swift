import Foundation
import Shared
import Testing
@testable import Agent

/// 知识库以前自带的「提示词」方向退下来（提示词第 09 张）：没动过的，那几条收藏自己重新整理、出现在「提示词」那一页；动过的整个留着，往后是用户自己的方向。
/// 老资料库照那时候的样子摆：说明是 Samples/knowledge/old-prompts-direction.json（以前放进资料库的原文，一字没改）。内容全是编的。
@Suite struct OldPromptDirectionTests {
    typealias G = PromptGatherTests
    typealias K = KnowledgeLibraryTests
    typealias T = FakeTweets
    typealias Page = PromptPageTests
    typealias Pick = PromptModel.Pick

    private static let old = OldPromptDirection.id
    /// 那时候的词表多一张
    private static let oldWords = BuiltInDirections.words + "\n提示词用途: 视频、图片、写作、其他\n"

    /// 把资料库摆成自带五份方向的时候
    static func age(_ library: Library) async throws {
        _ = try await library.knowledgeDirections()
        let tests = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let sample = try Data(contentsOf: tests.appending(path: "Samples/knowledge/old-prompts-direction.json"))
        let text = try #require(try JSONDecoder().decode([String: String].self, from: sample)["text"])
        try await library.withKnowledge { store in
            let file = store.directions.folder.appending(path: "提示词.md")
            try Data(text.utf8).write(to: file)
            try Data(oldWords.utf8).write(to: store.directions.folder.appending(path: WordLists.file))
            let version = try #require(DirectionFile(file)).version
            try store.database.execute("""
                UPDATE settings SET value = json_set(value, '$.installed.\(old)', ?, '$.installed.words', ?) WHERE key = '\(DirectionFiles.setting)'
                """, [.text(version), .text(KnowledgeTable.digest(oldWords))])
        }
    }

    /// 照「提示词」方向拆出这几份，回它们的号
    @discardableResult
    static func split(_ library: Library, _ item: String, _ titles: String...) async throws -> [String] {
        let version = try await library.knowledgeText(of: "x/\(item)").version
        let file = try #require(try await library.knowledgeDirections().directions.first { $0.id == old })
        let entries = titles.map { title in
            Knowledge.Split.Entry(title: title, summary: "编的一句摘要", stake: nil, fields: [], body: "", media: nil, quotes: [], claims: [])
        }
        return try await library.storeSplit(.init(item: "x/\(item)", textVersion: version, direction: old, directionVersion: file.version, model: "编的模型",
                                                  entries: entries, none: nil)).entries
    }

    private static func names(_ library: Library) async throws -> [String] { try await library.knowledgeDirections().directions.map(\.name) }
    /// 知识库里还列着的，照这个方向拆出来的几份
    private static func entries(_ library: Library, _ direction: String) async throws -> Set<String> {
        let listed = "SELECT id FROM kb_entries WHERE direction = ? AND aside_at IS NULL AND removed_at IS NULL"
        return Set(try await library.withKnowledge { try $0.database.rows(listed, [.text(direction)]) }.compactMap { $0[0].text })
    }
    private static func words(_ library: Library) async throws -> String {
        try String(contentsOf: await library.root.appending(path: "\(DirectionFiles.folderName)/\(WordLists.file)"), encoding: .utf8)
    }
    private static func jobs(_ library: Library) async throws -> Int64? {
        try await library.withKnowledge { try $0.database.rows("SELECT COUNT(*) FROM prompt_jobs") }.first?[0].integer
    }

    @Test("没动过的：方向和词表里那一张拿走，拆出来的几份移出知识库，别的方向、条目照旧；那几条收藏自己整理好，出现在「提示词」那一页，一条收藏只排一回") func moves() async throws {
        let model = PromptModel(Pick(G.boat, title: "漂着的纸船"), Pick(G.window, title: "窗台上的纸船"))
        let before = try await G.start(model), library = before.agent.library
        try await Self.age(library)
        let both = try await G.save(before, [T.tweet("100", text: "\(G.boat)\n\n\(G.window)")])
        let two = try await Self.split(library, "100", "木桌上的纸船", "窗台上的纸船")
        let method = try await TopicUsesTests.entry(library, "300", TopicUsesTests.writing, "先抛一个问题")
        // 随手拨过的两个开关不算动过
        for field in ["on", "preset"] { _ = try await KnowledgeTreeTests.change(library, .init(op: .edit, id: Self.old, field: field, on: false)) }
        #expect(try await Self.entries(library, Self.old) == Set(two))
        #expect(two.count == 2, "检查自己的准备")
        before.stop(keepLibrary: true)

        let after = try await G.start(model, choose: false, on: before.library), now = after.agent.library
        defer { after.stop() }
        #expect(try await Self.names(now) == ["知识点", "写作方法", "选题", "工具"])
        #expect(try await Self.words(now) == BuiltInDirections.words)
        #expect(!BuiltInDirections.words.contains("提示词用途"))
        #expect(!FileManager.default.fileExists(atPath: after.library.appending(path: "拆解方向/提示词.md").path))
        #expect(try await Self.entries(now, Self.old).isEmpty)
        #expect(try await Self.entries(now, TopicUsesTests.writing) == [method])
        #expect(try await G.settled(after, both) == .init(phase: .done, made: 2, missed: 0))
        #expect(try await Page.reply(after).prompts.map(\.text) == [G.boat, G.window])
        #expect(try await Self.jobs(now) == 1)
        #expect(model.asked.count == 1, "防：一条收藏拆出过两份，花两回钱")
    }

    @Test("没给「整理提示词」选模型的：那几条先记着，页上说得出为什么没整理，一分钱不花；选了自己接着整理；中间又改成不使用也不丢") func waits() async throws {
        let model = PromptModel(Pick(G.boat)), before = try await G.start(model, choose: false)
        try await Self.age(before.agent.library)
        let item = try await G.save(before, [T.tweet("100", text: G.boat)])
        try await Self.split(before.agent.library, "100", "漂着的纸船")
        before.stop(keepLibrary: true)

        let after = try await G.start(model, choose: false, on: before.library), left = "未选择整理提示词的模型"
        defer { after.stop() }
        #expect(try await Page.reply(after).coming == [.init(item: item, phase: .failed, problem: left)])
        model.now { _, _ in .fails(.init(message: "这一条不肯答", reach: .thisOne)) }
        try await G.use(after, "fake")
        #expect(try await G.settled(after, item).problem == "这一条不肯答", "防：接口不让过的内容自己一遍遍再送")
        try await G.use(after, nil)
        #expect(try await Page.reply(after).coming == [.init(item: item, phase: .failed, problem: left)], "防：改成不使用，挪过来的那几条就再也没人整理")
        model.now(Pick(G.boat))
        try await G.use(after, "fake")
        #expect(try await G.settled(after, item).made == 1)
    }

    /// 用户怎么动过
    enum Touch: CaseIterable { case body, name, starred, rewritten, purged }

    @Test("动过的整个留着，往后是用户自己的，不再写着自带：改过说明、改过名称，拆出来的标过星、改过字、原文彻底删了；收藏不去整理，词表不换；再打开也不拿", arguments: Touch.allCases)
    func keeps(_ touch: Touch) async throws {
        let before = try K.library()
        try await Self.age(before)
        try await K.keep(before, "100", G.boat)
        let entry = try #require(try await Self.split(before, "100", "漂着的纸船").first)
        switch touch {
        case .body: _ = try await KnowledgeTreeTests.change(before, .init(op: .edit, id: Self.old, field: "body", text: "只抄第一段。"))
        case .name: _ = try await KnowledgeTreeTests.change(before, .init(op: .edit, id: Self.old, field: "name", text: "生图提示词"))
        case .starred: _ = try await KnowledgeTreeTests.change(before, .init(op: .star, id: entry, on: true))
        case .rewritten: _ = try await KnowledgeTreeTests.change(before, .init(op: .edit, id: entry, field: "title", text: "我起的名字"))
        case .purged:
            let item = try #require(try await before.extractItem("x/100"))
            _ = try await before.trash(.init(ids: [item], trashed: true))
            _ = try await before.purge(.init(ids: [item]))
        }
        for _ in 0..<2 {
            let after = try Library(root: await before.root, now: { TestAgent.now })
            let kept = try #require(try await after.knowledgeDirections().directions.first { $0.id == Self.old })
            #expect(!kept.builtin && kept.edited == nil)
            #expect(try await Self.entries(after, Self.old) == [entry])
            #expect(try await Self.words(after) == Self.oldWords, "防：它要照着挑的那张单子没了")
            #expect(try await Self.jobs(after) == 0)
        }
    }

    @Test("以前就被用户删掉的：不回来，那几条收藏也不重新整理") func deletedBefore() async throws {
        let before = try K.library()
        try await Self.age(before)
        try await K.keep(before, "100", G.boat)
        try await Self.split(before, "100", "漂着的纸船")
        _ = try await KnowledgeTreeTests.change(before, .init(op: .remove, id: Self.old))
        let after = try Library(root: await before.root, now: { TestAgent.now })
        #expect(try await Self.names(after) == ["知识点", "写作方法", "选题", "工具"])
        #expect(try await Self.jobs(after) == 0)
    }
}
