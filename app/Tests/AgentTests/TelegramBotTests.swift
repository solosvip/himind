import Foundation
import Shared
import Testing
@testable import Agent

// Telegram 机器人（第 1 段第 26 张工单）：后台连本机的假 Telegram（FakeTelegram），口令放内存里的密钥簿（不碰钥匙串）。
// 看：贴口令先看写法、再问 Telegram；对了清掉之前攒着的消息、存进密钥簿，资料库里找不到；第一个发话的账号认下，
// 它发的 X 链接存进来并回「已存进 himind」，别的链接回「只能存 X 和公众号的链接」（公众号的见 WechatPendingTests），别的账号、群里发的不理；
// 重启接着收、不重收；换账号、断开。
@Suite struct TelegramBotTests {
    static func start(_ fake: FakeTelegram?, remote: FakeXServer, secrets: MemorySecrets = MemorySecrets(), library: URL? = nil) async throws -> TestAgent {
        try await TestAgent.start(library: library, linkEndpoints: remote.endpoints, telegramSecrets: secrets,
                                  telegramBase: fake?.base ?? URL(string: "http://127.0.0.1:9")!)
    }

    static func connect(_ agent: TestAgent, _ token: String) async throws -> TestAgent.Reply {
        try await agent.post(TelegramAPI.token, .object(["token": .string(token)]), origin: nil)
    }

    static func bot(_ agent: TestAgent) async throws -> JSONValue { try await agent.get(TelegramAPI.bot, origin: nil).body }

    @Test("贴口令：写法不对、口令不对各说为什么；对了等第一句话，之前攒着的清掉，口令只在密钥簿里") func connects() async throws {
        let fake = try FakeTelegram.start()
        let remote = try FakeXServer.start()
        let secrets = MemorySecrets()
        let agent = try await Self.start(fake, remote: remote, secrets: secrets)
        defer { agent.stop(); fake.stop(); remote.stop() }

        #expect(try await Self.bot(agent)["state"].string == "off")
        let messy = try await Self.connect(agent, "不是口令")
        #expect(messy.status == 400 && messy.body["error"].string?.hasPrefix("口令格式不正确") == true)
        let wrong = try await Self.connect(agent, "123456789:AAEwrongwrongwrongwrongwrongwrongwr")
        #expect(wrong.status == 400 && wrong.body["error"].string?.hasPrefix("口令无效") == true)
        #expect(secrets.all.isEmpty, "不对的口令不存")

        fake.send(from: 7, username: "early", text: "/start")  // 贴口令之前就有人发过话
        let right = try await Self.connect(agent, "  \(FakeTelegram.token)\n")
        #expect(right.status == 200 && right.body["state"].string == "waiting" && right.body["bot"].string == FakeTelegram.bot)
        #expect(right.body["token"] == .null, "口令不回给网页")
        #expect(fake.cleared == 1, "贴口令之前攒着的消息清掉：防别人抢先发话被认下")
        #expect(secrets.all == [TelegramBot.account: FakeTelegram.token], "前后的空白去掉，存进密钥簿")
        let database = try Data(contentsOf: agent.library.appending(path: "数据库/核心库.sqlite"))
        #expect(database.firstRange(of: Data(FakeTelegram.token.utf8)) == nil, "资料库里找不到口令")
        #expect(database.firstRange(of: Data("AAEfakefake".utf8)) == nil)
    }

