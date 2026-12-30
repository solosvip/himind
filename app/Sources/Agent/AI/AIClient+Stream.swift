import Foundation
import Shared

// 问一句、边写边收（翻译一段段显示用）：同一个 /chat/completions，带 stream，回话一行行来（data: {"choices":[{"delta":{"content":…}}]}）。
// 接口不认 stream 的不让它翻不成：不理这一项、照旧一次回完的，照一次回完的读；说不收 stream 的、开了头却一个字没给的，改回一次问完。
extension AIClient {
    /// 又来了一截字
    typealias Heard = @Sendable (String) -> Void

    /// 问一句，来一截叫一回 heard，回整段话。只要一直有字来就等着；断在半路回原因（已经来的 heard 都听到了）。
    /// long 是长活：想好几分钟才开口的也等
    func stream(url: String, model: String, key: String?, messages: [Message], effort: AIModelAPI.Effort? = nil,
                long: Bool = false, heard: @escaping Heard) async -> Result<String, Failure> {
        guard let endpoint = Self.endpoint(url) else { return .failure(Self.badAddress) }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        for (name, value) in Self.bearer(key) { request.setValue(value, forHTTPHeaderField: name) }
        request.httpBody = try? Self.body(model: model, messages: messages, effort: effort, host: endpoint.host, stream: true).encoded()
        switch await listen(request, patience: long || Self.slow(effort) ? .long : .flowing, heard) {
        case .whole(let text): return .success(text)
        case .failed(let failure): return .failure(Self.refusedEffort(failure, effort))
        case .refused: break
        }
        let whole = long ? await ask(url: url, model: model, key: key, messages: messages, long: true, effort: effort).map(\.text)
            : await chat(url: url, model: model, key: key, messages: messages, effort: effort)
        if case .success(let text) = whole { heard(text) }
        return whole
    }

    private enum Listened {
        case whole(String)
        case failed(Failure)
        /// 这个接口不能边写边回
        case refused
    }

    private func listen(_ request: URLRequest, patience: Patience, _ heard: Heard) async -> Listened {
        let host = request.url?.host ?? ""
        do {
            let (bytes, response) = try await Self.connecting { try await sessions[patience]!.bytes(for: request) }
            let http = response as? HTTPURLResponse
            guard http?.statusCode == 200, http?.value(forHTTPHeaderField: "Content-Type")?.contains("event-stream") == true else {
                var data = Data()
                for try await byte in bytes { data.append(byte) }
                return Self.settled(http, data, heard)
            }
            var text = ""
            for try await line in bytes.lines {
                switch Self.chunk(line) {
                case .text(let piece):
                    text += piece
                    heard(piece)
                case .failed(let failure): return .failed(failure)
                case .end: return text.isEmpty ? .refused : .whole(text)
                case nil: continue
                }
            }
            return text.isEmpty ? .refused : .whole(text)
        } catch let error as URLError {
            return .failed(Self.broken(error, host: host, waited: patience.plain))
        } catch {
            return .failed(Failure(message: error.localizedDescription))
        }
    }

    /// 没连上、断在半路的过一会儿就好。等满了一个字没来的，也可能是这一段它答不出来：写明说不准，排着队的活先换一件试（AutoTranslator）
    static func broken(_ error: URLError, host: String, waited: String) -> Failure {
        Failure(message: reason(error, host: host, waited: waited), temporary: offline.contains(error.code) ? .offline : nil,
                reach: error.code == .timedOut ? .unsure : .everything)
    }

    /// 没有一行行来的：不是 200 的说原因；一次回完的照平常读
    private static func settled(_ response: HTTPURLResponse?, _ data: Data, _ heard: Heard) -> Listened {
        guard response?.statusCode == 200 else {
            let failure = refused(response, data)
            return [400, 422].contains(response?.statusCode) && failure.message.lowercased().contains("stream") ? .refused : .failed(failure)
        }
        switch reply(try? JSONValue.parse(data), long: false) {
        case .failure(let failure): return .failed(failure)
        case .success(let whole):
            heard(whole.text)
            return .whole(whole.text)
        }
    }

    enum Chunk: Equatable {
        case text(String)
        case failed(Failure)
        case end
    }

    /// 回话里的一行：一截字、写完了、中途出错；别的（空行、注释、只报用了多少的）是 nil
    static func chunk(_ line: String) -> Chunk? {
        guard line.hasPrefix("data:") else { return nil }
        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
        if payload == "[DONE]" { return .end }
        guard let event = try? JSONValue.parse(Data(payload.utf8)) else { return nil }
        if let error = event["error"]["message"].string ?? event["error"].string {
            return .failed(Failure(message: "接口回到一半出错。接口返回：\(error)", brief: "所选模型的服务暂时出错", temporary: .server))
        }
        guard let piece = event["choices"].array?.first?["delta"]["content"].string, !piece.isEmpty else { return nil }
        return .text(piece)
    }
}
