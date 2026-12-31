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
        let patience = long || Self.slow(effort) ? Patience.long : .flowing
        switch await again(AskAgain.door(endpoint.host, Self.bearer(key).values.first, model), { await listen(request, patience: patience, heard) }) {
        case .failure(let failure): return .failure(Self.refusedEffort(failure, effort))
        case .success(let text?): return .success(text)
        case .success(nil): break
        }
        let whole = long ? await ask(url: url, model: model, key: key, messages: messages, long: true, effort: effort).map(\.text)
            : await chat(url: url, model: model, key: key, messages: messages, effort: effort)
        if case .success(let text) = whole { heard(text) }
        return whole
    }

    /// 整段话；nil 是这个接口不能边写边回。字已经出来了的断在半路，不当场再问：听着的那头已经收下前半截
    private func listen(_ request: URLRequest, patience: Patience, _ heard: Heard) async -> Result<String?, Failure> {
        let host = request.url?.host ?? ""
        var text = ""
        func broke(_ failure: Failure) -> Result<String?, Failure> {
            var failure = failure
            if !text.isEmpty { failure.later = true }
            return .failure(failure)
        }
        do {
            let (bytes, response) = try await sessions[patience]!.bytes(for: request)
            let http = response as? HTTPURLResponse
            guard http?.statusCode == 200, http?.value(forHTTPHeaderField: "Content-Type")?.contains("event-stream") == true else {
                var data = Data()
                for try await byte in bytes { data.append(byte) }
                return Self.settled(http, data, heard)
            }
            for try await line in bytes.lines {
                switch Self.chunk(line) {
                case .text(let piece):
                    text += piece
                    heard(piece)
                case .failed(let failure): return broke(failure)
                case .end: return .success(text.isEmpty ? nil : text)
                case nil: continue
                }
            }
            return .success(text.isEmpty ? nil : text)
        } catch let error as URLError {
            return broke(Self.broken(error, host: host, waited: patience.plain))
        } catch {
            return .failure(Failure(message: error.localizedDescription))
        }
    }

    /// 没连上、断在半路的过一会儿就好。等满了一个字没来的，也可能是这一段它答不出来：写明说不准，排着队的活先换一件试（AutoTranslator）
    static func broken(_ error: URLError, host: String, waited: String) -> Failure {
        Failure(message: reason(error, host: host, waited: waited), temporary: offline.contains(error.code) ? .offline : nil,
                reach: error.code == .timedOut ? .unsure : .everything, later: error.code == .timedOut)
    }

    /// 没有一行行来的：不是 200 的说原因；一次回完的照平常读
    private static func settled(_ response: HTTPURLResponse?, _ data: Data, _ heard: Heard) -> Result<String?, Failure> {
        guard response?.statusCode == 200 else {
            let failure = refused(response, data)
            return [400, 422].contains(response?.statusCode) && failure.message.lowercased().contains("stream") ? .success(nil) : .failure(failure)
        }
        return reply(try? JSONValue.parse(data), long: false).map { whole in
            heard(whole.text)
            return whole.text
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
        if event["error"]["message"].string ?? event["error"].string != nil { return .failed(broke(event["error"], event)) }
        guard let piece = event["choices"].array?.first?["delta"]["content"].string, !piece.isEmpty else { return nil }
        return .text(piece)
    }
}
