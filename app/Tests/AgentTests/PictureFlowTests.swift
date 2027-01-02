import Foundation
import Shared
import Testing
@testable import Agent

// 图里的字从认到用（图片文字第 01 张）：新存的先把图认完再归类，认好的写进 内容.md、搜得到；以前存的用户点了才认。
// 认图接的是本机的假接口，图从本机的假图片站下，内容全是编的。
@Suite struct PictureFlowTests {
    struct Desk {
        let agent: TestAgent
        let clock: TestClock
        let ai: FakeAIServer
        let images: FakeImageServer

        /// 「识别图片文字」选了假接口；它抄出来的都是「滴快了磨细一点」
        static func open(hold: TimeInterval? = 600, downloads: Bool = true) async throws -> Desk {
            let clock = TestClock()
            let desk = Desk(agent: try await TestAgent.start(clock: clock, downloadMedia: downloads, pictureHold: hold), clock: clock,
                            ai: try .start(), images: try .start())
            desk.ai.reply = { _ in "7304 9186" }
            let body: [String: JSONValue] = ["url": .string(desk.ai.base), "model": .string(FakeAIServer.model), "key": .string(FakeAIServer.key)]
            let id = try #require(try await desk.agent.post(AIModelAPI.models, .object(body), origin: nil).body["models"].array?.last?["id"].string)
            #expect(try await desk.agent.post(AIModelAPI.use, .object(["feature": .string("readPictures"), "model": .string(id)]), origin: nil).status == 200)
            desk.ai.reply = { _ in PictureFlowTests.words }
            return desk
        }

        func close() {
            agent.stop()
            ai.stop()
            images.stop()
        }

        /// 收一条带这几张图的推文，回它的编号
        func save(_ paths: [String], id: String = "100", action: String = "save") async throws -> Int64 {
            let media = paths.map { ListFixtures.photo(images.url($0), width: 600, height: 400) }
            let tweet = ListFixtures.tweet(id, media: media).setting(["legacy", "full_text"], .string("虚构的手冲记录"))
            #expect(try await agent.post("/v1/collect", FakeTweets.collect(action, root: id, [tweet])).status == 200)
            return try #require(try agent.rows("SELECT id FROM items WHERE source_id = '\(id)'").first?[0].integer)
        }

        /// 图下完了，认图那一队把眼下能认的都认完
        func settled() async {
            await agent.downloaded()
            clock.advance(seconds: 6)
            await agent.agent.pictureWorker.wake()
            await agent.agent.pictureWorker.idle()
        }

        func pictures(_ item: Int64) async throws -> [PictureAPI.Picture] {
            let reply = try await agent.get("\(PictureAPI.pictures)?id=\(item)")
            return try WindowAPI.decoder.decode(PictureAPI.Pictures.self, from: reply.data).pictures
        }

        func read(_ item: Int64, _ files: [String]) async throws -> TestAgent.Reply {
            try await agent.post(PictureAPI.read, .object(["id": .int(item), "files": .array(files.map(JSONValue.string))]), origin: nil)
        }

