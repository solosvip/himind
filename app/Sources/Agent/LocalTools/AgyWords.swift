import Foundation

// 走 ACP 和 Antigravity 说话时几样共用的（AgyAcp 开头写着每一步为什么这样）：发给它的几句怎么写，它回的、报的错怎么认。
// 问一句就停的（AgyAcp.Exchange）、开着说的（AgyAcp.Wire）都用它。
extension AgyAcp {
    // MARK: - 发给它的

    /// 握手：不能读写文件、不能开终端
    static var hello: [String: Any] {
        ["protocolVersion": 1, "clientCapabilities": ["fs": ["readTextFile": false, "writeTextFile": false], "terminal": false] as [String: Any]]
    }

    /// 开会话：工作目录是这一回的空文件夹，不给外接工具，himind 的要求接在它自己的系统提示后面
    static func opening(_ system: String, _ work: URL) -> [String: Any] {
        ["cwd": work.path, "mcpServers": [Any](), "_meta": ["antigravity": ["systemPrompt": ["append": system]]]]
    }

    /// 问：一行固定的话，要处理的内容是附带的文本，图跟在后面（2027-01-02 用 1.6.6 握手，它说收得了图）
    static func prompt(_ lead: String, _ content: String, _ work: URL, _ pictures: [AIClient.Picture] = []) -> [[String: Any]] {
        let resource = ["uri": work.appending(path: "himind-content.txt").absoluteString, "mimeType": "text/plain", "text": content]
        return [["type": "text", "text": lead], ["type": "resource", "resource": resource]]
            + pictures.map { ["type": "image", "mimeType": $0.type, "data": $0.data.base64EncodedString()] }
    }

    /// 一行一个 JSON
    static func line(_ message: [String: Any]) -> Data? {
        (try? JSONSerialization.data(withJSONObject: message, options: [.withoutEscapingSlashes])).map { $0 + Data("\n".utf8) }
    }

    /// 它反过来要的：要权限一律拒绝，别的（读写文件、开终端……握手时说了不能）回「不支持」
    static func refusal(_ id: Any, _ method: String, _ params: [String: Any]?) -> [String: Any] {
        guard method == "session/request_permission" else {
            return ["jsonrpc": "2.0", "id": id, "error": ["code": -32601, "message": "Method not found"] as [String: Any]]
        }
        let outcome: [String: Any] = rejection(params).map { ["outcome": "selected", "optionId": $0] } ?? ["outcome": "cancelled"]
        return ["jsonrpc": "2.0", "id": id, "result": ["outcome": outcome]]
    }

    /// 它给的「拒绝」那一项：只这一回拒绝的优先，没有的话一律拒绝的
    private static func rejection(_ params: [String: Any]?) -> String? {
        let options = params?["options"] as? [[String: Any]] ?? []
        for kind in ["reject_once", "reject_always"] {
            if let id = options.first(where: { $0["kind"] as? String == kind })?["optionId"] as? String { return id }
        }
        return nil
    }

    // MARK: - 它回的

    /// 握手时说了接得了系统提示、收得了附带的文本
    static func fits(_ result: [String: Any]) -> Bool {
        let capabilities = result["agentCapabilities"] as? [String: Any]
        let embedded = (capabilities?["promptCapabilities"] as? [String: Any])?["embeddedContext"] as? Bool == true
        let meta = capabilities?["_meta"] as? [String: Any]
        let prompt = (meta?["antigravity"] as? [String: Any])?["systemPrompt"] as? [String: Any]
        return embedded && prompt?["append"] as? Bool == true
    }

    static func unfit(_ name: String) -> AIClient.Failure { .init(message: "这个版本的 \(name) 接不上 himind 的要求，没有发送") }
    static func noSession(_ name: String) -> AIClient.Failure { .init(message: "\(name) 没有开出会话") }
    static func reached(_ name: String) -> AIClient.Failure { .init(message: "\(name) 想动用工具，himind 不允许，已停止", reach: .unsure) }

    /// 这一轮为什么停：答完了（end_turn）是 nil，别的照 ACP 的几种说
    static func stopped(_ reason: String?, _ name: String) -> AIClient.Failure? {
        switch reason {
        case "end_turn": nil
        case "max_tokens": LocalExchangeWords.tooLong(name)
        case "refusal": .init(message: "\(name) 拒绝回答这一段", reach: .thisOne)
        case "cancelled": .init(message: "已取消")
        case "max_turn_requests": .init(message: "\(name) 这一回走的步数到了上限，已停止", reach: .unsure)
        default: .init(message: "\(name) 没答完就停了（\(reason ?? "没说原因")）", reach: .unsure)
        }
    }

    /// 它对这边发出的一句报了错；choosing 是正在换模型
    static func failure(_ error: [String: Any], choosing: Bool, _ name: String, _ signIn: String) -> AIClient.Failure {
        let said = error["message"] as? String ?? "", code = (error["code"] as? NSNumber)?.intValue
        if choosing, said.localizedCaseInsensitiveContains("unknown model") { return .init(message: LocalExchangeWords.noModel(name)) }
        if choosing, code == -32601 { return .init(message: "这个版本的 \(name) 不能选模型，请在设置的功能分配里改用默认模型") }
        return recognized(said, code: code, name, signIn)
            ?? .init(message: "\(name) 报错：\(LocalExchangeWords.firstSentence(said) ?? "没有说原因")", reach: .unsure)
    }

    /// 认得出的几种错，说法照 Claude Code 的（ClaudePrint.failure）。
    /// 没登录照 ACP 规定的 -32000（要先登录）和它的原话「Authentication required」；
    /// 用量到上限、内容太长、连不上网的原话没录到，照 Google 接口常见的写法认。认不出的回 nil
    static func recognized(_ said: String, code: Int?, _ name: String, _ signIn: String) -> AIClient.Failure? {
        let lower = said.lowercased()
        if code == -32000 || ["authentication required", "please sign in", "not logged in"].contains(where: lower.contains) {
            return .init(message: "\(name) 未登录或登录已过期，请在终端中运行 \(signIn) 登录")
        }
        if ["resource_exhausted", "quota", "rate limit"].contains(where: lower.contains) { return LocalExchangeWords.usedUp("\(name) 的用量已达上限") }
        if ["exceeds the maximum number of tokens", "input is too long", "prompt is too long"].contains(where: lower.contains) {
            return .init(message: "内容过长，超出了 \(name) 单次能处理的长度", reach: .shorter)
        }
        if ["dial tcp", "no such host", "network is unreachable", "connection refused"].contains(where: lower.contains) {
            return LocalExchangeWords.offline(name)
        }
        if ["unavailable", "overloaded", "high demand"].contains(where: lower.contains) { return LocalExchangeWords.trouble(name) }
        return nil
    }
}
