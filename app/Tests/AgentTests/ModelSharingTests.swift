import Foundation
import Shared
import Testing
@testable import Agent

// 共享给本机其他程序（docs/adr/0018，本地模型共享第 02 张，规格 .scratch/本地模型共享/spec.md）：
// 设置里打开、给程序添钥匙（本地接口，窗口转过来的）；别的程序照 OpenAI 的写法往共享端口要模型列表、算向量。
// 向量模型是假下载源下的（FakeModelServer，模型名 Tiny-Embedding、4 维），向量服务是假的（工具/全链路检查/假向量服务.py：一个字算一个 token）。
@Suite struct ModelSharingTests {
    typealias Ready = SemanticSearchTests.Ready
    static let model = "Tiny-Embedding"

    @Test("钥匙和开关：默认关着回「没打开共享」；没带、带错、删掉的钥匙回 401；添程序回钥匙，再复制拿到同一把；窗口以外的不许改")
    func keysAndSwitch() async throws {
        let ready = try await Ready.start()
        defer { ready.stop() }
        let agent = ready.agent
        let fresh = try await agent.sharingState()
        #expect(!fresh.on && fresh.programs.isEmpty, "默认关、一个程序都没有")
        #expect(fresh.address == "http://127.0.0.1:\(try agent.sharingPort)/v1" && fresh.error == nil)
        #expect(fresh.models == [.init(name: Self.model, kind: .embedding)], "下好、开着的向量模型，写明是算向量的")

        let added: ModelSharingAPI.State = try TestAgent.decoded(try await agent.changeSharing(.init(add: " 记忆系统 ")))
        let key = try #require(added.added)
        #expect(key.key.hasPrefix(ModelSharing.keyPrefix) && key.key.count > 40)
        #expect(added.programs.map(\.name) == ["记忆系统"] && added.programs.first?.lastUsed == nil)
        let off = try await agent.outside("GET", "/v1/models", key: key.key)
        #expect(off.status == 403 && off.body["error"]["code"].string == "sharing_off", "关着：\(off.body)")

        _ = try await agent.changeSharing(.init(on: true))
        #expect(try await agent.outside("GET", "/v1/models", key: key.key).status == 200)
        for wrong in [nil, "hm-wrong", key.key + "x"] {
            let refused = try await agent.outside("GET", "/v1/models", key: wrong)
            #expect(refused.status == 401 && refused.body["error"]["code"].string == "invalid_api_key", "\(wrong ?? "没带")：\(refused.body)")
        }

        let asked = try JSONEncoder().encode(ModelSharingAPI.KeyRequest(id: key.id))
        let again: ModelSharingAPI.Key = try TestAgent.decoded(try await agent.send("POST", ModelSharingAPI.key, body: asked, origin: nil))
        #expect(again == key, "再复制拿到同一把")
        #expect(try await agent.changeSharing(.init(add: "  ")).status == 400, "名字不能空")
        #expect(try await agent.changeSharing(.init(on: false, add: "两样")).status == 400, "一回只改一样")
        let fromPlugin = try await agent.send("POST", ModelSharingAPI.change, body: try JSONEncoder().encode(ModelSharingAPI.Change(add: "插件")))
        #expect(fromPlugin.status == 403, "防：插件、网页给自己添钥匙")

        let removed: ModelSharingAPI.State = try TestAgent.decoded(try await agent.changeSharing(.init(remove: key.id)))
        #expect(removed.programs.isEmpty)
        #expect(try await agent.outside("GET", "/v1/models", key: key.key).status == 401, "删掉马上用不了")
    }