        func text() throws -> String { try agent.contents(try #require(try agent.items().first?["folder"]?.text)) }

        func found(_ words: String) async throws -> Int {
            let asked = words.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!
            return try await agent.get("/v1/items?q=\(asked)").body["items"].array?.count ?? 0
        }
    }

    static let words = "滴快了磨细一点"
    static let one = ["/photo/600x400.jpg"], two = ["/photo/600x400.jpg", "/photo/640x480.jpg"]

    /// 归类问了几回、最后一回给它看了什么
    private static func asked(_ filing: AutoFilingTests.Desk) -> [String] { filing.fake.asked.compactMap(\.content).filter { $0.contains("手冲") } }

    @Test("新存的：图认完才归类，归类看得到图里的字、只问一回；字写进 内容.md 单独一节，也搜得到") func readsFirst() async throws {
        let desk = try await Desk.open(), filing = try await AutoFilingTests.Desk.open(clock: desk.clock, agent: desk.agent)
        defer { filing.fake.stop(); desk.close() }
        let coffee = try await filing.create("咖啡")
        filing.fake.chance = { _ in 0.95 }
        desk.images.hold(Self.one[0])
        let item = try await desk.save(Self.one)
        await filing.settled()
        #expect(Self.asked(filing).isEmpty, "防：图还没认就先归了类")
        #expect(try await desk.pictures(item).map(\.state) == [.reading])
        let wait = try #require(try await desk.agent.agent.library.filingWait())
        #expect(wait > 500 && wait <= 600, "归类那一队等到认图的头上才醒，实际 \(wait)")

        desk.images.release(Self.one[0])
        await desk.settled()
        await filing.settled()
        #expect(Self.asked(filing) == ["虚构的手冲记录\n图片中的文字：\n\(Self.words)"])
        #expect(try await filing.places(item).all == [coffee])
        let text = try desk.text()
        let section = "\n## 图片文字\n\n### 图 1\n\n\(Self.words)  \n"
        #expect(text.hasSuffix(section), "\(text)")
        #expect(Source.withoutPictureWords(text) + section == text, "防：窗口照 内容.md 画公众号文章时，把图里的字当成作者写的")
        #expect(Source.withoutPictureWords("## 图片文字\n\n作者自己起的小标题\n") == "## 图片文字\n\n作者自己起的小标题\n")
        #expect(try await desk.found(Self.words) == 1)
        let shown = try #require(try await desk.pictures(item).first)
        #expect(shown.state == .done && shown.text == Self.words && shown.n == 1 && shown.src?.hasPrefix("himind://files/item/") == true, "\(shown)")
        #expect(try desk.agent.rows("SELECT COUNT(*) FROM picture_jobs")[0][0].integer == 0)
    }

    @Test("图迟迟没认完：等到头先照有的字归，认完了再归一回") func waitsNoLonger() async throws {
        let desk = try await Desk.open(), filing = try await AutoFilingTests.Desk.open(clock: desk.clock, agent: desk.agent)
        defer { filing.fake.stop(); desk.close() }
        _ = try await filing.create("咖啡")
        desk.images.hold(Self.one[0])
        _ = try await desk.save(Self.one)
        desk.clock.advance(seconds: 601)
        await filing.settled()
        #expect(Self.asked(filing) == ["虚构的手冲记录"])
        desk.images.release(Self.one[0])
        await desk.settled()
        await filing.settled()
        #expect(Self.asked(filing).count == 2 && Self.asked(filing).last?.contains(Self.words) == true, "\(Self.asked(filing))")
    }

    @Test("以前存的不自己认，用户点了才认那一张：编号照正文里的先后；不在电脑上的临时下一份，认完不留；再点就重认") func readsAsked() async throws {
        let desk = try await Desk.open(hold: nil, downloads: false)
        defer { desk.close() }
        let item = try await desk.save(Self.two), before = desk.ai.asked.count
        await desk.settled()
        #expect(desk.ai.asked.count == before)
        #expect(try await desk.pictures(item) == [.init(file: "1.webp", n: 1, src: desk.images.url(Self.two[0])),
                                                  .init(file: "2.webp", n: 2, src: desk.images.url(Self.two[1]))])

        let reply = try await desk.read(item, ["2.webp"])
        #expect(reply.status == 200 && reply.body["queued"].int == 1, "\(reply.body)")
        await desk.settled()
        #expect(try await desk.pictures(item).map(\.text) == [nil, Self.words] && desk.ai.asked.count == before + 1)
        let text = try desk.text()
        #expect(text.contains("### 图 2\n\n\(Self.words)") && !text.contains("### 图 1"), "\(text)")
        let folder = desk.agent.library.appending(path: try #require(try desk.agent.items().first?["folder"]?.text))
        #expect(!FileManager.default.fileExists(atPath: folder.appending(path: "图片").path), "防：临时下的那份留在收藏里")

        desk.ai.reply = { _ in "重新认的一行" }
        _ = try await desk.read(item, ["2.webp"])
        await desk.settled()
        #expect(try await desk.pictures(item).last?.text == "重新认的一行")
        #expect(try !desk.text().contains(Self.words))
    }

    @Test("认不了的说清为什么：没有这张图；标了不给看的图不发给接口；设置里选了不使用；视频的封面不算图") func refuses() async throws {
        let desk = try await Desk.open(hold: nil, downloads: false)
        defer { desk.close() }
        let item = try await desk.save(Self.one)
        #expect(try await desk.read(item, ["9.webp"]).status == 404)
        #expect(try await desk.read(999, ["1.webp"]).status == 404)
        #expect(try await desk.agent.get("\(PictureAPI.pictures)?id=999").status == 404)
        #expect(try await desk.agent.get("\(PictureAPI.pictures)?id=\(item)", origin: TestAgent.pluginOrigin).status == 403)

        _ = try await desk.agent.agent.library.mark(.init(ids: [item], withheld: true))
        let hidden = try await desk.read(item, ["1.webp"]), before = desk.ai.asked.count
        #expect(hidden.status == 409 && hidden.body["error"].string?.contains("不给其他 AI 看") == true, "\(hidden.body)")
        _ = try await desk.agent.post(AIModelAPI.use, .object(["feature": .string("readPictures"), "model": .null]), origin: nil)
        #expect(try await desk.read(item, ["1.webp"]).body["error"].string?.contains("选择模型") == true)
        await desk.settled()
        #expect(desk.ai.asked.count == before, "防：图发出去了")

        _ = try await desk.agent.post("/v1/collect", FakeTweets.collect(root: "200", [FakeTweets.tweet("200", media: .video)]))
        let film = try #require(try desk.agent.rows("SELECT id FROM items WHERE source_id = '200'").first?[0].integer)
        #expect(try await desk.pictures(film).isEmpty)
    }

