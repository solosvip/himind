import Foundation
import Shared
@testable import Agent

// 设置「本地模型」那一页的接口（LocalModelAPI）：看一个模型现在怎样、对它做一件事、等到它变成想要的样子。不写 key 是语义搜索。
extension TestAgent {
    func model(_ key: LocalModelAPI.Key = .semantic) async throws -> LocalModelAPI.Model {
        let reply = try await get(LocalModelAPI.state)
        guard reply.status == 200 else { throw RawHTTP.Failure(description: "读本地模型回了 \(reply.status)：\(reply.body)") }
        let models = try WindowAPI.decoder.decode(LocalModelAPI.State.self, from: reply.data).models
        guard let found = models.first(where: { $0.key == key }) else { throw RawHTTP.Failure(description: "本地模型里没有 \(key)：\(models)") }
        return found
    }

    func semantic() async throws -> LocalModelAPI.Model {
        try await model(.semantic)
    }

    @discardableResult
    func act(_ action: LocalModelAPI.Action, _ key: LocalModelAPI.Key = .semantic) async throws -> LocalModelAPI.Model {
        let reply = try await send("POST", LocalModelAPI.model, body: Self.localBody(action, key), origin: nil)
        guard reply.status == 200 else { throw RawHTTP.Failure(description: "\(key) \(action) 回了 \(reply.status)：\(reply.body)") }
        let models = try WindowAPI.decoder.decode(LocalModelAPI.State.self, from: reply.data).models
        guard let found = models.first(where: { $0.key == key }) else { throw RawHTTP.Failure(description: "本地模型里没有 \(key)：\(models)") }
        return found
    }

    static func localBody(_ action: LocalModelAPI.Action, _ key: LocalModelAPI.Key = .semantic) -> Data {
        try! JSONEncoder().encode(LocalModelAPI.Request(key: key, action: action))
    }

    /// 隔一会儿看一回，等到条件成立
    func modelUntil(_ key: LocalModelAPI.Key, _ condition: (LocalModelAPI.Model) -> Bool) async throws -> LocalModelAPI.Model {
        var last = try await model(key)
        for _ in Patience() {
            guard !condition(last) else { break }
            try await Task.sleep(for: .milliseconds(50))
            last = try await model(key)
        }
        guard condition(last) else { throw RawHTTP.Failure(description: "\(Patience.ranOut)，\(key) 还是：\(last)") }
        return last
    }

    func semanticUntil(_ condition: (LocalModelAPI.Model) -> Bool) async throws -> LocalModelAPI.Model {
        try await modelUntil(.semantic, condition)
    }
}
