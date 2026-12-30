import Foundation
import Shared
import Testing
@testable import Agent

// 每存一条，自己读一遍（知识库第 15 张）：哪些读、哪些不读、什么时候读，没读成怎么办，开关。内容全是编的。
@Suite struct StudyQueueTests {
    typealias Model = StudyModel
    typealias Fact = StudyModel.Fact
    typealias S = StudyTests

    // MARK: - 开关

    @Test("关着：存进来的一问都不问；开了只读往后存的；正读着时关掉，读到一半的不算数，中间存的不补") func onAndOff() async throws {
        let model = Model(S.facts, pages: S.pages), run = try await S.start(model, on: false)
        defer { run.agent.stop() }
        #expect(try await run.agent.get(KnowledgeAPI.study).body["on"] == .bool(false), "装好以后关着")
        #expect(try await run.library.knowledgeDirections().studies == nil)
        try await S.keep(run, "101", [S.warm.says])
        #expect(model.asked.isEmpty)

        run.clock.advance(seconds: 5)
        try await S.turn(run, true)
        await S.settle(run)
        #expect(model.asked.isEmpty, "开以前存的不读")
        model.now { _, _ in .hangs }
        let tweet = FakeTweets.tweet("102", handle: "mu", name: "阿木", text: S.finer.says)
        _ = try await run.library.collect(try FakeTweets.capture(FakeTweets.collect(root: "102", [tweet])))
        try await ExtractTests.until("正在读") { model.asked == "读" }
        try await S.turn(run, false)
        await S.settle(run)
        #expect(try S.names(run).isEmpty && S.outcomes(run).isEmpty, "读到一半的不算数")
        try await S.keep(run, "103", [S.paper.says])

        model.now { _, _ in .usual }
        run.clock.advance(seconds: 5)
        try await S.turn(run, true)
        await S.settle(run)
        #expect(model.asked == "读", "关着那会儿存的不补")
        try await S.keep(run, "104", [S.warm.says])
        #expect(model.asked == "读读")
        #expect(try await S.texts(run, "手冲咖啡") == [S.warm.says])
    }

    @Test("开着时：拆出来的不再往树上归、不写正文，拆完就是做完了；存到知识库的小窗、别的 AI 存的时候，不列长到知识树的那个方向")
    func replaces() async throws {
        let run = try await S.start(Model([], others: SettleModel(SettlerTests.rules)))
        defer { run.agent.stop() }
        try await S.keep(run, "101", [SettlerTests.warm])
        let directions = try await run.library.knowledgeDirections(), points = try #require(directions.directions.first { $0.onTree == true })
        #expect(directions.studies == true && !directions.offered.contains(points))
        #expect(directions.offered.count == directions.directions.filter(\.on).count - 1)
        let planned = try await run.agent.post(KnowledgeAPI.extractPlan, .object(["keys": .array([.string("x/101")])]), origin: nil)
        #expect(planned.body["checked"].array?.contains(.string(points.id)) == false, "\(planned.body)")

        // 以前排着的还是照它拆，只是不往树上归了
        let asked: JSONValue = .object(["keys": .array([.string("x/101")]), "directions": .array([.string(points.id)])])
        _ = try await run.agent.post(KnowledgeAPI.extract, asked, origin: nil)
        await run.agent.agent.extractor.idle()
        await S.settle(run)
        let desk = ExtractDesk(library: run.library, models: run.agent.agent.ai, extractor: run.agent.agent.extractor, settler: run.settler)
        let job = try #require(try await desk.jobs("x/101").jobs.first)
        #expect(run.model.asked == "读旧" && job.state == .done && job.made?.count == 1, "\(run.model.asked) \(job)")
        #expect(try S.names(run).isEmpty)
    }

    // MARK: - 哪些读

    @Test("自己拖进来的文件：十分钟以内标了不给其他 AI 看，一问都没问；没标的过了十分钟才读") func ownFiles() async throws {
        let run = try await S.start()
        defer { run.agent.stop() }
        let mine = try await LocalFilesTests.added(run.agent, "日记.md", Data("\(S.warm.says)。".utf8)).id
        _ = try await LocalFilesTests.added(run.agent, "笔记.md", Data("\(S.finer.says)。".utf8))
        await S.settle(run)
        run.clock.advance(seconds: 540)
        await S.settle(run)
        #expect(run.model.asked.isEmpty, "还不到十分钟")
        _ = try await run.library.mark(.init(ids: [mine], withheld: true))
        run.clock.advance(seconds: 61)
        await S.settle(run)
        #expect(run.model.asked == "读" && run.model.asked(.read).first?.contains(S.finer.says) == true, "\(run.model.asked)")
        #expect(run.model.asked(.read).contains { $0.contains(S.warm.says) } == false)
        #expect(try await S.page(run, "手冲咖啡")?.claims.map(\.text) == [S.finer.says])
        let told = try #require(try await S.recent(run).first)
        #expect(told.item?.source == "file" && told.item?.title == "笔记", "\(told)")
    }

