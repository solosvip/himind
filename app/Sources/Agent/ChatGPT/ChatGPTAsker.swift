import Foundation
import Shared

// 用 ChatGPT 订阅问一句（docs/adr/0017，OpenAI 说明 models-and-inference、preview-limitations）：POST <api>/responses，
// 凭证放 Authorization: Bearer；store 关、stream 开（这条路的规定），系统提示放 instructions（这条路不收 role 是 system 的那种），
// 别的照顺序放 input；temperature、max_output_tokens 这些都不带。回话一段段来（response.output_text.delta），到 response.completed 才算回完。
// 接口说凭证不对（401）先当它到期了、续一次再问；还是 401 就是登录失效了（用户在 ChatGPT 里断开了 himind），删掉登录、说清楚。
struct ChatGPTAsker: AIAsker {
    let account: ChatGPTAccount
    /// 功能分配里选的模型；nil 用这个账号的默认（OpenAI 列的第一个）
    let model: String?
    /// 功能分配里选的思考深度（本机 AI 工具第 12 张）；nil 不带，照模型自己的默认
    var effort: AIModelAPI.Effort?

    var name: String { model.map { "ChatGPT（\($0)）" } ?? "ChatGPT" }

    func ask(_ messages: [AIClient.Message]) async -> Result<String, AIClient.Failure> { await ask(messages, heard: { _ in }) }

    func ask(_ messages: [AIClient.Message], heard: @escaping AIClient.Heard) async -> Result<String, AIClient.Failure> {
        var retried = false
        while true {
            let token: String
            switch await account.accessToken() {
            case .success(let got): token = got
            case .failure(let failure): return .failure(.init(message: failure.message))
            }
            var chosen = model
            if chosen == nil { chosen = await account.defaultModel() }
            guard let chosen else { return .failure(.init(message: "没读到这个 ChatGPT 账号能用的模型，请到设置「模型」里看看登录")) }
            let outcome = await account.again(AskAgain.door("chatgpt", chosen)) {
                switch await Self.stream(session: account.session, endpoints: account.endpoints, token: token, model: chosen, effort: effort,
                                         messages: messages, heard: heard) {
                case .failed(let failure): Result<Outcome, AIClient.Failure>.failure(failure)
                case let other: .success(other)
                }
            }
            switch outcome {
            case .failure(let failure), .success(.failed(let failure)): return .failure(AIClient.refusedEffort(failure, effort))
            case .success(.reply(let text)): return .success(text)
            case .success(.unauthorized) where !retried:
                retried = true
                await account.expire()
            case .success(.unauthorized):
                await account.revoke()
                return .failure(.init(message: ChatGPTAccount.revoked))
            }
        }
    }

    enum Outcome: Equatable {
        case reply(String)
        case failed(AIClient.Failure)
        case unauthorized

        /// 登录、模型不对，换一件事问也一样；别的写 reach
        static func failed(_ message: String, _ reach: AIClient.Failure.Reach = .everything) -> Outcome { .failed(.init(message: message, reach: reach)) }
        /// 额度用完、太频繁、服务出错：等一等就好
        static func busy(_ message: String, _ kind: AIClient.Failure.Temporary = .busy, wait: Double? = nil, later: Bool = false) -> Outcome {
            .failed(.init(message: message, temporary: kind, wait: wait, later: later))
        }
    }

