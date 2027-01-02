import Foundation
import Shared
import Testing
@testable import Agent

// 设置「AI 模型」用的接口（第 1 段第 22 张工单，Shared 的 AIModelAPI）：像外框那样来加、改、删、分配、测试，
// 再看重开后台还在不在、密钥是不是只在密钥簿里（检查用内存的，正式版是钥匙串）、资料库里搜不到。测试对着本机的假 AI 服务，不调真接口。
@Suite struct AIModelRoutesTests {
    @Test("加、改、删模型，关掉再开还在；密钥只在钥匙串里，资料库里哪个文件都搜不到，也不回给网页") func keepsModels() async throws {
        let secrets = MemorySecrets()
        let agent = try await TestAgent.start(secrets: secrets)
        let added = try await post(agent, AIModelAPI.models, ["name": .string("Gemini 轻量"), "url": .string("https://openrouter.ai/api/v1/"),
                                                             "model": .string("google/gemini-2.5-flash-lite"), "key": .string("  sk-or-secret-1234\n")])
        #expect(added.status == 200)
        let first = try #require(added.body["models"].array?.first)
        let id = try #require(first["id"].string)
        #expect(id.wholeMatch(of: /m[0-9a-f]{8}/) != nil)
        // 两头的空格、换行去掉；地址照填的存（末尾的 / 也留着，问的时候才补 /chat/completions）
        #expect(first["name"].string == "Gemini 轻量")
        #expect(first["url"].string == "https://openrouter.ai/api/v1/")
        #expect(first["has_key"] == .bool(true))
        #expect(first["key"] == .null)
        #expect(secrets.all == [id: "sk-or-secret-1234"])

        // 名称空着用模型名；没写密钥就是没有
        let local = try await post(agent, AIModelAPI.models, ["name": .string(" "), "url": .string("http://127.0.0.1:8317/v1"), "model": .string("auto")])
        let second = try #require(local.body["models"].array?.last)
        #expect(second["name"].string == "auto")
        #expect(second["has_key"] == .bool(false))

        // 改：名称、模型名换掉，密钥留空不动
        let edited = try await post(agent, AIModelAPI.edit, ["id": .string(id), "name": .string("Gemini 快"), "url": .string("https://openrouter.ai/api/v1"),
                                                             "model": .string("google/gemini-2.5-flash")])
        #expect(edited.status == 200)
        #expect(edited.body["models"].array?.first?["name"].string == "Gemini 快")
        #expect(secrets.all[id] == "sk-or-secret-1234")
        // 换一把密钥
        _ = try await post(agent, AIModelAPI.edit, ["id": .string(id), "name": .string("Gemini 快"), "url": .string("https://openrouter.ai/api/v1"),
                                                    "model": .string("google/gemini-2.5-flash"), "key": .string("sk-or-new-5678")])
        #expect(secrets.all[id] == "sk-or-new-5678")

        // 复制一份：密钥跟着抄过去
        let copied = try await post(agent, AIModelAPI.models, ["name": .string("Gemini 快 副本"), "url": .string("https://openrouter.ai/api/v1"),
                                                              "model": .string("google/gemini-2.5-flash"), "key_from": .string(id)])
        let copy = try #require(copied.body["models"].array?.last?["id"].string)
        #expect(copy != id)
        #expect(secrets.all[copy] == "sk-or-new-5678")

        // 删本机那个：名单里没了，密钥簿里本来就没有它的
        let localID = try #require(second["id"].string)
        let removed = try await post(agent, AIModelAPI.remove, ["id": .string(localID)])
        #expect(removed.body["models"].array?.map { $0["name"].string } == ["Gemini 快", "Gemini 快 副本"])

        // 防：只记在内存里，重开后台又空了
        agent.stop(keepLibrary: true)
        let again = try await TestAgent.start(library: agent.library, secrets: secrets)
        defer { again.stop() }
        let listed = try await again.get(AIModelAPI.models)
        #expect(listed.body["models"].array?.map { $0["name"].string } == ["Gemini 快", "Gemini 快 副本"])
        #expect(listed.body["models"].array?.map { $0["has_key"] } == [.bool(true), .bool(true)])
        #expect(listed.body["models"].array?.first?["model"].string == "google/gemini-2.5-flash")

        // 防：密钥写进了核心库、内容文件或者别的什么地方（备份会把资料库整个带走）
        for file in try Self.files(in: again.library) {
            let bytes = try Data(contentsOf: file)
            for key in ["sk-or-secret-1234", "sk-or-new-5678"] {
                #expect(bytes.firstRange(of: Data(key.utf8)) == nil, "资料库的 \(file.lastPathComponent) 里有密钥")
            }
        }
    }

