import Foundation

// ChatGPT 的登录存在哪（docs/adr/0017，OpenAI 说明 sign-in 第 5 步）：钥匙串里 himind 自己的一组（KeychainSecrets.chatgpt，
// 正式版、检查版各一组），只有 himind 读得到；不写进资料库、不跟着备份走（换新 Mac 要重新登录）。三条：
//   host    这台 Mac 的主机编号（ext_agent_host_id，不是凭证；第一次登录前起好，以后一直用它，退出登录也留着）
//   client  OpenAI 发给 himind 的编号，登记过、凭证还没换到时留着（下回登录带它，OpenAI 说明里换凭证回 invalid_grant 时这么办）
//   login   整套登录（ChatGPTLogin，JSON）

/// 一套登录：认的哪个账号、凭证、几时过期、给了哪些权限
struct ChatGPTLogin: Codable, Sendable, Equatable {
    /// OpenAI 发给 himind 的编号（oaiapp_ 开头）；续期、下回登录都带它
    var clientID: String
    /// 账号的编号（核对过的身份凭证里的 sub）
    var subject: String
    var email: String?
    var idToken: String?
    var accessToken: String
    var refreshToken: String?
    var expiresAt: Date
    var scopes: [String]

    /// 给没给用订阅额度的权限（只登录、没同意这一项的，不能拿去问）
    var planOn: Bool { scopes.contains(Self.planScope) }
    static let planScope = "chatgpt.tokens.use.direct"
}

struct ChatGPTVault: Sendable {
    let secrets: any AISecrets

    /// 这台 Mac 的主机编号：没有就起一个（urn:uuid: 加 UUIDv4，OpenAI 说明里认的写法）存下
    func hostID() throws -> String {
        if let saved = try secrets.key(for: "host"), !saved.isEmpty { return saved }
        let made = "urn:uuid:" + UUID().uuidString.lowercased()
        try secrets.setKey(made, for: "host")
        return made
    }

    func login() throws -> ChatGPTLogin? {
        guard let text = try secrets.key(for: "login") else { return nil }
        return try? JSONDecoder().decode(ChatGPTLogin.self, from: Data(text.utf8))
    }

    /// 存一套新的（续期换来的整套一起换）；OpenAI 发的编号存在 login 里，不再单独留
    func save(_ login: ChatGPTLogin) throws {
        let data = try JSONEncoder().encode(login)
        try secrets.setKey(String(decoding: data, as: UTF8.self), for: "login")
        try secrets.removeKey(for: "client")
    }

    func pendingClient() throws -> String? { try secrets.key(for: "client") }
    func setPendingClient(_ id: String) throws { try secrets.setKey(id, for: "client") }

    /// 退出登录、登录失效：删掉凭证和 OpenAI 发的编号，主机编号留着
    func forget() throws {
        try secrets.removeKey(for: "login")
        try secrets.removeKey(for: "client")
    }
}