    @Test("模型列表只列下好、开着的，带哪一类、版本、维数、最长多少；关掉、删掉以后不列，再叫它回 404 并说清楚")
    func modelList() async throws {
        let ready = try await Ready.start()
        defer { ready.stop() }
        let agent = ready.agent
        let key = try await agent.shareTo().key
        let list = try await agent.outside("GET", "/v1/models", key: key)
        #expect(list.body["object"].string == "list")
        let entry = try #require(list.body["data"].array?.first)
        #expect(list.body["data"].array?.count == 1)
        #expect(entry["id"].string == Self.model && entry["object"].string == "model" && entry["owned_by"].string == "himind")
        #expect(entry["kind"].string == "embedding" && entry["dimensions"].int == 4 && entry["max_input_tokens"].int == Int64(SemanticSources.maxTokens))
        let version = try #require(entry["version"].string)
        #expect(version.hasSuffix("-r\(SemanticSources.revision)") && version.count > 10, "\(version)")
        let single = try await agent.outside("GET", "/v1/models/\(Self.model)", key: key)
        #expect(single.body["version"].string == version, "单看一个，版本一样")

        let unknown = try await agent.outside("POST", "/v1/embeddings", json: Self.ask(["你好"], model: "gpt-4o"), key: key)
        #expect(unknown.status == 404 && unknown.body["error"]["code"].string == "model_not_found", "\(unknown.body)")
        #expect(unknown.body["error"]["message"].string?.contains(Self.model) == true, "说现在能用哪些")

        _ = try await agent.act(.off)
        #expect(try await agent.outside("GET", "/v1/models", key: key).body["data"].array?.isEmpty == true, "关掉不列")
        let off = try await agent.outside("POST", "/v1/embeddings", json: Self.ask(["你好"]), key: key)
        #expect(off.status == 404 && off.body["error"]["code"].string == "model_off", "\(off.body)")
        #expect(off.body["error"]["message"].string?.contains("关着") == true)

        _ = try await agent.act(.delete)
        _ = try await agent.semanticUntil { $0.state == .none }
        let gone = try await agent.outside("POST", "/v1/embeddings", json: Self.ask(["你好"]), key: key)
        #expect(gone.status == 404 && gone.body["error"]["code"].string == "model_not_downloaded", "\(gone.body)")
    }

    @Test("算向量照 OpenAI 的样子回；float 和 base64 拿回的数一样；同样的字和检索说明，交给向量服务的、算出来的和 himind 按意思搜的一样；用一回记一笔")
    func embeddings() async throws {
        let ready = try await Ready.start()
        defer { ready.stop() }
        let agent = ready.agent
        let key = try await agent.shareTo().key
        let instruction = SemanticSearch.instruction
        let floats = try await agent.outside("POST", "/v1/embeddings", json: Self.ask(["记得那篇讲记忆的", "画画"], instruction: instruction), key: key)
        #expect(floats.status == 200 && floats.body["object"].string == "list" && floats.body["model"].string == Self.model, "\(floats.body)")
        let items = try #require(floats.body["data"].array)
        #expect(items.map { $0["index"].int } == [0, 1] && items.allSatisfy { $0["object"].string == "embedding" })
        #expect(floats.body["usage"]["prompt_tokens"].int == 10 && floats.body["usage"]["total_tokens"].int == 10, "假服务一个字一个 token：\(floats.body)")
        #expect(floats.body["version"].string?.hasSuffix("-r\(SemanticSources.revision)") == true)
        let first = try #require(items.first?["embedding"].array).map(Self.number)
        #expect(first.count == 4)

        let encoded = try await agent.outside("POST", "/v1/embeddings", json: Self.ask(["记得那篇讲记忆的"], instruction: instruction, base64: true), key: key)
        let text = try #require(encoded.body["data"].array?.first?["embedding"].string)
        #expect(Self.floats(base64: text) == first, "base64 是小端 float32 拼起来的，和 float 那种一样")

        let before = try ready.embedCalls().count
        let himind = try await agent.agent.semantic.vectors(["记得那篇讲记忆的"], instruction: instruction, urgent: true)
        #expect(himind.first == first, "和 himind 按意思搜算出来的一样")
        let calls = try ready.embedCalls()
        #expect(calls.count == before + 1)
        #expect(calls.filter { $0 == calls.last }.count >= 2, "交给向量服务的一样（字和检索说明）：\(calls)")

        let one = try await agent.outside("POST", "/v1/embeddings", json: .object(["model": .string(Self.model), "input": .string("一段")]), key: key)
        #expect(try one.body["data"].array?.count == 1 && ready.embedCalls().last == .init(texts: ["一段"], instruction: nil), "一段字也收；不写说明不带")

        let program = try #require(try await agent.sharingState().programs.first)
        #expect(program.today == .init(requests: 3, texts: 4, seconds: 0) && program.lastUsed != nil, "用一回记一笔：\(program)")
    }

    @Test("排着、正在算的时候用户在 himind 里关掉了：回「在 himind 里关着」，不当成 himind 出错（防：别的程序以为 himind 坏了、一直重试）")
    func turnedOffWhileQueued() async throws {
        let ready = try await Ready.start()
        defer { ready.stop() }
        let agent = ready.agent
        let key = try await agent.shareTo().key
        let hold = ready.model.appending(path: "先别回.txt")
        FileManager.default.createFile(atPath: hold.path, contents: nil)
        defer { try? FileManager.default.removeItem(at: hold) }
        let before = try ready.embedCalls().count
        let computing = Task { try await agent.outside("POST", "/v1/embeddings", json: Self.ask(["正在算的"]), key: key) }
        try await LocalModelTests().until { try ready.embedCalls().count > before }
        let queued = Task { try await agent.outside("POST", "/v1/embeddings", json: Self.ask(["排着的"]), key: key) }
        try await LocalModelTests().until { await agent.agent.semantic.queued > 0 }
        _ = try await agent.act(.off)
        for reply in [try await computing.value, try await queued.value] {
            #expect(reply.status == 404 && reply.body["error"]["code"].string == "model_off", "\(reply.body)")
        }
        #expect(try ready.embedCalls().count == before + 1, "排着的没交给向量服务")
    }