    @Test("没有字的图片、空白的文件、只有一段提示词的不问；夹着提示词的，那一段换成一句话") func nothingToRead() async throws {
        let run = try await S.start(on: false)
        defer { run.agent.stop() }
        _ = try await LocalFilesTests.added(run.agent, "色块.jpg", try #require(FakeImageServer.image(64, 48, .jpeg)))
        _ = try await LocalFilesTests.added(run.agent, "空白.md", Data("\n".utf8))
        let prompt = "画一只纸船漂在茶杯里，暖光，胶片质感"
        for (id, text) in [("101", prompt), ("102", "\(S.warm.says)。\(prompt)。")] {
            let tweet = FakeTweets.tweet(id, handle: "lin", name: "小林", text: text)
            _ = try await run.library.collect(try FakeTweets.capture(FakeTweets.collect(root: id, [tweet])))
            let item = try #require(try await run.library.extractItem("x/\(id)"))
            try run.agent.sql("""
                INSERT INTO prompts (kind, category_id, title, text, slots, segments, folder, item_id, position, source, source_id, author, url,
                    made_at, made_by)
                  SELECT 'image', MIN(id), '纸船\(id)', '\(prompt)', '[]', '[]', '纸船\(id)', \(item), 0, 'x', '\(id)', '小林',
                    'https://x.com/\(id)', '2026-11-10T01:00:00Z', '编的模型' FROM prompt_categories WHERE kind = 'image'
                """)
        }
        // 都摆好了再开：同一刻存的算开了以后存的
        try await S.turn(run, true)
        run.clock.advance(seconds: 700)
        await S.settle(run)
        #expect(run.model.asked == "读", "\(run.model.asked)")
        #expect(try S.outcomes(run) == ["skipped", "skipped", "skipped", "read"])
        let asked = try #require(run.model.asked(.read).first)
        #expect(asked.contains("\(S.warm.says)。\(Library.promptNote)") && !asked.contains("胶片质感"), "\(asked.suffix(300))")
    }

    @Test("自己拖进来的图片，里面有字：读的是图里的字，写进去的那句出处是这张图") func ownPicture() async throws {
        let run = try await S.start(on: false)
        defer { run.agent.stop() }
        let picture = try await ExtractTests.picture(run.agent, "便签.jpg")
        for file in try await run.library.extractPictures(picture.id).todo {
            try await run.library.keepPictureText(file.url, "\(S.warm.says)。", in: LocalFilesTests.folder(run.agent, of: picture.id))
        }
        try await S.turn(run, true)
        run.clock.advance(seconds: 700)
        await S.settle(run)
        #expect(run.model.asked == "读" && run.model.asked(.read).first?.contains("便签.jpg\n\n〔图 1〕\n\(S.warm.says)。") == true, "\(run.model.asked)")
        let claim = try #require(try await S.page(run, "手冲咖啡")?.claims.first)
        #expect(claim.text == S.warm.says && claim.supports.map(\.item) == [picture.key], "\(claim)")
    }

    @Test("读了没有要记的：不算一回更新，也不再读第二遍；内容没变、只动了分类和标记的也不再读") func nothingToSay() async throws {
        let run = try await S.start(), before = try await S.recent(run).count
        defer { run.agent.stop() }
        try await S.keep(run, "101", ["今天天气不错"])
        #expect(run.model.asked == "读")
        #expect(try S.outcomes(run) == ["nothing"])
        #expect(try await S.recent(run).count == before)
        let item = try #require(try await run.library.extractItem("x/101"))
        try run.agent.sql("UPDATE items SET updated_at = '2026-11-10T02:00:00Z' WHERE id = \(item)")
        await S.settle(run)
        #expect(run.model.asked == "读")
    }

    @Test("视频还没有文字的先读；后来转出文字了，再读一遍") func laterWords() async throws {
        let (ai, images) = (try FakeAIServer.start(), try FakeImageServer.start())
        defer { ai.stop(); images.stop() }
        let said = Fact(says: "第 1 段", text: "视频里说了第一段话", on: ["视频"], section: "内容")
        let run = try await S.start(Model([said]))
        defer { run.agent.stop() }
        _ = try await run.agent.post("/v1/collect", FakeTweets.collect(root: "100", [TranscribeTests.tweet(images)]))
        await run.agent.downloaded()
        await S.settle(run)
        #expect(run.model.asked == "读", "\(run.model.asked)")
        #expect(try run.agent.rows("SELECT unheard FROM kb_studied") == [[.integer(1)]])
        run.clock.advance(seconds: 5)
        _ = try await run.agent.saveTranscribe(url: ai.base, key: FakeAIServer.key)
        #expect(try await run.agent.startTranscribe().status == 200)
        try await ExtractTests.until("转完再读一遍") {
            await run.agent.agent.transcriber.idle()
            await S.settle(run)
            return run.model.asked == "读读"
        }
        #expect(try run.agent.rows("SELECT unheard, outcome FROM kb_studied") == [[.integer(0), .text("read")]])
        #expect(try await S.page(run, "视频")?.claims.map(\.text) == [said.text])
    }

    // MARK: - 没读成

    @Test("模型忙：停住，什么都没写，到点了自己接上，不丢不重；花了的记在账上") func busy() async throws {
        let model = Model(S.facts, pages: S.pages, cost: 2_000) { _, nth in
            nth == 1 ? .fails(.init(message: "太频繁了", temporary: .busy, wait: 2)) : .usual
        }
        let run = try await S.start(model)
        defer { run.agent.stop() }
        let tweet = FakeTweets.tweet("101", handle: "lin", name: "小林", text: S.warm.says)
        _ = try await run.library.collect(try FakeTweets.capture(FakeTweets.collect(root: "101", [tweet])))
        try await ExtractTests.until("停住，写着在等什么") { await run.settler.status.waits == "模型繁忙，稍后自动继续" }
        #expect(try S.names(run).isEmpty && S.outcomes(run).isEmpty)
        try await ExtractTests.until("到点了自己接上") { try S.outcomes(run) == ["read"] }
        await S.settle(run)
        let report = try S.report(run)
        #expect(model.asked == "读读" && report.cost == 2_000 && report.asks == 1, "\(report)")
        #expect(try run.agent.rows("SELECT work, SUM(asks) FROM kb_spent GROUP BY work").contains { $0[0].text == "study" }, "左栏那一行花费里有它")
    }

    @Test("没额度了：整队停住写清原因；接上以后照旧读") func broke() async throws {
        let model = Model(S.facts, pages: S.pages) { _, nth in nth == 1 ? .fails(.init(message: "余额不足")) : .usual }
        let run = try await S.start(model)
        defer { run.agent.stop() }
        try await S.keep(run, "101", [S.warm.says])
        try await S.keep(run, "102", [S.finer.says, "手冲这样正好"])
        #expect(model.asked == "读", "第二条没问")
        #expect(try await run.library.settleStopped() == "余额不足")
        await run.settler.carryOn()
        await S.settle(run)
        #expect(model.asked == "读读读")
        #expect(try S.outcomes(run) == ["read", "read"])
    }

    @Test("交回来的两回都读不成：这一条先放着，不拦后面的；过一个钟头自己再来，不重复写") func garbled() async throws {
        let model = Model(S.facts, pages: S.pages) { _, nth in nth <= 2 ? .says("好的，我来看看。") : .usual }
        let run = try await S.start(model)
        defer { run.agent.stop() }
        try await S.keep(run, "101", [S.warm.says])
        #expect(model.asked(.read).last?.contains("没有交成上面写的那个 JSON") == true)
        #expect(try run.agent.rows("SELECT why, tries FROM kb_stuck") == [[.text("无法识别 AI 的回复"), .integer(1)]])
        try await S.keep(run, "102", [S.finer.says])
        #expect(model.asked == "读读读")
        #expect(try S.outcomes(run) == ["read"])
        run.clock.advance(hours: 1.1)
        await S.settle(run)
        #expect(model.asked == "读读读读")
        #expect(try S.outcomes(run) == ["read", "read"])
        #expect(Set(try await S.texts(run, "手冲咖啡")) == [S.warm.says, S.finer.says])
        #expect(try run.agent.rows("SELECT COUNT(*) FROM kb_stuck") == [[.integer(0)]])
    }

    @Test("读的这会儿标了不给看、删了：读出来的不算数") func changedMind() async throws {
        let run = try await S.start()
        defer { run.agent.stop() }
        run.model.now { _, _ in
            let item = try? await run.library.extractItem("x/101")
            _ = try? await run.library.mark(.init(ids: [item ?? 0], withheld: true))
            return .usual
        }
        try await S.keep(run, "101", [S.warm.says])
        #expect(run.model.asked == "读")
        #expect(try S.names(run).isEmpty && S.outcomes(run).isEmpty)
    }
}