    @Test("第一个发话的认下：它的 X 链接存进来并回话，别的链接回只能存 X 和公众号，别的账号、群里的不理") func binds() async throws {
        let fake = try FakeTelegram.start()
        let remote = try FakeXServer.start()
        for id in ["100", "200", "300"] { remote.reply("/2/conversation/\(id)", FakeXServer.conversation([FakeXServer.tweet(id)])) }
        let agent = try await Self.start(fake, remote: remote)
        defer { agent.stop(); fake.stop(); remote.stop() }
        _ = try await Self.connect(agent, FakeTelegram.token)

        fake.send(from: 42, username: "me", text: "/start")
        try await PhoneInboxTests.waitUntil { try await Self.bot(agent)["state"].string == "bound" }
        #expect(try await Self.bot(agent)["user"].string == "@me")
        try await PhoneInboxTests.waitUntil { fake.said.count == 1 }
        #expect(fake.said[0] == .init(chat: 42, text: TelegramText.bound))

        fake.send(from: 42, text: "看这个 https://x.com/alice/status/100?s=46")
        try await PhoneInboxTests.waitUntil { fake.said.count == 2 }
        #expect(fake.said[1].text == "已存入 himind")
        #expect(try agent.items().map { $0["source_id"]?.text } == ["100"])
        let bot = try await Self.bot(agent)
        #expect(bot["collected"].int == 1 && bot["collected_at"].string != nil)

        fake.send(from: 42, text: "https://x.com/alice")
        try await PhoneInboxTests.waitUntil { fake.said.count == 3 }
        #expect(fake.said[2].text == TelegramText.unsupported)

        fake.send(from: 99, username: "stranger", text: "https://x.com/bob/status/200")
        fake.send(from: 42, text: "群里的", chat: "group")
        fake.send(from: 42, text: "字后面藏着链接", entities: [.object(["type": .string("text_link"), "offset": .int(0), "length": .int(3),
                                                                     "url": .string("https://twitter.com/carol/status/300")])])
        try await PhoneInboxTests.waitUntil { fake.said.count == 4 }
        #expect(fake.said[3] == .init(chat: 42, text: "已存入 himind"), "别的账号、群里发的不回，藏在字后面的链接也认")
        #expect(try agent.items().compactMap { $0["source_id"]?.text }.sorted() == ["100", "300"], "别的账号发的不存")
    }

    @Test("后台重启：钥匙串里有口令就接着收，收过的不重收；换一个账号、断开") func resumes() async throws {
        let fake = try FakeTelegram.start()
        let remote = try FakeXServer.start()
        for id in ["100", "101", "102"] { remote.reply("/2/conversation/\(id)", FakeXServer.conversation([FakeXServer.tweet(id)])) }
        let secrets = MemorySecrets()
        let first = try await Self.start(fake, remote: remote, secrets: secrets)
        defer { fake.stop(); remote.stop() }
        _ = try await Self.connect(first, FakeTelegram.token)
        fake.send(from: 42, username: nil, text: "https://x.com/alice/status/100")
        try await PhoneInboxTests.waitUntil { fake.said.count == 1 }
        #expect(try await Self.bot(first)["user"].string == "小明", "没设用户名的写名字")
        first.stop(keepLibrary: true)

        let agent = try await Self.start(fake, remote: remote, secrets: secrets, library: first.library)
        defer { agent.stop() }
        // 接着等消息是后台起来以后另起的小任务（AgentService 里 bot.resume()）：等它接上再问（待定第 189 张，和手机收件同一类）
        try await PhoneInboxTests.waitUntil { try await Self.bot(agent)["state"].string == "bound" }
        fake.send(from: 42, text: "https://x.com/alice/status/101")
        try await PhoneInboxTests.waitUntil { fake.said.count == 2 }
        try await Task.sleep(for: .milliseconds(300))
        #expect(fake.said.count == 2, "重启以后不把收过的那条再收一遍、再回一遍")

        let rebound = try await agent.post(TelegramAPI.rebind, .object([:]), origin: nil)
        #expect(rebound.body["state"].string == "waiting" && rebound.body["user"] == .null)
        fake.send(from: 77, username: "newme", text: "hi")
        try await PhoneInboxTests.waitUntil { try await Self.bot(agent)["user"].string == "@newme" }

        let gone = try await agent.post(TelegramAPI.remove, .object([:]), origin: nil)
        #expect(gone.body["state"].string == "off" && gone.body["bot"] == .null && secrets.all.isEmpty, "断开：口令从密钥簿删掉")
        fake.send(from: 77, text: "https://x.com/alice/status/102")
        try await Task.sleep(for: .milliseconds(300))
        #expect(try agent.items().count == 2, "断开以后不再收")
    }