    @Test("功能分配：外文翻译用哪个；删了那个模型，外文翻译空出来；分给不在的模型、不认识的功能都拒收") func assignsFeatures() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let added = try await post(agent, AIModelAPI.models, ["url": .string("https://api.anthropic.com/v1"), "model": .string("claude-opus-5-5")])
        let id = try #require(added.body["models"].array?.first?["id"].string)
        #expect(added.body["uses"] == .object(["readPictures": .string("mac")]))

        let used = try await post(agent, AIModelAPI.use, ["feature": .string("translate"), "model": .string(id)])
        #expect(used.status == 200)
        #expect(used.body["uses"] == .object(["translate": .string(id), "readPictures": .string("mac")]))
        let picked = try #require(try await agent.agent.ai.asker(for: .translate) as? OnlineAsker)
        #expect(picked.model == "claude-opus-5-5" && picked.url == "https://api.anthropic.com/v1")

        let unknown = try await post(agent, AIModelAPI.use, ["feature": .string("summarize"), "model": .string(id)])
        #expect(unknown.status == 400)
        #expect(unknown.body["error"].string == "不认识的功能：summarize")
        let missing = try await post(agent, AIModelAPI.use, ["feature": .string("translate"), "model": .string("m00000000")])
        #expect(missing.status == 404)

