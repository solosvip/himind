import Foundation
import Testing
@testable import Agent

// 从本地接口收件（第 1 段第 02 张工单）：插件点保存，后台收下，写进资料库。
// 每个检查自己开一个后台（临时资料库、空端口），喂插件那样的请求，看资料库里出现了什么。
@Suite struct CollectEndpointTests {
    typealias T = FakeTweets

    @Test("存一条：建文件夹、存原始数据、核心库记一条") func savesOne() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        #expect(agent.agent.port != 17861)  // 防：检查的假数据交进用户真的资料库

        let reply = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100", media: .photos(1))]))
        #expect(reply.status == 200)
        #expect(reply.body["status"].string == "accepted")

        let folder = "收藏/X/@tester/2026-10-22 虚构推文 100"
        #expect(try agent.folders(author: "@tester") == ["2026-10-22 虚构推文 100"])
        let raw = try agent.rawData(folder)
        #expect(raw["id"].string == "100")
        #expect(raw["source"].string == "x")
        // 防：原始数据被改写，照 X 样子显示的页面要的图片、互动数没了
        #expect(raw["tweets"].array?.first == T.tweet("100", media: .photos(1)))

        let items = try agent.items()
        #expect(items.count == 1)
        #expect(items.first == [
            "source": .text("x"), "source_id": .text("100"), "url": .text("https://x.com/tester/status/100"),
            "author_id": .text("u-tester"), "author_handle": .text("tester"), "published_at": .text("2026-10-22T08:00:00.000Z"),
            "saved_at": .text("2026-11-10T01:00:00.000Z"), "updated_at": .text("2026-11-10T01:00:00.000Z"),
            "folder": .text(folder), "read_state": .text("unread"),
        ])
    }

    @Test("旧插件发来的第 1 版推文请求照收，存出来和第 2 版一模一样") func acceptsVersionOne() async throws {
        // 防：himind 先装好、用户还没在 Chrome 里重新加载插件时，旧插件存不进来，或者存出来的原始数据、内容.md 不一样
        let old = try await TestAgent.start()
        let new = try await TestAgent.start()
        defer { old.stop(); new.stop() }
        let tweets = [T.tweet("100", media: .photos(1)), T.tweet("101", handle: "someone", conversation: "100", replyTo: "100")]
        #expect(try await old.post("/v1/collect", T.collectV1(root: "100", tweets)).body["status"].string == "accepted")
        #expect(try await new.post("/v1/collect", T.collect(root: "100", tweets)).body["status"].string == "accepted")
        let folder = "收藏/X/@tester/2026-10-22 虚构推文 100"
        #expect(try old.rawData(folder) == new.rawData(folder))
        #expect(try old.contents(folder) == new.contents(folder))
        #expect(try old.items() == new.items())
        // 重新抓取、查哪些收过也照收
        let more = tweets + [T.tweet("102", handle: "other", conversation: "100", replyTo: "100")]
        #expect(try await old.post("/v1/collect", T.collectV1("refresh", root: "100", more)).body["status"].string == "updated")
        #expect(try old.tweetIds(folder) == ["100", "101", "102"])
        let query = T.query(["101", "999"]).setting(["version"], .int(1))
        #expect(try await old.post("/v1/collected", query).body["collected_ids"] == .array([.string("101")]))
    }

    @Test("同一个对话从哪条点保存都只有一条") func oneConversationIsOneItem() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let first = [T.tweet("100"), T.tweet("101", conversation: "100", replyTo: "100")]
        #expect(try await agent.post("/v1/collect", T.collect(root: "100", first)).body["status"].string == "accepted")
        // 插件的查询结果过期了、又点了一次保存（比如另一个标签页）：答已存过，不重复建、不动原来的
        let again = first + [T.tweet("102", handle: "someone", conversation: "100", replyTo: "100")]
        #expect(try await agent.post("/v1/collect", T.collect(root: "100", again)).body["status"].string == "already_collected")

        #expect(try agent.folders(author: "@tester").count == 1)
        #expect(try agent.items().count == 1)
        #expect(try agent.tweetIds("收藏/X/@tester/2026-10-22 虚构推文 100") == ["100", "101"])
    }

    @Test("重新抓取：补新评论、更新互动数，阅读状态和文件夹都不动") func refreshMergesWithoutTouchingState() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let folder = "收藏/X/@tester/2026-10-22 虚构推文 100"
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100", likes: 1), T.tweet("101", conversation: "100", replyTo: "100")]))
        try agent.sql("UPDATE items SET read_state = 'read'")

        // 这次页面上没加载到 101，多了 102，100 的赞数变了
        let refresh = T.collect("refresh", root: "100", [T.tweet("100", likes: 9), T.tweet("102", conversation: "100", replyTo: "100")])
        #expect(try await agent.post("/v1/collect", refresh).body["status"].string == "updated")

        #expect(try agent.tweetIds(folder) == ["100", "101", "102"])  // 防：上次存的评论被这次没加载到的冲掉
        #expect(try agent.rawData(folder)["tweets"].array?.first?["legacy"]["favorite_count"].int == 9)
        let item = try #require(try agent.items().first)
        #expect(item["read_state"] == .text("read"))
        #expect(item["folder"] == .text(folder))
        #expect(try agent.folders(author: "@tester").count == 1)
    }

    @Test("查哪些收过：第一条和对话里的都算") func collectedQuery() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100"), T.tweet("101", conversation: "100", replyTo: "100")]))
        _ = try await agent.post("/v1/collect", T.collect("refresh", root: "100", [T.tweet("100"), T.tweet("102", conversation: "100", replyTo: "100")]))

        let reply = try await agent.post("/v1/collected", T.query(["999", "101", "100", "102"]))
        #expect(reply.status == 200)
        #expect(reply.body["collected_ids"] == .array(["101", "100", "102"].map(JSONValue.string)))
    }

    @Test("同一作者同一天开头一样的，文件夹后面加 2") func numbersSameNames() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100", text: "早")]))
        _ = try await agent.post("/v1/collect", T.collect(root: "200", [T.tweet("200", text: "早")]))
        _ = try await agent.post("/v1/collect", T.collect(root: "300", [T.tweet("300", text: "早")]))
        #expect(try agent.folders(author: "@tester") == ["2026-10-22 早", "2026-10-22 早 2", "2026-10-22 早 3"])
        #expect(try agent.items().map { $0["folder"] } == ["2026-10-22 早", "2026-10-22 早 2", "2026-10-22 早 3"].map { .text("收藏/X/@tester/" + $0) })
    }

    @Test("磁盘上已经有同名文件夹（核心库里没有）也不占它") func skipsFoldersAlreadyOnDisk() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        // 比如用户自己在访达里建的，或者上次没收完留下的：不往里面写，免得混进别的东西
        try FileManager.default.createDirectory(at: agent.library.appending(path: "收藏/X/@tester/2026-10-22 早"), withIntermediateDirectories: true)
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100", text: "早")]))
        #expect(try agent.items().first?["folder"] == .text("收藏/X/@tester/2026-10-22 早 2"))
    }

    @Test("作者改名：已存的不挪，新存的进新名字的文件夹") func renamedAuthor() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100", handle: "old")]))
        // 同一个账号改了名（账号编号跟着名字编的，这里手动对上）
        let renamed = T.tweet("100", handle: "new").setting(["legacy", "user_id_str"], .string("u-old"))
        _ = try await agent.post("/v1/collect", T.collect("refresh", root: "100", [renamed]))
        _ = try await agent.post("/v1/collect", T.collect(root: "200", [T.tweet("200", handle: "new")]))

        #expect(try agent.folders(author: "@old") == ["2026-10-22 虚构推文 100"])
        #expect(try agent.folders(author: "@new") == ["2026-10-22 虚构推文 200"])
    }

    @Test("用户挪走了文件夹：重新抓取拒收，不在原处另建一份残缺的") func refreshWithMovedFolder() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100"), T.tweet("101", conversation: "100")]))
        let folder = agent.library.appending(path: "收藏/X/@tester/2026-10-22 虚构推文 100")
        try FileManager.default.moveItem(at: folder, to: agent.library.appending(path: "收藏/挪走了"))

        let reply = try await agent.post("/v1/collect", T.collect("refresh", root: "100", [T.tweet("100")]))
        #expect(reply.status == 409)
        #expect(reply.body["error"].string?.contains("收藏/X/@tester/2026-10-22 虚构推文 100") == true)
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    @Test("存的时候出错：说一句人话，不留半截文件夹") func failedSaveLeavesNothing() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        // 让核心库这一步故意失败（模拟磁盘满了这类情况）
        try agent.sql("CREATE TRIGGER fail BEFORE INSERT ON items BEGIN SELECT RAISE(FAIL, '故意的'); END")
        let reply = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100")]))
        #expect(reply.status == 500)
        // 防：提示条里出现数据库的原话（SQL 语句）
        #expect(reply.body["error"].string?.contains("INSERT") == false)
        #expect(try agent.folders(author: "@tester").isEmpty)
    }

    @Test("关掉再开，收过的还在") func survivesRestart() async throws {
        let first = try await TestAgent.start()
        _ = try await first.post("/v1/collect", T.collect(root: "100", [T.tweet("100")]))
        first.stop(keepLibrary: true)

        let second = try await TestAgent.start(library: first.library)
        defer { second.stop() }
        #expect(try await second.post("/v1/collected", T.query(["100"])).body["collected_ids"] == .array([.string("100")]))
        #expect(try await second.post("/v1/collect", T.collect(root: "100", [T.tweet("100")])).body["status"].string == "already_collected")
    }

    static let areas = ["收藏", "数据库", "模型", "运行环境", "缓存", "排版样式"]

    @Test("资料库最外层照规格") func libraryLayout() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        for area in Self.areas {
            #expect(FileManager.default.fileExists(atPath: agent.library.appending(path: area).path), "\(area)")
        }
    }

    #if os(macOS)
    // 只在 Mac 上：时间机器的记号
    @Test("能重建的不进时间机器") func notInTimeMachine() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        for area in Self.areas {
            let excluded = try agent.library.appending(path: area).resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup
            #expect(excluded == ["模型", "运行环境", "缓存"].contains(area), "\(area)")
        }
    }
    #endif
}