    @Test("拿不全的推文进收件箱，回一句回电脑在 himind 里打开就能存；和拿全的一起发，各说各的（公众号这条线第 17 张）") func waiting() async throws {
        let fake = try FakeTelegram.start()
        let remote = try FakeXServer.start()
        remote.reply("/2/conversation/100", FakeXServer.conversation([FakeXServer.tweet("100")]))
        let agent = try await Self.start(fake, remote: remote)
        defer { agent.stop(); fake.stop(); remote.stop() }
        _ = try await Self.connect(agent, FakeTelegram.token)
        fake.send(from: 42, username: "me", text: "/start")
        try await PhoneInboxTests.waitUntil { fake.said.count == 1 }

        fake.send(from: 42, text: "https://x.com/alice/status/200")
        try await PhoneInboxTests.waitUntil { fake.said.count == 2 }
        #expect(fake.said[1].text == "这条推文暂时拿不全，已放进收件箱，回电脑在 himind 里打开就能存", "防：拿不全也回「已存入」，回电脑找不到")
        fake.send(from: 42, text: "https://x.com/alice/status/100 https://x.com/bob/status/300 https://x.com/carol/status/400")
        try await PhoneInboxTests.waitUntil { fake.said.count == 3 }
        #expect(fake.said[2].text == "已存入 himind\n有 2 条推文暂时拿不全，已放进收件箱，回电脑在 himind 里打开就能存")
        #expect(try agent.items().map { $0["source_id"]?.text } == ["100"])
        let waiting = try await agent.get(PhoneAPI.waiting).body["links"].array ?? []
        let urls = ["https://x.com/alice/status/200", "https://x.com/bob/status/300", "https://x.com/carol/status/400"]
        #expect(Set(waiting.compactMap { $0["url"].string }) == Set(urls))
        #expect(waiting.allSatisfy { $0["via"].string == "telegram" })
        #expect(try await Self.bot(agent)["collected"].int == 4, "收下几条照旧数全部推文链接")
    }

    @Test("连不上 Telegram、口令失效：各说清楚") func problems() async throws {
        let remote = try FakeXServer.start()
        let agent = try await Self.start(nil, remote: remote)
        defer { agent.stop(); remote.stop() }
        let offline = try await Self.connect(agent, FakeTelegram.token)
        #expect(offline.status == 502 && offline.body["error"].string?.contains("中国大陆需使用代理") == true)

        let fake = try FakeTelegram.start()
        let secrets = MemorySecrets()
        let other = try await Self.start(fake, remote: remote, secrets: secrets)
        defer { other.stop(); fake.stop() }
        _ = try await Self.connect(other, FakeTelegram.token)
        fake.revoked = true  // 用户在 BotFather 那边换了口令
        try await PhoneInboxTests.waitUntil { try await Self.bot(other)["state"].string == "bad_token" }
    }

    @Test("只给窗口用；正文写错说清楚") func rejects() async throws {
        let remote = try FakeXServer.start()
        let agent = try await Self.start(nil, remote: remote)
        defer { agent.stop(); remote.stop() }
        #expect(try await agent.get(TelegramAPI.bot, origin: TestAgent.pluginOrigin).status == 403)
        #expect(try await agent.post(TelegramAPI.token, .object(["token": .string(FakeTelegram.token)])).status == 403)
        let extra = try await agent.post(TelegramAPI.token, .object(["token": .string("1"), "x": .int(1)]), origin: nil)
        #expect(extra.status == 400 && extra.body["error"].string == "不认识的一项：x")
        let long = try await Self.connect(agent, String(repeating: "1", count: TelegramAPI.maxToken + 1))
        #expect(long.status == 400)
        #expect(try await agent.send("PUT", TelegramAPI.bot, origin: nil).status == 405)
    }
}
