import Foundation
import Shared
import Testing
@testable import Agent

// 思考深度（本机 AI 工具第 12 张，2026-12-25 用户要的：选了渠道和模型以后还要能选思考深度）：跟着功能记、换模型就清掉、问的时候真的带上；
// 各家的写法（Claude Code 的 --effort、通用接口的 reasoning_effort、OpenRouter 的 reasoning.effort、ChatGPT 的 reasoning.effort）；模型不收时说清楚。
@Suite struct AIEffortTests {
    private let hi: [AIClient.Message] = [.init(role: "user", content: "你好")]

    private func use(_ agent: TestAgent, _ feature: String, _ model: String?, _ more: [String: JSONValue] = [:]) async throws -> TestAgent.Reply {
        let body: [String: JSONValue] = ["feature": .string(feature), "model": model.map { .string($0) } ?? .null]
        return try await agent.post(AIModelAPI.use, .object(body.merging(more) { $1 }), origin: nil)
    }

    @Test("跟着功能记：各选各的、问时交给工具；没写回默认，换了模型、不用了、删了模型都清掉；关掉再开还在")
    func perFeature() async throws {
        let askers: LocalAskers = { id, choice in
            id == "claude" ? LocalToolAsker(name: "\(choice.model ?? "默认") \(choice.effort?.rawValue ?? "默认")") { _, _ in .success(.init(text: "好")) } : nil
        }
        let agent = try await TestAgent.start(localAskers: askers)
        defer { agent.stop() }
        let first = try await use(agent, "translate", "claude", ["tool_model": .string("opus"), "effort": .string("max")])
        #expect(first.status == 200 && first.body["efforts"] == .object(["translate": .string("max")]))
        let both = try await use(agent, "tidyTranscript", "claude", ["effort": .string("low")])
        #expect(both.body["efforts"] == .object(["translate": .string("max"), "tidyTranscript": .string("low")]), "防：两个功能用同一个工具时串了")
        #expect(try await agent.agent.ai.asker(for: .translate)?.name == "opus max", "防：选了问的时候不带")
        #expect(try await agent.agent.ai.asker(for: .tidyTranscript)?.name == "默认 low")

        let before = try await agent.agent.library.chosenModel(for: .translate)
        #expect(try await use(agent, "translate", "claude", ["tool_model": .string("opus")]).body["efforts"] == .object(["tidyTranscript": .string("low")]))
        #expect(try await agent.agent.library.chosenModel(for: .translate) != before, "防：因为这一档停下的队，换了一档还停着")

        let added = try await agent.post(AIModelAPI.models, .object(["url": .string("https://openrouter.ai/api/v1"), "model": .string("a/b")]), origin: nil)
        let online = try #require(added.body["models"].array?.first?["id"].string)
        _ = try await use(agent, "translate", online, ["effort": .string("high")])
        let asker = try #require(try await agent.agent.ai.asker(for: .translate) as? OnlineAsker)
        #expect(asker.effort == .high)
        #expect(try await use(agent, "tidyTranscript", nil).body["efforts"] == .object(["translate": .string("high")]))

        agent.stop(keepLibrary: true)
        let restarted = try await TestAgent.start(library: agent.library, localAskers: askers)
        defer { restarted.stop() }
        #expect(try await restarted.agent.ai.list().efforts == ["translate": .high], "防：关掉再开选的没了")
        let removed = try await restarted.post(AIModelAPI.remove, .object(["id": .string(online)]), origin: nil)
        #expect(removed.body["efforts"] == .object([:]))
        // 以前记的没有这一项
        let old = try JSONDecoder().decode(Library.StoredAIModels.self, from: Data(#"{"models":[],"uses":{"translate":"claude"}}"#.utf8))
        #expect(old.efforts.isEmpty && old.effort(for: .translate) == nil)
    }

    @Test("不认得的档、没有这一项的模型都拒收，原来选的不动")
    func rejects() async throws {
        let agent = try await TestAgent.start(localAskers: { id, _ in
            id == "agy" || id == "claude" ? LocalToolAsker(name: id) { _, _ in .success(.init(text: "好")) } : nil
        })
        defer { agent.stop() }
        _ = try await use(agent, "translate", "claude", ["effort": .string("high")])
        let unknown = try await use(agent, "translate", "claude", ["effort": .string("ultra")])
        #expect(unknown.status == 400 && unknown.body["error"].string == "effort 要写 minimal、low、medium、high、xhigh、max 里的一个")
        let inName = try await use(agent, "translate", "agy", ["effort": .string("high")])
        #expect(inName.status == 400 && inName.body["error"].string == "Antigravity 的思考深度包含在模型名中，请直接选择对应的模型",
                "防：收下了却没有照它问")
        let added = try await agent.post(AIModelAPI.models, .object(["url": .string("https://api.openai.com/v1"), "model": .string("画"),
                                                                     "image": .object([:])]), origin: nil)
        let painter = try #require(added.body["models"].array?.first?["id"].string)
        #expect(try await use(agent, "projectCover", painter, ["effort": .string("low")]).status == 400)
        #expect(try await agent.agent.ai.list().efforts == ["translate": .high])
    }

    @Test("Claude Code：选了哪档交哪档，没选用低")
    func claude() {
        func effort(_ picked: AIModelAPI.Effort?) -> String? {
            let arguments = ClaudePrint.arguments(systemFile: nil, effort: picked)
            return arguments.firstIndex(of: "--effort").map { arguments[$0 + 1] }
        }
        #expect(effort(nil) == "low" && effort(.max) == "max" && effort(.medium) == "medium")
    }

    @Test("接口模型：通用接口写 reasoning_effort，OpenRouter 写 reasoning.effort；没选的一个字都不多带")
    func online() async throws {
        #expect(AIClient.thinking(.high, host: "generativelanguage.googleapis.com") == ["reasoning_effort": .string("high")])
        #expect(AIClient.thinking(.minimal, host: "openrouter.ai") == ["reasoning": .object(["effort": .string("minimal")])])
        #expect(AIClient.thinking(.low, host: "notopenrouter.ai") == ["reasoning_effort": .string("low")])
        let ai = try FakeAIServer.start()
        defer { ai.stop() }
        func ask(_ effort: AIModelAPI.Effort?) async -> Result<String, AIClient.Failure> {
            await OnlineAsker(client: AIClient(network: .ephemeral, pace: .once), name: "假模型", url: ai.base, model: FakeAIServer.model, key: FakeAIServer.key,
                              effort: effort).ask(hi)
        }
        #expect(await ask(nil) == .success("好"))
        #expect(await ask(.medium) == .success("好"))
        #expect(ai.asked.map(\.effort) == [nil, "medium"], "防：没选也带一个，不收这一项的老模型就问不成了")
        // 不收这一档的：说清楚是思考深度的事、去哪里换；不悄悄去掉再问一遍
        let failure = await ask(.xhigh).failure
        #expect(failure?.brief == "所选模型不支持「超高」的思考深度，请到设置「AI 功能」中换一档")
        #expect(failure?.message.hasSuffix("接口返回：Unsupported value: 'reasoning_effort' does not support 'xhigh' with this model.") == true)
        #expect(failure?.reach == .everything, "防：排着队的一件件都去碰一回")
        #expect(ai.asked.count == 3)
    }

    @Test("别的报错不算到思考深度头上：没选过、额度满了、密钥不对的照原来的说")
    func otherFailures() {
        let refused = AIClient.Failure(message: "接口无法处理此请求（400），请检查模型名。接口返回：bad reasoning_effort", reach: .unsure)
        #expect(AIClient.refusedEffort(refused, nil) == refused)
        let model = AIClient.Failure(message: "接口无法处理此请求（400），请检查模型名。接口返回：unknown model", reach: .unsure)
        #expect(AIClient.refusedEffort(model, .high) == model)
        let busy = AIClient.Failure(message: "额度用完（429）。接口返回：reasoning tokens", temporary: .busy)
        #expect(AIClient.refusedEffort(busy, .high) == busy)
    }

    @Test("ChatGPT 订阅：选了写 reasoning.effort，没选不带；不收这一档的说清楚")
    func chatgpt() async throws {
        let rig = try ChatGPTSignInTests.Rig()
        defer { rig.stop() }
        try await rig.signIn()
        rig.fake.reply = { _ in .text(["好"]) }
        #expect(await rig.account.asker(model: "gpt-fake", effort: .high).ask(hi) == .success("好"))
        #expect(rig.fake.asked.last?["reasoning"] == .object(["effort": .string("high")]))
        #expect(await rig.account.asker(model: "gpt-fake").ask(hi) == .success("好"))
        #expect(rig.fake.asked.last?["reasoning"] == .null)
        rig.fake.reply = { _ in .status(400, #"{"error":{"message":"Unsupported value: 'max' is not supported for reasoning.effort"}}"#) }
        #expect(await rig.account.asker(model: "gpt-fake", effort: .max).ask(hi).failure?.brief == "所选模型不支持「最高」的思考深度，请到设置「AI 功能」中换一档")
    }
}

private extension Result where Failure == AIClient.Failure {
    var failure: AIClient.Failure? {
        guard case .failure(let failure) = self else { return nil }
        return failure
    }
}