    @Test("没认成：不挡着归类，过一分钟自己再来；用户点的写上为什么，再点一回就好") func triesAgain() async throws {
        let desk = try await Desk.open(), filing = try await AutoFilingTests.Desk.open(clock: desk.clock, agent: desk.agent)
        defer { filing.fake.stop(); desk.close() }
        _ = try await filing.create("咖啡")
        desk.ai.noPictures = true
        let item = try await desk.save(Self.one)
        await desk.settled()
        await filing.settled()
        #expect(Self.asked(filing) == ["虚构的手冲记录"])
        #expect(try await desk.pictures(item).map(\.state) == [nil])

        desk.ai.noPictures = false
        desk.clock.advance(seconds: 61)
        await desk.settled()
        await filing.settled()
        #expect(try await desk.pictures(item).map(\.text) == [Self.words] && Self.asked(filing).count == 2)

        desk.ai.noPictures = true
        _ = try await desk.read(item, ["1.webp"])
        await desk.settled()
        let failed = try #require(try await desk.pictures(item).first)
        #expect(failed.state == .failed && failed.problem?.isEmpty == false, "\(failed)")
        #expect(try desk.text().contains(Self.words), "防：重认没成，把原来认好的弄丢")
        desk.ai.noPictures = false
        _ = try await desk.read(item, ["1.webp"])
        await desk.settled()
        #expect(try await desk.pictures(item).map(\.state) == [.done])
    }

    @Test("重新抓取：以前存的、没认过图的不跟着认；认过的，多出来的那张接着认") func refreshes() async throws {
        let desk = try await Desk.open()
        defer { desk.close() }
        _ = try await AutomaticTests.turn(desk.agent, .pictures, false)
        let item = try await desk.save(Self.one)
        await desk.settled()
        #expect(try await desk.pictures(item).map(\.state) == [nil], "防：关了还自己认")
        _ = try await AutomaticTests.turn(desk.agent, .pictures, true)
        _ = try await desk.save(Self.one, action: "refresh")
        await desk.settled()
        #expect(try await desk.pictures(item).map(\.state) == [nil])

        _ = try await desk.read(item, ["1.webp"])
        await desk.settled()
        _ = try await desk.save(Self.two, action: "refresh")
        await desk.settled()
        #expect(try await desk.pictures(item).map(\.text) == [Self.words, Self.words])
    }

    @Test("归类用的是网上的模型：以前同意的那句里没有图里的字，再同意一回才发") func agrees() async throws {
        let desk = try await Desk.open(hold: nil)
        defer { desk.close() }
        let body = #"{"name":"远处的","url":"https://decide.example.com","model":"jev-1","key":"k","format":"typesafe"}"#
        let added = try await desk.agent.send("POST", AIModelAPI.models, body: Data(body.utf8), origin: nil)
        let far = try #require(added.body["models"].array?.last?["id"].string)
        func choose() async throws -> TestAgent.Reply {
            try await desk.agent.post(AIModelAPI.use, .object(["feature": .string("quickDecide"), "model": .string(far), "agree": .bool(true)]), origin: nil)
        }
        #expect(try await choose().body["to_agree_words"] == .null)
        let item = try await desk.save(Self.one)
        _ = try await desk.read(item, ["1.webp"])
        await desk.settled()
        let library = desk.agent.agent.library
        #expect(try await library.filingMaterial(item)?.contains(Self.words) == true)

        // 以前的版本里同意的：没有这一样
        try desk.agent.sql("UPDATE settings SET value = json_remove(value, '$.agreedPictureWords') WHERE key = 'ai_models'")
        #expect(try await desk.agent.get(AIModelAPI.models).body["to_agree_words"].string == far)
        #expect(try await library.filingMaterial(item) == "虚构的手冲记录", "防：没同意过就把图里的字发出去")
        #expect(try await choose().body["to_agree_words"] == .null)
        #expect(try await library.filingMaterial(item)?.contains(Self.words) == true)
    }
}
