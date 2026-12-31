import Foundation
import Shared
import Testing
@testable import Agent

// 决策模型（快速决策和技能第 10 张）：三家写法各问对、读对；加、改、删和接口模型一份名单；只能分给快速决策；
// 选给快速决策以前要同意把新收藏的文字发给这一家，同意过的记住。对着本机的假决策模型（FakeDecisionServer），不调真接口。
@Suite struct DecisionModelTests {
    private static let formats: [AIModelAPI.DecisionFormat] = [.typesafe, .google, .openai]

    private func client() -> DecisionClient { DecisionClient(client: AIClient(network: .ephemeral, pace: .once)) }

    private func url(_ fake: FakeDecisionServer, _ format: AIModelAPI.DecisionFormat) -> String {
        switch format {
        case .typesafe: fake.typesafe
        case .google: fake.google
        case .openai: fake.openai
        }
    }

    @Test("三家写法：材料、问题、密钥放的地方都照官方文档，概率照问的先后回来", arguments: formats) func asks(format: AIModelAPI.DecisionFormat) async throws {
        let fake = try FakeDecisionServer.start()
        defer { fake.stop() }
        let target = DecisionClient.Target(format: format, url: url(fake, format) + "/", model: "judge-1", key: FakeDecisionServer.key)
        let answers = try await client().ask(target, about: "周末去露营", ["讲股票吗", "今天下雨吗"]).get()
        #expect(answers == [0.02, 0.97])
        let asked = try #require(fake.asked.first)
        #expect(asked.model == "judge-1" && asked.content == "周末去露营")
        #expect(asked.questions == ["讲股票吗", "今天下雨吗"])
    }

    @Test("问题多过一次能收的：分几次问，接起来先后不乱；有一次没问通，整个算没问通", arguments: formats) func splits(format: AIModelAPI.DecisionFormat) async throws {
        let fake = try FakeDecisionServer.start()
        defer { fake.stop() }
        let most = DecisionClient.mostQuestions(format, host: "127.0.0.1")
        fake.most = most
        fake.chance = { (Double($0) ?? 0) / 10_000 }
        let target = DecisionClient.Target(format: format, url: url(fake, format), model: "judge-1", key: FakeDecisionServer.key)
        let questions = (0..<(most * 2 + 3)).map(String.init)
        #expect(try await client().ask(target, about: "字", questions).get() == questions.map { (Double($0) ?? 0) / 10_000 })
        #expect(fake.asked.map(\.questions.count) == [most, most, 3])

        fake.most = 2
        let refused = await client().ask(target, about: "字", questions)
        #expect((try? refused.get()) == nil)
    }

    @Test("阿里云百炼一次只收 16 道，别家的照各自的上限") func limits() {
        #expect(DecisionClient.mostQuestions(.typesafe, host: "ws-1.cn-beijing.maas.aliyuncs.com") == 16)
        #expect(DecisionClient.mostQuestions(.typesafe, host: "api.typesafe.ai") == 64)
        #expect(DecisionClient.mostQuestions(.openai, host: "api.openai.com") == 400)
        #expect(DecisionClient.mostQuestions(.google, host: "generativelanguage.googleapis.com") == 1000)
    }

    @Test("回话读不懂的不乱猜：少了一道、概率不在 0～1、格式不是这一家的都算没问通；拒答的那一道空着") func reads() async throws {
        let half: JSONValue = .object(["answers": .object(["q0": .object(["type": .string("noul"), "noul": .double(0.4)])])])
        #expect(DecisionClient.answers(.typesafe, half, count: 1) == [0.4])
        #expect(DecisionClient.answers(.typesafe, half, count: 2) == nil)
        #expect(DecisionClient.answers(.openai, half, count: 1) == nil)
        #expect(DecisionClient.answers(.typesafe, .object(["answers": .object(["q0": .object(["noul": .double(1.4)])])]), count: 1) == nil)
        #expect(DecisionClient.answers(.google, nil, count: 1) == nil)

        let fake = try FakeDecisionServer.start()
        defer { fake.stop() }
        fake.chance = { $0 == "拒答的" ? nil : 0.6 }
        let target = DecisionClient.Target(format: .openai, url: fake.openai, model: "judge-1", key: FakeDecisionServer.key)
        #expect(try await client().ask(target, about: "字", ["拒答的", "答的"]).get() == [nil, 0.6])
    }

