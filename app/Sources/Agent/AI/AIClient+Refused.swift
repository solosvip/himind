import Foundation

// 接口没收，是哪一种（待定第 300 张）：状态码各家用得不一样，同一个 403 可能是密钥、余额，也可能是内容没过审，同一个 429 可能是问快了，也可能是钱用完了。
// 先看正文里的代号和原话，再看状态码：
//   内容不让过      只算这一件不行（thisOne），别的照问；没见过的说法由 Comeback 拿别的件试出来
//   钱、额度用完    等多久都没用，要用户去充：everything
//   账号被停用      密钥没错，要用户去那家网站上看：everything
//   太频繁、服务忙  过一会儿就好：temporary，接口说了等几秒的带上（RetryAfter）
//   太长            这一段短一点就行：shorter
// 依据是各家官方的错误说明（2026-12-31 查）：OpenAI error-codes、谷歌 troubleshooting 和 rate-limits、OpenRouter errors-and-debugging、Anthropic errors。
extension AIClient {
    /// 不是 200 的
    static func refused(_ response: HTTPURLResponse?, _ data: Data) -> Failure {
        let status = response?.statusCode ?? 0, reply = try? JSONValue.parse(data), said = Self.said(reply, data)
        if isReview(status: status, said: said) { return Failure(message: reviewed + "。接口返回：\(said)", brief: reviewed, reach: .thisOne) }
        let wait = RetryAfter.seconds(response, reply, body: data)
        // 402 又说了等几秒的（OpenRouter 手上还没算完的几笔占着钱）：等一等就好
        if status != 402 || wait == nil, isBroke(status: status, reply, said: said, wait: wait) {
            return Failure(message: "账户余额不足（\(status)）。接口返回：\(said)", brief: brief(status: 402))
        }
        if isClosed(status: status, said: said) {
            return Failure(message: "账户已停用（\(status)）。接口返回：\(said)", brief: "所选模型的账户已停用，请到这家接口的网站上查看")
        }
        let temporary: Failure.Temporary? = switch status {
        case 429, 402 where wait != nil: .busy
        case 408, 409, 425, 500...599: .server
        default: nil
        }
        return Failure(message: reason(status: status, said: said), brief: brief(status: status), temporary: temporary, wait: temporary == nil ? nil : wait,
                       reach: reach(status: status, said: said), later: response?.value(forHTTPHeaderField: "x-should-retry") == "false")
    }

    /// 有的转接站出错也回 200，原因写在正文里。照常回了东西的不算
    static func wrapped(_ reply: JSONValue?) -> Failure? {
        guard let reply, reply["choices"].array == nil, reply["data"].array == nil else { return nil }
        let error = reply["error"], said = error["message"].string ?? error.string ?? ""
        return said.isEmpty && error["code"] == .null ? nil : broke(error, reply)
    }

    /// 回的是 200，出错写在正文里（回到一半断的、转接站包了一层的）：带着状态码的照上面认，没带的当服务出错
    static func broke(_ error: JSONValue, _ reply: JSONValue?) -> Failure {
        let said = error["message"].string ?? error.string ?? "", tail = "接口回到一半出错。接口返回：\(said)"
        guard let status = (error["code"].number ?? error["status"].number).flatMap({ Int(exactly: $0) }), (400...599).contains(status),
              let page = URL(string: "http://localhost"),
              let data = try? (reply ?? .object(["error": error])).encoded() else {
            if isReview(said) { return Failure(message: tail, brief: reviewed, reach: .thisOne) }
            return Failure(message: tail, brief: "所选模型的服务暂时出错", temporary: .server)
        }
        return refused(HTTPURLResponse(url: page, statusCode: status, httpVersion: nil, headerFields: nil), data)
    }

    // MARK: - 内容不让过

    /// 各家不一样：OpenAI 是 safety system、content policy，Azure 是 content management policy，谷歌是 prohibited use policy，转接的多是 content safety review，国内的写中文
    private static let reviewWords = [
        "safety system", "safety review", "content safety", "content policy", "content_policy", "content management policy", "content_filter", "moderation",
        "prohibited use policy", "sensitive word", "sensitive_word", "inappropriate content", "data_inspection_failed",
        "内容审核", "内容审计", "内容安全", "审核未通过", "未通过审核", "风险规则", "不合规", "违规", "敏感",
    ]

    static let reviewed = "所选模型的服务不处理这段内容"

    /// 说的是账号被封、密钥被停：换一件问也一样，不算内容的事
    private static let accountWords = ["账号", "账户", "封禁", "禁用", "account", "api key", "banned", "suspended"]

    /// 原话说的是内容不让过
    static func isReview(_ said: String) -> Bool {
        let said = said.lowercased()
        return reviewWords.contains(where: said.contains) && !accountWords.contains(where: said.contains)
    }

    /// 这个状态码、这句原话是不是内容不让过。密钥不对、余额不足、没这个模型、太频繁的有自己的状态码，原话里带到这几个词也不算
    static func isReview(status: Int, said: String) -> Bool { ![401, 402, 404, 429].contains(status) && isReview(said) }

    // MARK: - 账号被停用

    private static let holders = ["账号", "账户", "用户", "account", "user", "organization"]
    private static let closedWords = ["封禁", "禁用", "停用", "冻结", "not active", "inactive", "suspended", "banned", "deactivated", "disabled"]

    /// 密钥没错，是这个账号眼下不让用
    private static func isClosed(status: Int, said: String) -> Bool {
        let said = said.lowercased()
        return [400, 401, 403].contains(status) && holders.contains(where: said.contains) && closedWords.contains(where: said.contains)
    }

    // MARK: - 钱、额度用完

    /// 正文里的代号：OpenAI、转接站常用的 New API、阿里云、OpenRouter、Anthropic
    private static let brokeCodes = [
        "insufficient_quota", "insufficient_user_quota", "insufficient_balance", "credit_balance_exhausted", "spend_limit", "usage_limit_exceeded",
        "pre_consume_token_quota_failed", "arrearage", "openrouter_credits", "openrouter_key_limit", "openrouter_guardrail_budget",
        "openrouter_workspace_budget",
    ]
    private static let brokeWords = [
        "余额不足", "额度不足", "余额已用", "额度已用尽", "额度已用完", "欠费", "insufficient balance", "insufficient credit", "insufficient funds",
        "credit balance", "credits are depleted", "quota is not enough", "out of credits",
    ]

    /// 说了几秒再来的不是没钱（谷歌问快了也写「check your plan and billing」）
    private static func isBroke(status: Int, _ reply: JSONValue?, said: String, wait: Double?) -> Bool {
        guard [400, 402, 403, 429].contains(status), wait == nil else { return false }
        let error = reply?["error"] ?? .null
        let codes = [error["code"], error["type"], error["details"]["error_code"], error["metadata"]["limit_source"]].compactMap { $0.string?.lowercased() }
        let lower = said.lowercased()
        return codes.contains { code in brokeCodes.contains(where: code.contains) } || brokeWords.contains(where: lower.contains)
    }
}
