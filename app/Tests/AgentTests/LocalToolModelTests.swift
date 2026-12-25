import Foundation
import Shared
import Testing
@testable import Agent

// 本机 AI 工具选模型（本机 AI 工具第 07 张）：找的时候读模型名单（Claude Code 从帮助、再接上官方文档列的 haiku；agy 从列模型）。
// 模型跟着功能走（2026-12-04 用户定：翻译用 Claude Code 的 haiku、校对用它的 opus）：分配时一起选，记进资料库，回名单时写在 tool_models；
// 问的时候带上（Claude Code 加 --model，agy 开会话后先 session/set_model），它没有这个模型时说清楚。
// 帮助、列模型的原话照 2026-12-03 真的 Claude Code 2.1.336、agy 1.5.23 抄的；问的那一步用假的 claude、agy（Support/FakeClaude、FakeAgy）。
@Suite struct LocalToolModelTests {
    let folder = TestTemp.root.appending(path: "himind-local-models-\(UUID().uuidString)")
    var home: URL { folder.appending(path: "home") }

    /// Claude Code 2.1.336 的帮助里 --model 前后那几段（折行照原样）
    static let claudeHelp = """
        Options:
          --fallback-model <model>              Models to fall back to when the main
                                                model is busy or unavailable
                                                (comma-separated, in order), e.g. 'haiku'.
          --model <model>                       Model for the current session. Use an
                                                alias for the latest model (e.g.
                                                'fable', 'opus', or 'sonnet') or a
                                                model's full name.
          --name <name>                         Name for the session, e.g. 'notes'.
        """