    @Test("测试：通了回几秒；答错了、密钥不对、写法选错了、地址里还有没换掉的一段，各说清楚") func tries() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let fake = try FakeDecisionServer.start()
        defer { fake.stop() }
        func test(_ url: String, _ format: String, key: String = FakeDecisionServer.key) async throws -> (ok: Bool, message: String) {
            let fields: [String: JSONValue] = ["url": .string(url), "model": .string("judge-1"), "key": .string(key), "format": .string(format)]
            let reply = try await post(agent, AIModelAPI.test, fields)
            #expect(reply.status == 200)
            return (reply.body["ok"] == .bool(true), reply.body["message"].string ?? "没有说")
        }
        for format in Self.formats {
            let good = try await test(url(fake, format), format.rawValue)
            #expect(good.ok && good.message.isEmpty)
        }
        #expect(try await test(fake.typesafe, "typesafe", key: "bad").message.contains("密钥无效"))
        #expect(try await test(fake.typesafe, "openai").message.contains("404"))
        #expect(try await test("https://{WorkspaceId}.cn-beijing.maas.aliyuncs.com/compatible-mode/v1", "typesafe").message == "请将接口地址中的 {WorkspaceId} 换成你自己的")
        fake.chance = { _ in 0.9 }
        #expect(try await test(fake.google, "google").message == "测试题没有答对，这个模型可能不适合做判断")
    }

    @Test("和接口模型一份名单：关掉再开还在，密钥只在钥匙串里；只能分给快速决策；和接口模型不能互相改；只加了决策模型不算设好了 AI") func keeps() async throws {
        let secrets = MemorySecrets()
        let agent = try await TestAgent.start(secrets: secrets)
        let added = try await post(agent, AIModelAPI.models, ["name": .string("本机的"), "url": .string("http://127.0.0.1:9/v1"), "model": .string("judge-1"),
                                                              "key": .string("k-1"), "format": .string("typesafe")])
        let one = try #require(added.body["models"].array?.first)
        let id = try #require(one["id"].string)
        #expect(one["format"].string == "typesafe" && one["has_key"] == .bool(true))
        #expect(secrets.all == [id: "k-1"])
        #expect(try await !StartRoutesTests.done(agent).contains(.ai))

        let refused = try await post(agent, AIModelAPI.use, ["feature": .string("translate"), "model": .string(id)])
        #expect(refused.status == 400 && refused.body["error"].string == "决策模型只能用于自动归类")
        let turned = try await post(agent, AIModelAPI.edit, ["id": .string(id), "url": .string("http://127.0.0.1:9/v1"), "model": .string("judge-1")])
        #expect(turned.status == 400)
        let moved = try await post(agent, AIModelAPI.edit, ["id": .string(id), "url": .string("http://127.0.0.1:9/v1"), "model": .string("judge-2"),
                                                            "format": .string("openai")])
        #expect(moved.body["models"].array?.first?["format"].string == "openai")
        let unknown = try await post(agent, AIModelAPI.models, ["url": .string("http://127.0.0.1:9/v1"), "model": .string("x"), "format": .string("别家")])
        #expect(unknown.status == 400)

        // 开在这台电脑上的不用同意
        let used = try await post(agent, AIModelAPI.use, ["feature": .string("quickDecide"), "model": .string(id)])
        #expect(used.status == 200 && used.body["uses"]["quickDecide"].string == id)
        agent.stop(keepLibrary: true)
        let again = try await TestAgent.start(library: agent.library, secrets: secrets)
        defer { again.stop() }
        let listed = try await again.get(AIModelAPI.models)
        #expect(listed.body["models"].array?.first?["format"].string == "openai")
        #expect(listed.body["uses"]["quickDecide"].string == id)
    }

    @Test("发到外面的先要同意：没同意的选不上，同意过的记住、换回来不再问；改成另一家的快速决策先空出来") func agreement() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        func add(_ url: String, format: String? = nil) async throws -> String {
            var fields: [String: JSONValue] = ["url": .string(url), "model": .string("judge-1")]
            if let format { fields["format"] = .string(format) }
            return try #require(try await post(agent, AIModelAPI.models, fields).body["models"].array?.last?["id"].string)
        }
        func use(_ id: String?, agree: Bool? = nil) async throws -> TestAgent.Reply {
            var fields: [String: JSONValue] = ["feature": .string("quickDecide"), "model": id.map { .string($0) } ?? .null]
            if let agree { fields["agree"] = .bool(agree) }
            return try await post(agent, AIModelAPI.use, fields)
        }
        let outside = try await add("https://api.typesafe.ai/v1", format: "typesafe")
        let sameHost = try await add("https://API.typesafe.ai/v1", format: "typesafe")
        let chat = try await add("https://openrouter.ai/api/v1")
        #expect(try await agent.get(AIModelAPI.models).body["to_agree"].array?.compactMap(\.string) == [outside, sameHost, chat, ChatGPTAPI.id])

        let silent = try await use(outside)
        #expect(silent.status == 409)
        #expect(try await agent.get(AIModelAPI.models).body["uses"]["quickDecide"] == .null)
        let agreed = try await use(outside, agree: true)
        #expect(agreed.status == 200 && agreed.body["uses"]["quickDecide"].string == outside)
        // 同一家的另一个不用再同意；换成接口模型是另一家，要再问
        #expect(agreed.body["to_agree"].array?.compactMap(\.string) == [chat, ChatGPTAPI.id])
        #expect(try await use(chat).status == 409)
        #expect(try await use(nil).status == 200)
        #expect(try await use(sameHost).status == 200)

        // 翻译是用户自己点的，不用同意
        #expect(try await post(agent, AIModelAPI.use, ["feature": .string("translate"), "model": .string(chat)]).status == 200)

        let moved = try await post(agent, AIModelAPI.edit, ["id": .string(sameHost), "url": .string("https://api.openai.com/v1"), "model": .string("m"),
                                                            "format": .string("openai")])
        #expect(moved.status == 200 && moved.body["uses"]["quickDecide"] == .null)
    }

    @Test("第 10 张以前记的名单：接口模型、分配一样不少，没有写法、没有同意过的") func readsOld() throws {
        let model = #"{"id":"m1","model":"g","name":"轻量","url":"https://openrouter.ai/api/v1"}"#
        let before = #"{"localModels":{},"models":[\#(model)],"toolModels":{},"uses":{"translate":"m1"}}"#
        let old = try JSONDecoder().decode(Library.StoredAIModels.self, from: Data(before.utf8))
        #expect(old.models == [.init(id: "m1", name: "轻量", url: "https://openrouter.ai/api/v1", model: "g")])
        #expect(old.uses == ["translate": "m1"] && old.agreed.isEmpty)
    }

    private func post(_ agent: TestAgent, _ path: String, _ body: [String: JSONValue]) async throws -> TestAgent.Reply {
        try await agent.post(path, .object(body), origin: nil)
    }
}
