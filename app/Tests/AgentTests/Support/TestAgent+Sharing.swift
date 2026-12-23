import Foundation
import Shared
@testable import Agent

// 共享给本机其他程序（docs/adr/0018）的检查用：设置那一块经本地接口改（窗口转过来的，不带 Origin），
// 别的程序照 OpenAI 的写法往共享端口发（不带 Origin，带钥匙）。
extension TestAgent {
    /// 共享端口（检查里系统挑的空端口）
    var sharingPort: UInt16 {
        get throws {
            guard let server = agent.sharingServer else { throw RawHTTP.Failure(description: "共享的服务没开起来") }
            return server.port
        }
    }

    func sharingState() async throws -> ModelSharingAPI.State {
        try Self.decoded(try await get(ModelSharingAPI.state))
    }

    /// 改一样，回改完的；不成的回原样的回话给检查看
    func changeSharing(_ change: ModelSharingAPI.Change) async throws -> Reply {
        try await send("POST", ModelSharingAPI.change, body: try JSONEncoder().encode(change), origin: nil)
    }

    /// 打开共享、添一个程序，回它的钥匙
    func shareTo(_ name: String = "记忆系统") async throws -> ModelSharingAPI.Key {
        _ = try await changeSharing(.init(on: true))
        let state: ModelSharingAPI.State = try Self.decoded(try await changeSharing(.init(add: name)))
        guard let added = state.added else { throw RawHTTP.Failure(description: "添程序没回钥匙") }
        return added
    }

    /// 照别的程序那样往共享端口发；key 是 nil 时不带钥匙
    func outside(_ method: String, _ path: String, json: JSONValue? = nil, key: String?, origin: String? = nil, host: String = "127.0.0.1",
                 wait: Double = RawHTTP.patience) async throws -> Reply {
        try await outside(method, path, body: try json?.encoded() ?? Data(), type: "application/json", key: key, origin: origin, host: host, wait: wait)
    }

    /// 照 OpenAI 开发库那样交表单（multipart/form-data，转文字用）：fields 是几样字，file 是音频文件（带文件名）
    func outsideForm(_ path: String, fields: [(name: String, value: String)], file: (name: String, data: Data)?, key: String?) async throws -> Reply {
        let boundary = "himind-check-\(UUID().uuidString)"
        var body = Data()
        for field in fields {
            body += Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(field.name)\"\r\n\r\n\(field.value)\r\n".utf8)
        }
        if let file {
            body += Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(file.name)\"\r\n".utf8)
            body += Data("Content-Type: application/octet-stream\r\n\r\n".utf8) + file.data + Data("\r\n".utf8)
        }
        body += Data("--\(boundary)--\r\n".utf8)
        return try await outside("POST", path, body: body, type: "multipart/form-data; boundary=\(boundary)", key: key)
    }

    private func outside(_ method: String, _ path: String, body: Data, type: String, key: String?, origin: String? = nil, host: String = "127.0.0.1",
                         wait: Double = RawHTTP.patience) async throws -> Reply {
        var head = "\(method) \(path) HTTP/1.1\r\nHost: \(host)\r\nContent-Type: \(type)\r\n"
        if let key { head += "Authorization: Bearer \(key)\r\n" }
        if let origin { head += "Origin: \(origin)\r\n" }
        head += "Content-Length: \(body.count)\r\n\r\n"
        let raw = try await RawHTTP.exchange(port: try sharingPort, Data(head.utf8) + body, wait: wait)
        return try Self.reply(raw)
    }

    /// 回话照 Shared 的类型读；不是 200 的报出来
    static func decoded<T: Decodable>(_ reply: Reply) throws -> T {
        guard reply.status == 200 else { throw RawHTTP.Failure(description: "回了 \(reply.status)：\(String(decoding: reply.data, as: UTF8.self))") }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(T.self, from: reply.data)
    }
}