        // 先不用
        let cleared = try await post(agent, AIModelAPI.use, ["feature": .string("translate"), "model": .null])
        #expect(cleared.body["uses"] == .object(["readPictures": .string("mac")]))
        _ = try await post(agent, AIModelAPI.use, ["feature": .string("translate"), "model": .string(id)])
        let removed = try await post(agent, AIModelAPI.remove, ["id": .string(id)])
        #expect(removed.body["uses"] == .object(["readPictures": .string("mac")]))
        #expect(try await agent.agent.ai.asker(for: .translate) == nil)
    }

    @Test("测试：对着假 AI 服务，通的回多快；不通的说清原因（密钥、模型名、连不上、地址、不是 OpenAI 格式）") func testsModels() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let ai = try FakeAIServer.start()
        defer { ai.stop() }
        func test(_ fields: [String: JSONValue]) async throws -> JSONValue {
            let reply = try await post(agent, AIModelAPI.test, fields)
            #expect(reply.status == 200)
            return reply.body
        }
        let good = try await test(["url": .string(ai.base), "model": .string(FakeAIServer.model), "key": .string(FakeAIServer.key)])
        #expect(good["ok"] == .bool(true))
        #expect(good["message"].string == "")
        switch good["seconds"] {
        case .double(let seconds): #expect(seconds >= 0)
        case .int(let seconds): #expect(seconds >= 0)
        default: Issue.record("seconds 要是个数：\(good)")
        }
        // 问的是 OpenAI 通用格式：/v1 后面补上 /chat/completions，密钥放在 Bearer 里
        #expect(ai.asked.last?.authorization == "Bearer \(FakeAIServer.key)")
        #expect(ai.asked.last?.model == FakeAIServer.model)

        let wrongKey = try await test(["url": .string(ai.base), "model": .string(FakeAIServer.model), "key": .string("sk-wrong")])
        #expect(wrongKey["ok"] == .bool(false))
        #expect(wrongKey["message"].string == "密钥无效（401）。接口返回：Incorrect API key provided")
        let wrongModel = try await test(["url": .string(ai.base), "model": .string("gpt-9"), "key": .string(FakeAIServer.key)])
        #expect(wrongModel["message"].string == "接口地址或模型名有误（404）。接口返回：The model `gpt-9` does not exist")
        let broken = try await test(["url": .string("http://127.0.0.1:\(ai.port)/broken/v1"), "model": .string(FakeAIServer.model)])
        #expect(broken["message"].string == "接口返回的内容不是 OpenAI 兼容格式（缺少 choices），接口地址通常以 /v1 结尾")
        let notURL = try await test(["url": .string("openrouter.ai/api/v1"), "model": .string(FakeAIServer.model)])
        #expect(notURL["message"].string == "接口地址应以 http:// 或 https:// 开头，例如 https://openrouter.ai/api/v1")
        let noModel = try await test(["url": .string(ai.base), "model": .string("  ")])
        #expect(noModel["message"].string == "请填写模型名，例如 google/gemini-2.5-flash-lite")
        // 那边没开着：借一个刚用过、已经关掉的端口
        let closed = try FakeAIServer.start()
        let port = closed.port
        closed.stop()
        let down = try await test(["url": .string("http://127.0.0.1:\(port)/v1"), "model": .string(FakeAIServer.model)])
        #expect(down["message"].string == "无法连接 127.0.0.1，该服务可能未启动（本机模型需先打开）")

        // 编辑时密钥框留空：用存在钥匙串里的那把
        let added = try await post(agent, AIModelAPI.models, ["url": .string(ai.base), "model": .string(FakeAIServer.model), "key": .string(FakeAIServer.key)])
        let id = try #require(added.body["models"].array?.first?["id"].string)
        let stored = try await test(["url": .string(ai.base), "model": .string(FakeAIServer.model), "id": .string(id)])
        #expect(stored["ok"] == .bool(true))
        let typed = try await test(["url": .string(ai.base), "model": .string(FakeAIServer.model), "id": .string(id), "key": .string("sk-wrong")])
        #expect(typed["ok"] == .bool(false), "填了新密钥就试新的，不用存着的那把")
    }

    @Test("写错了不改，原话说清哪里不对；带 Origin 的（插件、网页）读不到也改不了") func rejectsBadInput() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let cases: KeyValuePairs<String, [String: JSONValue]> = [
            "请填写接口地址，例如 https://openrouter.ai/api/v1": ["url": .string(""), "model": .string("m")],
            "接口地址应以 http:// 或 https:// 开头，例如 https://openrouter.ai/api/v1": ["url": .string("ftp://example.com/v1"), "model": .string("m")],
            "请填写模型名，例如 google/gemini-2.5-flash-lite": ["url": .string("https://example.com/v1"), "model": .string("")],
            "密钥不能包含换行": ["url": .string("https://example.com/v1"), "model": .string("m"), "key": .string("sk-a\nsk-b")],
            "名称最多 40 个字": ["name": .string(String(repeating: "长", count: 41)), "url": .string("https://example.com/v1"), "model": .string("m")],
            "不认识的一项：api_key": ["url": .string("https://example.com/v1"), "model": .string("m"), "api_key": .string("x")],
            "url 要写成文字": ["model": .string("m")],
            "key 要写成文字，或者不写": ["url": .string("https://example.com/v1"), "model": .string("m"), "key": .int(3)],
        ]
        for (message, body) in cases {
            let reply = try await post(agent, AIModelAPI.models, body)
            #expect(reply.status == 400, "\(message)")
            #expect(reply.body["error"].string == message)
        }
        let edit = try await post(agent, AIModelAPI.edit, ["id": .string("m00000000"), "url": .string("https://example.com/v1"), "model": .string("m")])
        #expect(edit.status == 404)
        #expect(try await agent.get(AIModelAPI.models).body["models"] == .array([]))

        let fromPage = try await agent.get(AIModelAPI.models, origin: "https://x.com")
        #expect(fromPage.status == 403)
        let fromPlugin = try await agent.post(AIModelAPI.models, .object(["url": .string("https://example.com/v1"), "model": .string("m")]))
        #expect(fromPlugin.status == 403)
        let wrongMethod = try await agent.send("GET", AIModelAPI.test, origin: nil)
        #expect(wrongMethod.status == 405)
    }

    @Test("网页发的那几条（样例）照顺序发给一个空的后台都成") func samples() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Samples/WindowMessages.json")
        let samples = try JSONValue.parse(Data(contentsOf: file))["webToShell"]
        var id = "m1a2b3c4d"
        for name in ["requestAIModels", "addAIModel", "copyAIModel", "editAIModel", "useAIModel", "testAIModel", "removeAIModel"] {
            let sample = samples[name]
            let method = try #require(sample["method"].string, "样例里没有 \(name)")
            let body = (sample["body"].string ?? "").replacingOccurrences(of: "m1a2b3c4d", with: id)
            let reply = try await agent.send(method, try #require(sample["path"].string), body: Data(body.utf8), origin: nil)
            // 防：网页改了正文的写法（字段名、类型），后台不认，模型一直加不上
            #expect(reply.status == 200, "\(name)：\(reply.body)")
            if name == "addAIModel" { id = try #require(reply.body["models"].array?.first?["id"].string) }
        }
        #expect(try await agent.get(AIModelAPI.models).body["models"].array?.map { $0["name"].string } == ["Gemini 轻量 副本"])
    }

    @Test("换登录凭证时加密连接偶尔握不上手的自己再连，连着三回才算不通，那也只是暂时的；别的错不重来（凭证只能用一回）") func connects() async throws {
        func tries(_ codes: URLError.Code...) async -> (got: String?, times: Int) {
            var times = 0
            let got = try? await ChatGPTTokens.connecting(again: [.zero, .zero]) {
                times += 1
                guard times > codes.count else { throw URLError(codes[times - 1]) }
                return "好"
            }
            return (got, times)
        }
        #expect(await tries(.secureConnectionFailed, .secureConnectionFailed) == ("好", 3), "防：偶尔一回没连上就被退出登录")
        #expect(await tries(.secureConnectionFailed, .secureConnectionFailed, .secureConnectionFailed) == (nil, 3))
        #expect(await tries(.timedOut) == (nil, 1), "防：可能已经换过的凭证又交一遍")
        #expect(AIClient.offline.contains(.secureConnectionFailed) && !AIClient.offline.contains(.serverCertificateUntrusted))
    }

    @Test("接口地址：写到 /v1 为止、末尾多个 /、写到 /chat/completions 都问同一处；不是 http、https 的不认") func endpoints() {
        #expect(AIClient.endpoint("https://openrouter.ai/api/v1")?.absoluteString == "https://openrouter.ai/api/v1/chat/completions")
        #expect(AIClient.endpoint(" https://openrouter.ai/api/v1/ ")?.absoluteString == "https://openrouter.ai/api/v1/chat/completions")
        #expect(AIClient.endpoint("https://api.example.com/v1/chat/completions")?.absoluteString == "https://api.example.com/v1/chat/completions")
        #expect(AIClient.endpoint("http://127.0.0.1:8317/v1")?.absoluteString == "http://127.0.0.1:8317/v1/chat/completions")
        #expect(AIClient.endpoint("openrouter.ai/api/v1") == nil)
        #expect(AIClient.endpoint("ftp://example.com/v1") == nil)
        #expect(AIClient.endpoint("") == nil)
    }

    // 窗口用的接口不带 Origin
    private func post(_ agent: TestAgent, _ path: String, _ body: [String: JSONValue]) async throws -> TestAgent.Reply {
        try await agent.post(path, .object(body), origin: nil)
    }

    private static func files(in folder: URL) throws -> [URL] {
        let walker = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey])
        return (walker?.allObjects as? [URL] ?? []).filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true }
    }
}
