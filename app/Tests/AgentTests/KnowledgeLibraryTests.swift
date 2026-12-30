import Foundation
import Shared
import Testing
@testable import Agent

// 知识库在资料库这一头：全文从收藏文件夹读出来、拆好的存进去、原文动过和删掉以后条目怎么办、改动跟窗口说一声。内容全是编的。
@Suite struct KnowledgeLibraryTests {
    static let text = "十五克豆子配二百五十克水，两分半到三分钟滴完。滴快了就磨细一点。闷蒸三十秒，新鲜的豆子才需要。"
    static let kept = "滴快了就磨细一点"

    static func library() throws -> Library {
        let root = TestTemp.root.appending(path: "himind-kb-\(UUID().uuidString)")
        try BlankLibrary.place(in: root)
        return try Library(root: root, now: { TestAgent.now }, timeZone: try #require(TimeZone(identifier: "Asia/Shanghai")))
    }

    /// 收一条编的推文，回它在知识库里的叫法
    @discardableResult
    static func keep(_ library: Library, _ id: String, _ text: String, again: Bool = false) async throws -> String {
        let capture = try FakeTweets.capture(FakeTweets.collect(again ? "refresh" : "save", root: id, [FakeTweets.tweet(id, text: text)]))
        _ = try await library.collect(capture)
        return "x/\(id)"
    }

    static func split(_ library: Library, _ key: String, title: String = "手冲的比例和时间", quotes: [String] = [kept]) async throws -> Knowledge.Split {
        let direction = try #require(try await library.knowledgeDirections().directions.first)
        let full = try await library.knowledgeText(of: key)
        return Knowledge.Split(item: key, textVersion: full.version, direction: direction.id, directionVersion: direction.version, model: "编的模型",
                               entries: [.init(title: title, summary: "比例、时间、磨的粗细", stake: nil, fields: [], body: "", media: nil, quotes: quotes,
                                               claims: [.init(text: "滴快了磨细", kind: .method, from: .author, who: nil, quotes: quotes)])],
                               none: nil)
    }

    @Test("给 AI 看的全文：开头几行带来源和链接，原文一字不差；指纹跟着原文走") func fullText() async throws {
        let library = try Self.library()
        let key = try await Self.keep(library, "101", Self.text)
        let first = try await library.knowledgeText(of: key)
        #expect(first.key == key && !first.version.isEmpty)
        #expect(first.text.contains("来源：") && first.text.contains("网址：https://x.com/") && first.text.contains(Self.text))
        try await Self.keep(library, "101", Self.text + "另外，水温九十二度。", again: true)
        #expect(try await library.knowledgeText(of: key).version != first.version)
    }

    @Test("来源写原文哪天发的：原文没写日子的空着（防：拿存下的、重新抓取的日子冒充，旧文章看着像新的）") func published() async throws {
        let library = try Self.library()
        func day(_ source: String, _ id: String) async throws -> Date? { try await library.knowledgeOriginal(source: source, sourceId: id).item.publishedAt }
        let key = try await Self.keep(library, "101", Self.text), written = CoreDatabase.date(from: "2026-10-22T08:00:00.000Z")
        #expect(try await day("x", "101") == written)
        _ = try await library.storeSplit(Self.split(library, key))
        #expect(try await day("x", "101") == written, "拆过以后也一样")
        for (id, without) in [("blog.example.com/dated", []), ("blog.example.com/plain", ["published"])] {
            let page = FakeWeb.page(url: "https://" + id, without: without)
            _ = try await library.collect(Source.web.adapter.capture(CollectRequest(body: FakeWeb.collect(id: id, raw: page))))
        }
        #expect(try await day("web", "blog.example.com/dated") == Date(timeIntervalSince1970: TimeInterval(FakeWeb.published)))
        #expect(try await day("web", "blog.example.com/plain") == nil)

        let saved = try #require(CoreDatabase.date(from: "2026-12-29T06:32:34.898Z"))
        func said(_ time: String) -> Bool { KnowledgeStore.published(.text(time), saved: saved) != nil }
        #expect(!said("2026-12-29T06:32:34.898Z") && !said("2026-12-29T06:32:33.701Z") && !said("2026-12-30T12:38:30.701Z"), "收到它、重新抓取它的那一刻")
        #expect(said("2026-12-29T05:32:34.898Z") && said("2026-12-29T08:00:00.000Z"), "早就发了的；只写了日子、算成那天零点的")
        #expect(KnowledgeStore.published(.null, saved: saved) == nil)
    }

    @Test("同一刻拆出来的几份，照拆出来的先后往知识树上归（防：照随机的号排，后拆的倒先归）") func pendingInOrder() async throws {
        let library = try Self.library(), key = try await Self.keep(library, "101", Self.text), titles = (1...8).map { "第 \($0) 份" }
        var split = try await Self.split(library, key)
        let one = split.entries[0]
        split.entries = titles.map { title in
            var entry = one
            (entry.title, entry.claims[0].text) = (title, title + "的说法")
            return entry
        }
        _ = try await library.storeSplit(split)
        #expect(try await library.knowledgePending(limit: 8).map(\.title) == titles)
    }

    @Test("原文里没有的原话不收，并说清楚为什么；一句说法的原话全没了，这句也不收") func checksQuotes() async throws {
        let library = try Self.library()
        let key = try await Self.keep(library, "101", Self.text)
        var split = try await Self.split(library, key)
        split.entries[0].claims.append(.init(text: "冷水也行", kind: .method, from: .author, who: nil, quotes: ["冷水泡一夜"]))
        let reply = try await library.storeSplit(split)
        #expect(reply.entries.count == 1 && reply.claims.count == 1)
        #expect(reply.refused.map(\.text) == ["冷水也行"], "原话全没了的那一句整句记一笔")
        let entry = try await library.knowledgeEntry(reply.entries[0])
        #expect(entry.rest.quotes.map(\.text) == [Self.kept] && entry.rest.claims.count == 1)
    }

    @Test("试跑走同一道核对：回留下来的几份和扔掉的，知识库里一份没多；方向不在库里也核对得了") func dryRun() async throws {
        let library = try Self.library()
        let key = try await Self.keep(library, "101", Self.text)
        var split = try await Self.split(library, key, quotes: ["「\(Self.kept)」", "冷水泡一夜"])
        let direction = split.direction
        split.direction = "d9999999999"
        let checked = try await library.checkSplit(split)
        #expect(checked.entries.map(\.quotes) == [[Self.kept]] && checked.entries.first?.claims.first?.quotes == [Self.kept])
        #expect(checked.refused.map(\.text).contains("冷水泡一夜"))
        #expect(try await library.withKnowledge { try $0.entries(direction: direction, offset: 0, limit: 10) }.rows.isEmpty)
    }

    @Test("拼给 AI 的说明：存着的那份、给了正文就用给的；方向没有又没给正文的报清楚") func instructions() async throws {
        let library = try Self.library()
        let direction = try #require(try await library.knowledgeDirections().directions.first)
        #expect(try await !library.knowledgeInstructions(of: direction.id, body: nil).isEmpty)
        #expect(try await library.knowledgeInstructions(of: direction.id, body: "只拆数字。") == "只拆数字。")
        #expect(try await library.knowledgeInstructions(of: nil, body: "只拆人名。") == "只拆人名。")
        await #expect(throws: Rejection.self) { try await library.knowledgeInstructions(of: nil, body: nil) }
    }

    @Test("自带的说明改过了才说改过了，恢复以后又不说（设置里「恢复内置说明」照它出现）") func rewrittenBuiltIn() async throws {
        let library = try Self.library()
        let before = try #require(try await library.knowledgeDirections().directions.first)
        #expect(before.builtin && before.edited == nil)
        _ = try await library.withKnowledge { try $0.change(.init(op: .edit, id: before.id, field: "body", text: "只拆数字。"), at: TestAgent.now).reply }
        #expect(try await library.knowledgeDirections().directions.first?.edited == true)
        _ = try await library.withKnowledge { try $0.change(.init(op: .reset, id: before.id, field: "body"), at: TestAgent.now).reply }
        #expect(try await library.knowledgeDirections().directions.first?.edited == nil)
    }

    @Test("原文改了以后打开条目：没了的原话标出来，条目还在") func changedSource() async throws {
        let library = try Self.library()
        let key = try await Self.keep(library, "101", Self.text)
        let id = try #require(try await library.storeSplit(try await Self.split(library, key)).entries.first)
        #expect(try await library.knowledgeEntry(id).rest.quotes.map(\.state) == [.found])
        try await Self.keep(library, "101", "这条改成讲法压壶了，和手冲没关系。", again: true)
        let after = try await library.knowledgeEntry(id)
        #expect(after.rest.quotes.map(\.state) == [.missing] && after.first.title == "手冲的比例和时间")
    }

    @Test("彻底删掉原文：条目留着，写「原文已删」，作者和链接还说得出来") func purgedSource() async throws {
        let library = try Self.library()
        let key = try await Self.keep(library, "101", Self.text)
        let id = try #require(try await library.storeSplit(try await Self.split(library, key)).entries.first)
        let item = try #require(try await library.knowledgeEntry(id).first.item.id)
        _ = try await library.trash(.init(ids: [item], trashed: true))
        _ = try await library.purge(.init(ids: [item]))
        let after = try await library.knowledgeEntry(id)
        #expect(after.first.item.state == .deleted && after.first.item.id == nil)
        #expect(after.first.item.url.hasPrefix("https://x.com/") && !after.first.item.author.isEmpty)
        #expect(after.rest.quotes.map(\.text) == [Self.kept])
    }

    @Test("用户改过标题，再拆一回还是用户的；改的那一回能退") func edited() async throws {
        let library = try Self.library()
        let key = try await Self.keep(library, "101", Self.text)
        let id = try #require(try await library.storeSplit(try await Self.split(library, key)).entries.first)
        let changed = try await library.withKnowledge {
            try $0.change(.init(op: .edit, id: id, field: "title", text: "我起的名字"), at: TestAgent.now).reply
        }
        let again = try await library.storeSplit(try await Self.split(library, key, title: "手冲比例、时间"))
        #expect(again.entries == [id])
        #expect(try await library.knowledgeEntry(id).first.title == "我起的名字")
        _ = try await library.withKnowledge { try $0.change(.init(op: .undo, turn: changed.turn), at: TestAgent.now).reply }
        #expect(try await library.knowledgeEntry(id).first.title == "手冲比例、时间")
    }

    @Test("拆好一份，开着的窗口收到一声「知识库变了」，带着动到的号；收藏和分类没动的不说") func pushes() async throws {
        let library = try Self.library()
        let key = try await Self.keep(library, "101", Self.text)
        let split = try await Self.split(library, key)
        let start = await library.changes.next(after: 0, instance: nil, hold: .zero)
        let id = try #require(try await library.storeSplit(split).entries.first)
        let events = await library.changes.next(after: start.seq, instance: start.instance, hold: .zero)
        #expect(events.knowledge?.contains(id) == true)
        #expect(events.changed == [] && events.categories == nil)
    }

    private static func folder(_ library: Library, item: Int64) async throws -> URL {
        let path = try await library.withKnowledge {
            try $0.database.rows("SELECT folder FROM items WHERE id = ?", [.integer(item)])[0][0].text ?? ""
        }
        return await library.root.appending(path: path, directoryHint: .isDirectory)
    }

    @Test("拆解结果在收藏文件夹里也有一份，跟着用户改的走；库里没有时照它认回来，号和改过的字都在") func splitFile() async throws {
        let library = try Self.library()
        let key = try await Self.keep(library, "101", Self.text)
        let id = try #require(try await library.storeSplit(try await Self.split(library, key)).entries.first)
        _ = try await library.withKnowledge { try $0.change(.init(op: .edit, id: id, field: "title", text: "我起的名字"), at: TestAgent.now).reply }
        let item = try #require(try await library.knowledgeEntry(id).first.item.id)
        let data = try Data(contentsOf: try await Self.folder(library, item: item).appending(path: KnowledgeSplitFile.name))
        let file = try JSONDecoder().decode(KnowledgeSplitFile.self, from: data)
        #expect(file.splits.count == 1 && file.entries.count == 1 && file.sayings.count == 1)
        #expect(String(decoding: data, as: UTF8.self).contains("我起的名字"))

        // 另一台：同一条收藏、知识库是空的，文件夹里带着那一份
        let other = try Self.library()
        try await Self.keep(other, "101", Self.text)
        let there = try await other.withKnowledge { try $0.database.rows("SELECT id FROM items")[0][0].integer ?? 0 }
        let folder = try await Self.folder(other, item: there)
        try data.write(to: folder.appending(path: KnowledgeSplitFile.name))
        for _ in 0..<2 { _ = try await other.withKnowledge { try $0.adopt(there, in: folder, at: TestAgent.now) } }  // 认第二回不多出一份
        let adopted = try await other.knowledgeEntry(id)
        #expect(adopted.first.title == "我起的名字" && adopted.rest.quotes.map(\.text) == [Self.kept] && adopted.rest.claims.count == 1)
        #expect(try await other.withKnowledge { try $0.database.rows("SELECT COUNT(*) FROM kb_entries")[0][0].integer } == 1)
    }

    @Test("一次动很多份：收尾先写五十份，剩下的接着写完")
    func filesInBatches() async throws {
        let library = try Self.library()
        let count = KnowledgeStore.filingBatch * 2 + 5
        var direction = ""
        for number in 1...count {
            let key = try await Self.keep(library, "\(9000 + number)", Self.text)
            let split = try await Self.split(library, key)
            direction = split.direction
            _ = try await library.storeSplit(split)
        }
        let gone = direction
        try await library.withKnowledge { _ = try $0.change(.init(op: .remove, id: gone), at: TestAgent.now) }
        var left = count
        for _ in Patience() {
            left = try await library.withKnowledge { store in
                try store.database.rows("SELECT COUNT(*) FROM kb_items WHERE filed IS NULL AND item_id IS NOT NULL")[0][0].integer.map(Int.init) ?? 0
            }
            if left == 0 { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(left == 0, "\(Patience.ranOut)：还有 \(left) 份没写")
    }

    @Test("整理备份认得拆解结果：本机丢了报得出来") func missingSplitFile() {
        let path = "/收藏/X/@tester/一条/" + KnowledgeSplitFile.name
        #expect(BackupCompareTests.gone(BackupCompareTests.facts(done: true), path: path)?.kind == .missing)
        #expect(BackupCompareTests.gone(BackupCompareTests.facts(done: true), exists: true, path: path) == nil)
    }

    @Test("本地接口：窗口读得到、改得了；带 Origin 的不收；改动里写错了键名不收") func routes() async throws {
        let agent = try await TestAgent.start()
        let tree = try await agent.get(KnowledgeAPI.tree)
        #expect(tree.status == 200)
        let directions = try await agent.get(KnowledgeAPI.directions)
        #expect(directions.status == 200 && directions.body["directions"].array?.isEmpty == false)
        #expect(try await agent.get(KnowledgeAPI.tree, origin: TestAgent.pluginOrigin).status == 403)
        #expect(try await agent.get(KnowledgeAPI.entry).status == 400)
        #expect(try await agent.post(KnowledgeAPI.change, .object(["op": .string("undo"), "trun": .string("x")]), origin: nil).status == 400)
        #expect(try await agent.post(KnowledgeAPI.tree, .object([:]), origin: nil).status == 405)
        agent.stop()
    }

    @Test("拆解方向改了再拆：同一份号不变、用户改过的字还在，这回没有又没人动过的收起来") func directionChanged() async throws {
        let library = try Self.library()
        let key = try await Self.keep(library, "101", Self.text)
        let first = try await Self.split(library, key)
        let id = try #require(try await library.storeSplit(first).entries.first)
        _ = try await library.withKnowledge { try $0.change(.init(op: .edit, id: id, field: "title", text: "我起的名字"), at: TestAgent.now).reply }
        // 用户直接打开那个 MD 改说明
        let folder = await library.root.appending(path: "拆解方向")
        let file = try #require(try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .first { (try? String(contentsOf: $0, encoding: .utf8))?.contains(first.direction) == true })
        try (String(contentsOf: file, encoding: .utf8) + "\n只挑能照着做的。\n").write(to: file, atomically: true, encoding: .utf8)
        var again = try await Self.split(library, key)
        #expect(again.directionVersion != first.directionVersion)
        #expect(try await library.storeSplit(again).entries == [id])
        #expect(try await library.knowledgeEntry(id).first.title == "我起的名字")
        again.entries = []
        again.none = "这一版不收这种"
        /// 现在收起来了没有
        func aside() async throws -> Bool {
            try await library.withKnowledge { try $0.database.rows("SELECT aside_at IS NOT NULL FROM kb_entries WHERE id = ?", [.text(id)])[0][0].integer == 1 }
        }
        _ = try await library.storeSplit(again)
        #expect(try await aside() == false, "用户改过的不收起来")
        _ = try await library.withKnowledge { try $0.change(.init(op: .reset, id: id, field: "title"), at: TestAgent.now).reply }
        _ = try await library.storeSplit(again)
        #expect(try await aside(), "没人动过的收起来")
    }
}