    @Test("错照 OpenAI 的样子回、说清楚：太长的不截断、超过 64 段、token 编号、维数不对、没写模型、不是 JSON、没有的接口")
    func badRequests() async throws {
        let ready = try await Ready.start()
        defer { ready.stop() }
        let agent = ready.agent
        let key = try await agent.shareTo().key
        let long = String(repeating: "长", count: SemanticSources.maxTokens + 1)
        let tooLong = try await agent.outside("POST", "/v1/embeddings", json: Self.ask(["短的", long]), key: key)
        #expect(tooLong.status == 400 && tooLong.body["error"]["code"].string == "context_length_exceeded", "\(tooLong.body)")
        #expect(tooLong.body["error"]["message"].string?.contains("第 1 段") == true)
        #expect(tooLong.body["error"]["type"].string == "invalid_request_error")

        let cases: [(JSONValue, String)] = [
            (Self.ask(Array(repeating: "多", count: EmbeddingsRoute.maxInputs + 1)), "最多交 64 段"),
            (.object(["model": .string(Self.model), "input": .array([.array([.int(1), .int(2)])])]), "token 编号"),
            (.object(["model": .string(Self.model), "input": .array([.int(1)])]), "token 编号"),
            (Self.ask(["你好"], dimensions: 8), "4 维"),
            (.object(["input": .string("你好")]), "要写 model"),
            (Self.ask([]), "空的"),
            (Self.ask(["  "]), "第 0 段是空的"),
            (.object(["model": .string(Self.model), "input": .string("x"), "encoding_format": .string("int8")]), "float 或 base64"),
            (.string("不是对象"), "正文要是 JSON"),
        ]
        for (body, says) in cases {
            let reply = try await agent.outside("POST", "/v1/embeddings", json: body, key: key)
            #expect(reply.status == 400 && reply.body["error"]["message"].string?.contains(says) == true, "\(says)：\(reply.body)")
        }
        #expect(try await agent.outside("POST", "/v1/embeddings", json: Self.ask(["你好"], dimensions: 4), key: key).status == 200, "写对维数照常")
        let unknown = try await agent.outside("POST", "/v1/chat/completions", json: Self.ask(["你好"]), key: key)
        #expect(unknown.status == 404 && unknown.body["error"]["code"].string == "unknown_url")
    }

    @Test("共享端口被别的程序占着：后台照常开，设置里说为什么（防：一个端口冲突让 himind 整个起不来）")
    func portTaken() async throws {
        let first = try await TestAgent.start()
        defer { first.stop() }
        let second = try await TestAgent.start(sharingPort: try first.sharingPort)
        defer { second.stop() }
        #expect(second.agent.sharingServer == nil)
        let state = try await second.sharingState()
        #expect(state.error?.contains("占着") == true, "\(state)")
        #expect(try await second.get(SettingsAPI.settings).status == 200, "后台照常")
    }

    // MARK: 小工具

    static func ask(_ input: [String], model: String = model, instruction: String? = nil, base64: Bool = false, dimensions: Int? = nil) -> JSONValue {
        var body: [String: JSONValue] = ["model": .string(model), "input": .array(input.map(JSONValue.string))]
        if let instruction { body["instruction"] = .string(instruction) }
        if base64 { body["encoding_format"] = .string("base64") }
        if let dimensions { body["dimensions"] = .int(Int64(dimensions)) }
        return .object(body)
    }

    static func number(_ value: JSONValue) -> Float {
        switch value {
        case .double(let number): Float(number)
        case .int(let number): Float(number)
        default: .nan
        }
    }

    static func floats(base64 text: String) -> [Float] {
        guard let data = Data(base64Encoded: text) else { return [] }
        return stride(from: 0, to: data.count, by: 4).map { start in
            Float(bitPattern: data[start..<start + 4].enumerated().reduce(UInt32(0)) { $0 | UInt32($1.element) << (8 * $1.offset) })
        }
    }
}