    @Test("读模型名单：Claude Code 取帮助里 --model 那一段举的名字（不串到前后的开关）；agy 取列出来的表，不像的行不要")
    func reads() {
        #expect(LocalToolCheck.examples(Self.claudeHelp).map(\.id) == ["fable", "opus", "sonnet"], "防：串进 --fallback-model、--name 里的例子")
        #expect(LocalToolCheck.examples(Self.claudeHelp).first == .init(id: "fable", name: "fable"))
        #expect(LocalToolCheck.examples("  --model <model>  Model for the current session.\n  --name <x>  'notes'").isEmpty)
        #expect(LocalToolCheck.examples("Options:\n  --verbose  'x'").isEmpty, "帮助里没有 --model 的：名单是空的")
        // 官方文档列了、帮助里没举的接在后面；帮助里已经有的不重复；帮助里没有 --model 的不接（那个版本不能选）
        #expect(LocalToolCheck.examples(Self.claudeHelp, also: ["haiku", "opus"]).map(\.id) == ["fable", "opus", "sonnet", "haiku"],
                "防：用户要给翻译选 haiku，名单里没有")
        #expect(LocalToolCheck.examples("Options:\n  --verbose  'x'", also: ["haiku"]).isEmpty)
        let listed = LocalToolCheck.listed("gemini-4-neon-high\tGemini 4 Neon (High)\nclaude-opus-5-5-low\tClaude Opus 5.5 (Low)\n"
                                           + "Loading models...\nbad id\tname\n\n")
        #expect(listed == [.init(id: "gemini-4-neon-high", name: "Gemini 4 Neon (High)"), .init(id: "claude-opus-5-5-low", name: "Claude Opus 5.5 (Low)")])
    }

    @Test("找的时候：能用的才带名单，还没登录的不带（用不了，列了也选不成）")
    func checkFills() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "claude")
        let others = LocalToolCatalog.claude.flags.filter { $0 != "--model" }
        let help = "Options:\n" + others.map { "  \($0) <value>  说明" }.joined(separator: "\n") + "\n" + Self.claudeHelp
        func claude(_ status: String) async -> AIModelAPI.LocalTool {
            await LocalToolCheck(verify: { _, _ in true }, run: { _, arguments, _, _, _ in
                switch arguments.first {
                case "--version": .init(status: 0, out: "2.1.336 (Claude Code)\n", err: "")
                case "--help": .init(status: 0, out: help, err: "")
                default: .init(status: 0, out: status, err: "")
                }
            }, home: home).check(LocalToolCatalog.claude, file, in: folder)
        }
        #expect(await claude(#"{"loggedIn":true,"authMethod":"claude.ai"}"#).models.map(\.id) == ["fable", "opus", "sonnet", "haiku"])
        let out = await claude(#"{"loggedIn":false}"#)
        #expect(out.state == .notLoggedIn && out.models.isEmpty)
        func agy(_ said: ProgramRun.Output) async -> AIModelAPI.LocalTool {
            await LocalToolCheck(verify: { _, _ in true }, run: { _, arguments, _, _, _ in
                arguments.last == "--version" ? .init(status: 0, out: "1.5.23\n", err: "") : said
            }, home: home).check(LocalToolCatalog.antigravity, folder.appending(path: "agy"), in: folder)
        }
        #expect(await agy(.init(status: 0, out: "gemini-4-neon-low\tGemini 4 Neon (Low)\n", err: "")).models
                == [.init(id: "gemini-4-neon-low", name: "Gemini 4 Neon (Low)")])
        #expect(await agy(.init(status: 1, out: "", err: "Please sign in to view available models.\n")).models.isEmpty)
    }

    @Test("模型跟着功能走：分配时一起选、各功能各选各的、问时交给工具；写空、改分给网上模型、不用了都清掉；不合规的拒收；关掉再开还在")
    func perFeature() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        // 假的问法：名字里写着这一回交给工具的是哪个模型
        let askers: LocalAskers = { id, choice in
            id == "claude" ? LocalToolAsker(name: "claude:\(choice.model ?? "默认")") { _, _ in .success(.init(text: "好")) } : nil
        }
        let agent = try await TestAgent.start(localAskers: askers)
        defer { agent.stop() }
        func use(_ feature: String, _ model: String?, _ toolModel: String? = nil) async throws -> TestAgent.Reply {
            var body: [String: JSONValue] = ["feature": .string(feature), "model": model.map { .string($0) } ?? .null]
            if let toolModel { body["tool_model"] = .string(toolModel) }
            return try await agent.post(AIModelAPI.use, .object(body), origin: nil)
        }
        func asked(_ feature: AIModelAPI.Feature) async throws -> String? { try await agent.agent.ai.asker(for: feature)?.name }

        #expect(try await use("translate", "claude", " haiku ").body["tool_models"] == .object(["translate": .string("haiku")]))
        let both = try await use("tidyTranscript", "claude", "opus")
        #expect(both.status == 200 && both.body["tool_models"] == .object(["translate": .string("haiku"), "tidyTranscript": .string("opus")]),
                "防：两个功能用同一个工具时只能选一个模型")
        #expect(try await asked(.translate) == "claude:haiku", "防：选了问的时候不带")
        #expect(try await asked(.tidyTranscript) == "claude:opus", "防：带成别的功能的")
        #expect(try await use("translate", "claude").body["tool_models"] == .object(["tidyTranscript": .string("opus")]), "没写、写空回默认")
        #expect(try await asked(.translate) == "claude:默认")
        for bad in ["--dangerously-skip-permissions", "opus 4", "a\nb"] {
            let rejected = try await use("translate", "claude", bad)
            #expect(rejected.status == 400 && rejected.body["error"] == .string("模型名不能以「-」开头，也不能有空格、换行"), "\(bad)")
        }
        #expect(try await agent.agent.library.storedAIModels().toolModels == ["tidyTranscript": "opus"], "拒收的不改")
        // 改分给网上模型：选的工具模型清掉（网上模型用哪个模型是添加时填好的）；不用了也清掉
        let added = try await agent.post(AIModelAPI.models, .object(["name": .string("甲"), "url": .string("https://openrouter.ai/api/v1"),
                                                                     "model": .string("google/gemini-2.5-flash-lite")]), origin: nil)
        let online = try #require(added.body["models"].array?.first?["id"].string)
        #expect(try await use("tidyTranscript", online, "opus").body["tool_models"] == .object([:]), "防：网上模型那一行也挂着工具的模型")
        _ = try await use("translate", "claude", "sonnet")
        #expect(try await use("translate", nil).body["tool_models"] == .object([:]))
        _ = try await use("translate", "claude", "sonnet")
        // 不能再按工具改模型（第 07 张头一版的走法）：「改一个」只改网上模型
        let edited = try await agent.post(AIModelAPI.edit, .object(["id": .string("claude"), "name": .string(""), "url": .string(""),
                                                                    "model": .string("opus")]), origin: nil)
        #expect(edited.status == 400)
        #expect(try await agent.agent.library.storedAIModels().models.count == 1)

        agent.stop(keepLibrary: true)
        let restarted = try await TestAgent.start(library: agent.library, localAskers: askers)
        defer { restarted.stop() }
        #expect(try await restarted.agent.ai.list().toolModels == ["translate": "sonnet"], "防：关掉再开选的没了")
        #expect(try await restarted.agent.ai.asker(for: .translate)?.name == "claude:sonnet")

        // 以前记的：没有 toolModels；第 07 张头一版按工具记的 localModels 不再读，照「只增不删」原样留着
        let before = #"{"localModels":{"claude":"opus"},"models":[],"uses":{"translate":"claude"}}"#
        let old = try JSONDecoder().decode(Library.StoredAIModels.self, from: Data(before.utf8))
        #expect(old.toolModels.isEmpty && old.localModels == ["claude": "opus"])
        #expect(String(decoding: try JSONEncoder().encode(old), as: UTF8.self).contains(#""localModels":{"claude":"opus"}"#), "防：写回时把旧的丢了")
        let tool = try JSONDecoder().decode(AIModelAPI.LocalTool.self, from: Data(
            #"{"id":"agy","model":"x","name":"Antigravity","state":"ready","note":"用你登录的 Google 账号","version":"1.5.23","path":"/x/agy"}"#.utf8))
        #expect(tool.models.isEmpty, "第 07 张以前记的没有 models；头一版带的 model 不认也不报错")
    }

    @Test("问 Claude Code：选了模型带 --model，没选不带；它说没有这个模型时说清楚")
    func asksClaude() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        func ask(_ model: String?, _ reply: String, in name: String) async throws -> (Result<String, AIClient.Failure>, [String]) {
            let fake = try FakeClaude(in: folder.appending(path: name), reply: reply)
            let tool = LocalAskTests.tool(fake.file)
            let said = await LocalAsk(stored: { _ in tool }, verify: { _, _ in true }, home: URL(filePath: "/Users/someone"))
                .askers("claude", .init(model: model))!.ask(LocalAskTests.messages)
            return (said, fake.arguments)
        }
        let (chosen, withModel) = try await ask("opus", FakeClaude.answer("好"), in: "选了")
        #expect(try chosen.get() == "好")
        #expect(Array(withModel.suffix(2)) == ["--model", "opus"])
        let (_, plain) = try await ask(nil, FakeClaude.answer("好"), in: "没选")
        #expect(!plain.contains("--model"), "防：没选也带一个，不是用它自己的默认")
        let (gone, _) = try await ask("claude-old-1", FakeClaude.failure("There's an issue with the selected model (claude-old-1). It may not exist "
                                                                       + "or you may not have access to it.", error: "model_not_found"), in: "没有")
        #expect(gone.failureMessage == "Claude Code 中没有所选模型，或无权使用此模型")
    }

    @Test("问 Antigravity：选了模型，开会话后先换过去再问；它不认得这个模型就不问了、说清楚，不悄悄用默认的答")
    func asksAgy() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        func ask(_ model: String, _ steps: [String], in name: String) async throws -> (String?, FakeAgy) {
            let fake = try FakeAgy(in: folder.appending(path: name), steps: steps)
            let tool = AIModelAPI.LocalTool(id: "agy", name: "Antigravity", state: .ready, note: "", version: "1.5.23", path: fake.file.path)
            let ask = LocalAsk(stored: { _ in tool }, verify: { _, _ in true }, home: URL(filePath: "/Users/someone")) {
                program, arguments, environment, folder, patience, feed, lines in
                await ProgramRun.run(URL(filePath: arguments[2]), Array(arguments.dropFirst(3)), environment: environment, in: folder,
                                     patience: patience, feed: feed, lines: lines)
            }
            let said = await ask.askers("agy", .init(model: model))!.ask(LocalAskTests.messages)
            return (said.failureMessage ?? (try? said.get()), fake)
        }
        let (answer, fake) = try await ask("gemini-4-neon-low", [FakeAgy.initialized(), FakeAgy.opened,
                                                                 FakeAgy.say([#"{"jsonrpc":"2.0","result":{},"id":4}"#]),
                                                                 FakeAgy.say([FakeAgy.chunk("好"), FakeAgy.done()])], in: "换了")
        #expect(answer == "好")
        let sent = fake.sent
        #expect(sent.map { $0["method"] as? String } == ["initialize", "session/new", "session/set_model", "session/prompt"])
        let params = sent[2]["params"] as? [String: Any]
        #expect(params?["modelId"] as? String == "gemini-4-neon-low" && params?["sessionId"] as? String == FakeAgy.session)
        #expect((sent[3]["params"] as? [String: Any])?["sessionId"] as? String == FakeAgy.session)

        let (gone, unasked) = try await ask("gemini-old", [FakeAgy.initialized(), FakeAgy.opened,
                                                           FakeAgy.say([FakeAgy.error(4, -32602, "Unknown model ID: gemini-old")]),
                                                           FakeAgy.say([FakeAgy.chunk("好"), FakeAgy.done()])], in: "没有")
        #expect(gone == "Antigravity 中没有所选模型，或无权使用此模型")
        #expect(!unasked.sent.contains { $0["method"] as? String == "session/prompt" }, "防：换不过去还接着问，用默认的模型答了")
        // 它不认这一步（以后的版本）：说不能选模型；同一个码别的原因（-32602 是通用的「参数不对」）照它的原话说，不说成没有这个模型
        for (code, said, expected) in [(-32601, "Method not found", "这个版本的 Antigravity 不能选模型，请在设置的功能分配里改用默认模型"),
                                       (-32602, "Invalid params: sessionId", "Antigravity 报错：Invalid params: sessionId")] {
            let (message, other) = try await ask("gemini-4-neon-low", [FakeAgy.initialized(), FakeAgy.opened, FakeAgy.say([FakeAgy.error(4, code, said)]),
                                                                       FakeAgy.say([FakeAgy.chunk("好"), FakeAgy.done()])], in: "错\(code)")
            #expect(message == expected, "\(code)")
            #expect(!other.sent.contains { $0["method"] as? String == "session/prompt" }, "\(code)")
        }
    }
}
