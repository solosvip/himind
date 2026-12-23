import Foundation
import Shared

// 问 AI 模型一句话（第 1 段第 22 张工单）：OpenAI 通用格式，POST <接口地址>/chat/completions，密钥放在 Authorization: Bearer 里。
// OpenRouter、各家官方的 OpenAI 兼容接口、本机的模型（Freetoken 这类）都这么问。用 AI 的地方不直接用它，经问 AI 的入口（AIAsker）拿到网上模型（OnlineAsker）再问。
// 不通时把原因说成人话（连不上、密钥不对、模型名不对、额度用完……），后面接上接口自己说的那句。
// 检查里后台带 --offline 启动，只连得上本机（检查自己开的假 AI 服务）。
struct AIClient: Sendable {
    private let session: URLSession

    init(network: URLSessionConfiguration) {
        let configuration = network.copy() as? URLSessionConfiguration ?? network
        // 不一句一句往回送（stream 关着）：模型想得久，回话前一直没有字节，不能照下载图片那样 30 秒没动静就算断了
        configuration.timeoutIntervalForRequest = TimeInterval(AIModelAPI.timeoutSeconds)
        configuration.timeoutIntervalForResource = TimeInterval(AIModelAPI.timeoutSeconds * 2)
        session = URLSession(configuration: configuration)
    }

    struct Failure: Error, Equatable {
        /// 给设置里「测试」看的：原因加上接口自己说的那句
        let message: String
        /// 包装过的一句，不带接口的原话（找一遍那一块写这句，原话进日志；2026-12-15 用户：错误本体不给用户看）；nil 是 message 本来就是人话
        var brief: String?
        /// 暂时不通、过一会儿多半就好：太频繁或额度满了（429）、服务出错（5xx）、网断了或连不上
        var temporary: Temporary?
        /// 429 时接口说过几秒再试（RetryAfter）；没说是 nil
        var wait: Double?

        enum Temporary: String, Sendable {
            case busy, server, offline
        }

        /// 给用户看的那句
        var plain: String { brief ?? message }
    }

    struct Message: Sendable {
        var role: String
        var content: String
    }