    /// 发一回、读完一回
    static func stream(session: URLSession, endpoints: ChatGPTEndpoints, token: String, model: String, effort: AIModelAPI.Effort? = nil,
                       messages: [AIClient.Message], heard: AIClient.Heard = { _ in }) async -> Outcome {
        guard let url = endpoints.api("/responses") else { return .failed("ChatGPT 接口的地址不对") }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.httpBody = try? body(model: model, effort: effort, messages: messages).encoded()
        let host = url.host ?? endpoints.api
        var text = ""
        // 字已经出来了的断在半路，不当场再问：听着的那头已经收下前半截
        func broke(_ outcome: Outcome) -> Outcome {
            guard !text.isEmpty, case .failed(var failure) = outcome else { return outcome }
            failure.later = true
            return .failed(failure)
        }
        do {
            let (bytes, response) = try await session.bytes(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard status == 200 else {
                var data = Data()
                for try await byte in bytes {
                    data.append(byte)
                    if data.count >= 4096 { break }
                }
                return refused(status: status, reply: try? JSONValue.parse(data), data: data, model: model, response: response as? HTTPURLResponse)
            }
            for try await line in bytes.lines {
                guard line.hasPrefix("data:") else { continue }
                let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                if payload == "[DONE]" { break }
                guard let event = try? JSONValue.parse(Data(payload.utf8)) else { continue }
                switch event["type"].string {
                case "response.output_text.delta":
                    let piece = event["delta"].string ?? ""
                    text += piece
                    heard(piece)
                case "response.completed": return text.isEmpty ? .failed("ChatGPT 没回内容", .unsure) : .reply(text)
                case "response.failed":
                    let error = event["response"]["error"]
                    return broke(said(code: error["code"].string, message: error["message"].string, model: model))
                case "response.incomplete":
                    let reason = event["response"]["incomplete_details"]["reason"].string ?? "没说原因"
                    return .failed("ChatGPT 的回话没写完（\(reason)）", reason == "max_output_tokens" ? .shorter : .thisOne)
                case "error":
                    return broke(said(code: event["code"].string ?? event["error"]["code"].string,
                                      message: event["message"].string ?? event["error"]["message"].string, model: model))
                default: continue
                }
            }
            return broke(.busy("ChatGPT 的回话断在半路，请重试", .offline))
        } catch let error as URLError {
            let why = AIClient.reason(error, host: host)
            guard AIClient.offline.contains(error.code) else { return .failed(why) }
            return broke(.busy(why, .offline, later: error.code == .timedOut))
        } catch {
            return .failed("问 ChatGPT 没成：\(error.localizedDescription)", .unsure)
        }
    }

    /// 问的那一段：system 的几句并成 instructions，别的照顺序放 input
    static func body(model: String, effort: AIModelAPI.Effort? = nil, messages: [AIClient.Message]) -> JSONValue {
        let system = messages.filter { $0.role == "system" }.map(\.content).joined(separator: "\n\n")
        var fields: [String: JSONValue] = [
            "model": .string(model),
            "input": .array(messages.filter { $0.role != "system" }.map { .object(["role": .string($0.role), "content": content($0)]) }),
            "store": .bool(false),
            "stream": .bool(true),
        ]
        if let effort { fields["reasoning"] = .object(["effort": .string(effort.rawValue)]) }
        if !system.isEmpty { fields["instructions"] = .string(system) }
        return .object(fields)
    }

    private static func content(_ message: AIClient.Message) -> JSONValue {
        guard !message.pictures.isEmpty else { return .string(message.content) }
        return .array([.object(["type": .string("input_text"), "text": .string(message.content)])]
            + message.pictures.map { .object(["type": .string("input_image"), "image_url": .string($0.inline)]) })
    }

    /// 接口没收（不是 200）：照状态码和它说的话讲成人话
    static func refused(status: Int, reply: JSONValue?, data: Data, model: String, response: HTTPURLResponse? = nil) -> Outcome {
        if status == 401 { return .unauthorized }
        let code = reply?["error"]["code"].string
        // 回的是 JSON 但没写原因的，不把那段 JSON 原样摆给用户看
        let words = reply == nil ? AIClient.said(nil, data) : AIClient.said(reply, Data())
        let tail = words.isEmpty ? "" : "：\(words)"
        if status == 404 || code == "model_not_found" { return .failed("ChatGPT 里没有所选模型「\(model)」\(tail)") }
        return switch status {
        case 403: .failed("这个 ChatGPT 账号不能给 himind 用订阅额度（403）\(tail)")
        case 429: .busy("ChatGPT 订阅的额度用完了，或者问得太频繁（429）\(tail)", wait: RetryAfter.seconds(response, reply, body: data), later: isUsedUp(code))
        case 400, 413, 422: .failed("ChatGPT 的接口不收这一问（\(status)）\(tail)", AIClient.reach(status: status, said: words))
        case 500...599: .busy("ChatGPT 的接口出错（\(status)），请稍后重试\(tail)", .server)
        default: .failed("ChatGPT 的接口回了错（\(status)）\(tail)")
        }
    }

    /// 订阅的额度用完了：几秒几秒再问没用
    private static func isUsedUp(_ code: String?) -> Bool { code == "insufficient_quota" || code == "usage_limit_reached" }

    /// 回到一半出的错
    static func said(code: String?, message: String?, model: String) -> Outcome {
        let tail = message.map { "：\($0)" } ?? ""
        return switch code {
        case "model_not_found": .failed("ChatGPT 里没有所选模型「\(model)」\(tail)")
        case "rate_limit_exceeded", "insufficient_quota", "usage_limit_reached":
            .busy("ChatGPT 订阅的额度用完了，或者问得太频繁\(tail)", wait: message.flatMap(RetryAfter.inWords), later: isUsedUp(code))
        case "server_error": .busy("ChatGPT 没回成（server_error）\(tail)", .server)
        case let code?: .failed("ChatGPT 没回成（\(code)）\(tail)", code.contains("context_length") ? .shorter : .unsure)
        case nil: .failed("ChatGPT 没回成\(tail)", .unsure)
        }
    }
}
