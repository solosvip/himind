import Foundation
import Shared
import Synchronization
import Testing
@testable import Agent

// 用 ChatGPT 订阅：问（本机 AI 工具第 05 张，docs/adr/0017）。接本机的假 OpenAI（FakeOpenAI）。
// 防：问的那一段带了这条路不收的东西（system 那种、temperature）、没开 store 关和 stream、回话没拼全、
// 凭证快到期不续、几处同时问各续各的（续期凭证换新后旧的作废，第二个会把登录续掉）、续期凭证不能用了还留着登录、
// 断开了 himind 以后一直拿旧凭证问、额度用完 / 模型没有 / 回到一半出错说不清楚；功能分给 ChatGPT 以后翻译不经它问。
@Suite struct ChatGPTAskTests {
    typealias Rig = ChatGPTSignInTests.Rig
    private let hi: [AIClient.Message] = [.init(role: "system", content: "你是助手"), .init(role: "user", content: "你好")]

    @Test("问：系统提示放 instructions，别的放 input；store 关、stream 开，不带别的；回话一段段拼起来；没选模型用名单第一个")
    func ask() async throws {
        let rig = try Rig()
        defer { rig.stop() }
        try await rig.signIn()
        rig.fake.reply = { _ in .text(["你", "好呀"]) }
        #expect(await rig.account.asker(model: nil).ask(hi) == .success("你好呀"))
        let body = try #require(rig.fake.asked.first)
        #expect(body == .object(["model": .string("gpt-fake"), "instructions": .string("你是助手"), "store": .bool(false), "stream": .bool(true),
                                 "input": .array([.object(["role": .string("user"), "content": .string("你好")])])]))
        #expect(await rig.account.asker(model: "gpt-fake-mini").ask(hi) == .success("你好呀"))
        #expect(rig.fake.asked.last?["model"] == .string("gpt-fake-mini"), "防：功能里选的模型没带上")
        // 翻译一段段显示：写一截听一截
        let heard = Mutex<[String]>([])
        #expect(await rig.account.asker(model: nil).ask(hi, heard: { piece in heard.withLock { $0.append(piece) } }) == .success("你好呀"))
        #expect(heard.withLock { $0 } == ["你", "好呀"])
        // 带图的一问：字一段，图跟在后面
        #expect(await rig.account.asker(model: nil).ask(PicturesTests.shown) == .success("你好呀"))
        #expect(rig.fake.asked.last?["input"].array?.first?["content"] == .array([
            .object(["type": .string("input_text"), "text": .string("抄这张")]),
            .object(["type": .string("input_image"), "image_url": .string("data:image/jpeg;base64," + PicturesTests.packed)])]))
    }

    @Test("凭证剩不到 2 分钟先续期；几处同时问只续一次；续回来的新续期凭证存进钥匙串")
    func refresh() async throws {
        let rig = try Rig()
        defer { rig.stop() }
        try await rig.signIn()
        rig.clock.advance(seconds: 3500)
        rig.fake.hold = 0.1
        let asker = rig.account.asker(model: "gpt-fake")
        async let one = asker.ask(hi)
        async let two = asker.ask(hi)
        async let three = asker.ask(hi)
        #expect(await [one, two, three] == Array(repeating: .success("好"), count: 3))
        #expect(rig.fake.refreshed == 1, "防：同时续了几次，续期凭证用过又用、登录被 OpenAI 作废")
        let login = try #require(try ChatGPTVault(secrets: rig.secrets).login())
        #expect(login.refreshToken == "rt-2" && login.accessToken == "at-2" && login.expiresAt == rig.clock.date.addingTimeInterval(3600))
    }

    @Test("续期凭证不能用了：删掉登录，说清楚要重新登录；续期时连不上（OpenAI 那边出错），登录留着")
    func refreshFails() async throws {
        let rig = try Rig()
        defer { rig.stop() }
        try await rig.signIn()
        rig.clock.advance(seconds: 3600)
        rig.fake.refreshError = "server_error"
        let shaky = await rig.account.asker(model: "gpt-fake").ask(hi)
        #expect(shaky == .failure(.init(message: "续期 ChatGPT 的登录没成：HTTP 400 server_error")))
        #expect(try ChatGPTVault(secrets: rig.secrets).login() != nil, "防：一时连不上就把登录删了")
        rig.fake.refreshError = "refresh_token_reused"
        #expect(await rig.account.asker(model: "gpt-fake").ask(hi) == .failure(.init(message: ChatGPTAccount.expired)))
        #expect(try ChatGPTVault(secrets: rig.secrets).login() == nil && rig.secrets.all["host"] != nil)
        let state = try await rig.account.state()
        #expect(!state.signedIn && state.problem == ChatGPTAccount.expired, "防：设置里看不出为什么不能用了")
    }

    @Test("问的时候 401：续一次再问；还是 401 就是断开了 himind，删掉登录、说清楚")
    func unauthorized() async throws {
        let rig = try Rig()
        defer { rig.stop() }
        try await rig.signIn()
        rig.fake.rejectAll = true
        #expect(await rig.account.asker(model: "gpt-fake").ask(hi) == .failure(.init(message: ChatGPTAccount.revoked)))
        #expect(rig.fake.refreshed == 1 && rig.fake.asked.count == 2, "防：401 不续期直接登出，或者一直重试")
        #expect(try ChatGPTVault(secrets: rig.secrets).login() == nil)
    }

    @Test("接口没收、回到一半出错、断在半路：照原因说清楚")
    func failures() async throws {
        let rig = try Rig()
        defer { rig.stop() }
        try await rig.signIn()
        let asker = rig.account.asker(model: "gpt-x")
        // 后两样是归到哪一种：等一等就好的是哪种忙；不是忙的，换一件事问还行不行（「拆」照它决定等、停还是跳过）
        let cases: [(FakeOpenAI.Reply, String, AIClient.Failure.Temporary?, AIClient.Failure.Reach)] = [
            (.status(429, #"{"error":{"code":"usage_limit_reached","message":"limit"}}"#), "ChatGPT 订阅的额度用完了，或者问得太频繁（429）：limit",
             .busy, .everything),
            (.status(404, #"{"error":{"code":"model_not_found","message":"nope"}}"#), "ChatGPT 里没有所选模型「gpt-x」：nope", nil, .everything),
            (.status(403, #"{"error":{"message":"not allowed"}}"#), "这个 ChatGPT 账号不能给 himind 用订阅额度（403）：not allowed", nil, .everything),
            (.status(503, "{}"), "ChatGPT 的接口出错（503），请稍后重试", .server, .everything),
            (.events([#"{"type":"response.failed","response":{"error":{"code":"server_error","message":"boom"}}}"#]), "ChatGPT 没回成（server_error）：boom",
             .server, .everything),
            (.events([#"{"type":"response.incomplete","response":{"incomplete_details":{"reason":"max_output_tokens"}}}"#]),
             "ChatGPT 的回话没写完（max_output_tokens）", nil, .shorter),
            (.events([#"{"type":"response.output_text.delta","delta":"半"}"#]), "ChatGPT 的回话断在半路，请重试", .offline, .everything),
            (.events([#"{"type":"response.completed","response":{}}"#]), "ChatGPT 没回内容", nil, .unsure),
        ]
        for (reply, said, temporary, reach) in cases {
            rig.fake.reply = { _ in reply }
            guard case .failure(let failure) = await asker.ask(hi) else {
                Issue.record("该问不成：\(said)")
                continue
            }
            #expect(failure.message == said && failure.temporary == temporary && failure.reach == reach, "\(failure)")
        }
        #expect(try ChatGPTVault(secrets: rig.secrets).login() != nil, "防：额度用完、模型不对这些也把登录删了")
    }

    @Test("功能分给 ChatGPT、选它的哪个模型：分配照收，点「翻译」经它问；设置里的「测试」也问它；窗口的接口不收插件的")
    func throughAgent() async throws {
        let fake = try FakeOpenAI.start(), secrets = MemorySecrets()
        defer { fake.stop() }
        let agent = try await TestAgent.start(chatgptSecrets: secrets, chatgpt: fake.endpoints)
        defer { agent.stop() }
        fake.now = { TestAgent.now }
        #expect(try await agent.get(ChatGPTAPI.state, origin: TestAgent.pluginOrigin).status == 403, "防：插件、网页能看用户的 ChatGPT 登录")
        let started = try await agent.send("POST", ChatGPTAPI.signIn, body: Data("{}".utf8), origin: nil)
        try await fake.approve(try #require(started.body["url"].string))
        var state = JSONValue.null
        for _ in Patience() {
            guard state["signed_in"] != .bool(true) else { break }
            state = try await agent.get(ChatGPTAPI.state, origin: nil).body
            try await Task.sleep(for: .milliseconds(25))
        }
        #expect(state["email"] == .string(FakeOpenAI.email) && state["models"].array?.count == 2)

        let use = #"{"feature":"translate","model":"chatgpt","tool_model":"gpt-fake-mini"}"#
        let used = try await agent.send("POST", AIModelAPI.use, body: Data(use.utf8), origin: nil)
        #expect(used.status == 200 && used.body["uses"] == .object(["translate": .string("chatgpt"), "readPictures": .string("mac")]))
        #expect(used.body["tool_models"] == .object(["translate": .string("gpt-fake-mini")]))
        fake.reply = { body in
            let asked = (try? JSONValue.parse(Data((body["input"].array?.last?["content"].string ?? "").utf8)))?.array ?? []
            let out = JSONValue.array(asked.map { .object(["id": $0["id"], "text": .string("译：" + ($0["text"].string ?? ""))]) })
            return .text([String(decoding: (try? out.encoded()) ?? Data(), as: UTF8.self)])
        }
        let tweet = FakeTweets.tweet("100", handle: "alice", text: "Hello world", lang: "en")
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [tweet]))
        #expect(try await agent.send("POST", TranslateAPI.path, body: Data(#"{"id": 1, "part": "main"}"#.utf8), origin: nil).status == 200)
        let shown = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await agent.get("/v1/items/detail?id=1").data)
        #expect(shown.root.translation?.text == "译：Hello world", "防：分给 ChatGPT 的功能没经它问")
        #expect(fake.asked.last?["model"] == .string("gpt-fake-mini") && fake.asked.last?["instructions"] == .string(Translator.prompt))

        fake.reply = { _ in .text(["好"]) }
        let tested = try await agent.send("POST", AIModelAPI.test, body: Data(#"{"url":"","model":"","id":"chatgpt"}"#.utf8), origin: nil)
        #expect(tested.body["ok"] == .bool(true) && fake.asked.last?["model"] == .string("gpt-fake"), "防：测试没用 ChatGPT 名单里第一个模型")

        let out = try await agent.send("POST", ChatGPTAPI.signOut, body: Data("{}".utf8), origin: nil)
        #expect(out.body["signed_in"] == .bool(false) && secrets.all.keys.sorted() == ["host"])
        let extra = try await agent.send("POST", ChatGPTAPI.signIn, body: Data(#"{"x":1}"#.utf8), origin: nil)
        #expect(extra.status == 400)
    }
}