    /// 接口地址写到 /v1 为止（各家文档里给的就是这个），也认写到 ending（问话是 /chat/completions，语音转文字的 OnlineSpeech 另给）的；
    /// 不是 http、https 的不认
    static func endpoint(_ url: String, ending: String = "/chat/completions") -> URL? {
        guard var parts = URLComponents(string: url.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = parts.scheme?.lowercased(), scheme == "http" || scheme == "https", parts.host?.isEmpty == false else { return nil }
        var path = parts.path
        while path.hasSuffix("/") { path.removeLast() }
        if !path.hasSuffix(ending) { path += ending }
        parts.path = path
        return parts.url
    }

    /// 问一句，回模型说的话
    func chat(url: String, model: String, key: String?, messages: [Message]) async -> Result<String, Failure> {
        guard let endpoint = Self.endpoint(url) else {
            return .failure(Failure(message: "接口地址应以 http:// 或 https:// 开头，例如 https://openrouter.ai/api/v1"))
        }
        let body: JSONValue = .object([
            "model": .string(model),
            "messages": .array(messages.map { .object(["role": .string($0.role), "content": .string($0.content)]) }),
            "stream": .bool(false),
        ])
        switch await post(endpoint, headers: Self.bearer(key), body: body) {
        case .failure(let failure): return .failure(failure)
        case .success(let reply):
            guard let first = reply?["choices"].array?.first else {
                return .failure(Failure(message: "接口返回的内容不是 OpenAI 兼容格式（缺少 choices），接口地址通常以 /v1 结尾"))
            }
            return .success(first["message"]["content"].string ?? "")
        }
    }

    /// 从 start 到现在几秒（测试写「连接正常 · 0.8 秒」）
    static func seconds(since start: ContinuousClock.Instant) -> Double {
        let took = ContinuousClock.now - start
        return Double(took.components.seconds) + Double(took.components.attoseconds) / 1e18
    }

    /// 密钥放在 Authorization 里的写法；没填密钥的不带
    static func bearer(_ key: String?) -> [String: String] {
        guard let key, !key.isEmpty else { return [:] }
        return ["Authorization": "Bearer \(key)"]
    }

    /// 把正文发过去、收回话（决策模型的 DecisionClient 也经它）：不是 200 的、连不上的原因说成人话；回的不是 JSON 是 nil
    func post(_ endpoint: URL, headers: [String: String], body: JSONValue) async -> Result<JSONValue?, Failure> {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        request.httpBody = try? body.encoded()
        let host = endpoint.host ?? endpoint.absoluteString
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            return .failure(Failure(message: Self.reason(error, host: host), temporary: Self.offline.contains(error.code) ? .offline : nil))
        } catch {
            return .failure(Failure(message: error.localizedDescription))
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let reply = try? JSONValue.parse(data)
        guard status == 200 else {
            let said = Self.said(reply, data)
            let temporary: Failure.Temporary? = status == 429 ? .busy : (500...599).contains(status) ? .server : nil
            let wait = status == 429 ? RetryAfter.seconds(response as? HTTPURLResponse, reply, body: data) : nil
            return .failure(Failure(message: Self.reason(status: status, said: said), brief: Self.brief(status: status), temporary: temporary, wait: wait))
        }
        return .success(reply)
    }

    // MARK: - 不通的原因

    static func reason(_ error: URLError, host: String) -> String {
        switch error.code {
        case .timedOut: "接口在 \(AIModelAPI.timeoutSeconds) 秒内没有响应，可能繁忙或地址有误"
        case .cannotFindHost, .dnsLookupFailed: "找不到 \(host)，请检查接口地址"
        case .cannotConnectToHost: "无法连接 \(host)，该服务可能未启动（本机模型需先打开）"
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed: "网络已断开，无法连接 \(host)"
        case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate, .serverCertificateNotYetValid,
             .serverCertificateHasUnknownRoot, .clientCertificateRejected:
            "无法与 \(host) 建立加密连接，请检查地址是否应以 http:// 开头"
        default: "无法连接 \(host)：\(error.localizedDescription)"
        }
    }

    /// 网断了、连不上、超时：过一会儿多半就好（找不到地址的多半是地址写错了，不算）
    static let offline: Set<URLError.Code> = [.timedOut, .notConnectedToInternet, .networkConnectionLost, .cannotConnectToHost, .dataNotAllowed]

    /// 包装过的一句，不带接口的原话、不带状态码
    static func brief(status: Int) -> String {
        switch status {
        case 401, 403: "所选模型的密钥不对或没有权限，请到设置的「模型」里检查"
        case 404: "所选模型的接口地址或模型名不对，请到设置的「模型」里检查"
        case 400, 422: "所选模型不接受这次的请求，请到设置的「模型」里检查模型名"
        case 402: "所选模型的账户余额不足"
        case 429: "所选模型的额度用完了"
        case 500...599: "所选模型的服务暂时出错"
        default: "所选模型返回了错误"
        }
    }

    static func reason(status: Int, said: String) -> String {
        let tail = said.isEmpty ? "" : "。接口返回：\(said)"
        return switch status {
        case 401, 403: "密钥无效或没有权限（\(status)）\(tail)"
        case 404: "接口地址或模型名有误（404）\(tail)"
        case 400, 422: "接口无法处理此请求（\(status)），请检查模型名\(tail)"
        case 402: "账户余额不足（402）\(tail)"
        case 429: "请求过于频繁或额度已用完（429）\(tail)"
        case 500...599: "接口服务出错（\(status)），请稍后重试\(tail)"
        default: "接口返回错误（\(status)）\(tail)"
        }
    }

    /// 接口自己说的那句：OpenAI 格式是 {"error": {"message": …}}，也有直接写 {"error": "…"}、{"message": …} 的；都不是就取正文前一段
    static func said(_ reply: JSONValue?, _ data: Data) -> String {
        let text = reply?["error"]["message"].string ?? reply?["error"].string ?? reply?["message"].string
            ?? String(decoding: data.prefix(400), as: UTF8.self)
        let line = text.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        return line.count > 200 ? String(line.prefix(200)) + "…" : line
    }
}
