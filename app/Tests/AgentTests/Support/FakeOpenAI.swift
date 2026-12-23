import Foundation
import Security
@testable import Agent

// 本机的假 OpenAI（本机 AI 工具第 05 张的检查，docs/adr/0017）：登录服务、公钥、模型名单、问模型的接口都在这一个本机服务上，不连真的 OpenAI。
//   GET  /.well-known/openid-configuration、/jwks       登录服务的说明和公钥（自己起的一把 RSA 钥匙）
//   POST /api/accounts/oauth/token                      换凭证：code 要是 approve 发的、编号、redirect、resource、PKCE 都对上；续期：续期凭证要是最新的那张，用过的再用回 refresh_token_reused
//   GET  /v1/models                                     凭证对了回名单（一个列出来的、一个藏起来的）
//   POST /v1/responses                                  凭证对了照 SSE 一段段回；reply 决定回什么
// 「浏览器」由检查自己当：approve 读登录页地址里的参数，记下 code，再去请求跳回的地址（像用户点了同意）。
final class FakeOpenAI: @unchecked Sendable {
    static let issued = "oaiapp_fake0001"
    static let subject = "user-fake-1"
    static let email = "someone@example.com"

    /// 问模型时回什么
    enum Reply: Sendable {
        /// 分几段回，最后 response.completed
        case text([String])
        /// 回一个状态码和一段 JSON
        case status(Int, String)
        /// 照原样回这几行 SSE（data: 后面的那段）
        case events([String])
    }

    private let lock = NSLock()
    private var server: HTTPServer?
    private let key: SecKey
    private var codes: [String: (challenge: String, redirect: String, client: String, nonce: String)] = [:]
    private var refreshNow: String?
    private var usedRefresh: Set<String> = []
    private var accessNow: String?
    private var counter = 0
    private var asks: [JSONValue] = []
    private var refreshes = 0
    private var authorizeLog: [[String: String]] = []

    /// 换凭证时回的错（invalid_grant 这类）；nil 照常换
    var exchangeError: String? { get { lock.withLock { exchangeFault } } set { lock.withLock { exchangeFault = newValue } } }
    private var exchangeFault: String?
    /// 续期时回的错
    var refreshError: String? { get { lock.withLock { refreshFault } } set { lock.withLock { refreshFault = newValue } } }
    private var refreshFault: String?
    /// 给哪些权限（检查「没给订阅额度」时去掉 chatgpt.tokens.use.direct）
    var scope = "chatgpt.tokens.use.direct email offline_access openid profile resource.invoke"
    /// 身份凭证用哪把钥匙签（检查「签名不对」时换一把）、写哪个 nonce（nil 照登录页给的写）
    var signer: SecKey?
    var nonceOverride: String?
    /// 问模型回什么
    var reply: @Sendable (JSONValue) -> Reply = { _ in .text(["好"]) }
    /// 回 /v1/responses 前压多久（看同时问时只续一次期）
    var hold: TimeInterval = 0
    /// 凭证一律当不对（看续了期还是 401 就登出）
    var rejectAll = false
    /// 身份凭证上写的时间跟着检查的假时钟
    var now: @Sendable () -> Date = { Date() }

    private init() {
        key = Self.makeKey()
    }

    static func start() throws -> FakeOpenAI {
        let fake = FakeOpenAI()
        let server = try HTTPServer(port: 0, maxBodyBytes: 1 << 20) { [fake] request in fake.answer(request) }
        server.start()
        fake.server = server
        return fake
    }

    func stop() { server?.stop() }

    var endpoints: ChatGPTEndpoints {
        let base = "http://127.0.0.1:\(server?.port ?? 0)"
        return ChatGPTEndpoints(issuer: base, api: base + "/v1")
    }

    /// 问模型时发来的正文，一回一个
    var asked: [JSONValue] { lock.withLock { asks } }
    var refreshed: Int { lock.withLock { refreshes } }
    /// approve 看过的登录页参数，一回一组
    var authorized: [[String: String]] { lock.withLock { authorizeLog } }

    /// 当浏览器：读登录页地址的参数，记下 code，再请求跳回的地址；query 改写跳回带的（检查拒绝、state 不对、少编号这些）。回跳回那一页的状态码
    @discardableResult
    func approve(_ page: String, query change: (inout [String: String]) -> Void = { _ in }) async throws -> Int {
        let asked = Dictionary(uniqueKeysWithValues: (URLComponents(string: page)?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        let code = "code-\(UUID().uuidString)"
        let client = asked["client_id"] == ChatGPTSignIn.newClient ? Self.issued : asked["client_id"] ?? ""
        lock.withLock {
            authorizeLog.append(asked)
            codes[code] = (asked["code_challenge"] ?? "", asked["redirect_uri"] ?? "", client, asked["nonce"] ?? "")
        }
        var back = ["code": code, "state": asked["state"] ?? "", "scope": scope, "iss": endpoints.issuer]
        if asked["client_id"] == ChatGPTSignIn.newClient { back["client_id"] = Self.issued }
        change(&back)
        var parts = URLComponents(string: asked["redirect_uri"] ?? "")
        parts?.queryItems = back.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let url = parts?.url else { return 0 }
        let (_, response) = try await TestHTTP.session.data(from: url)
        return (response as? HTTPURLResponse)?.statusCode ?? 0
    }

    private func answer(_ request: Request) -> Response {
        switch (request.method, request.path) {
        case ("GET", "/.well-known/openid-configuration"):
            return .json(.object(["issuer": .string(endpoints.issuer), "jwks_uri": .string(endpoints.issuer + "/jwks")]))
        case ("GET", "/jwks"): return .json(.object(["keys": .array([Self.jwk(key)])]))
        case ("POST", "/api/accounts/oauth/token"): return token(Self.form(request.body))
        case ("GET", "/v1/models"):
            guard authorized(request) else { return Self.error(401, "invalid_token") }
            return .json(.object(["models": .array([
                .object(["slug": .string("gpt-fake"), "display_name": .string("GPT Fake"), "visibility": .string("list")]),
                .object(["slug": .string("gpt-hidden"), "display_name": .string("Hidden"), "visibility": .string("hide")]),
                .object(["slug": .string("gpt-fake-mini"), "display_name": .string("GPT Fake mini"), "visibility": .string("list")]),
            ])]))
        case ("POST", "/v1/responses"):
            let body = (try? JSONValue.parse(request.body)) ?? .null
            lock.withLock { asks.append(body) }
            if hold > 0 { Thread.sleep(forTimeInterval: hold) }
            guard authorized(request) else { return Self.error(401, "invalid_token") }
            switch reply(body) {
            case .status(let status, let json):
                return Response(status: status, headers: [("Content-Type", "application/json")], body: Data(json.utf8))
            case .text(let pieces):
                let events = pieces.map { #"{"type":"response.output_text.delta","delta":\#(Self.quoted($0))}"# }
                    + [#"{"type":"response.completed","response":{"status":"completed"}}"#]
                return Self.sse(events)
            case .events(let lines): return Self.sse(lines)
            }
        default: return Self.error(404, "not_found")
        }
    }

    private func authorized(_ request: Request) -> Bool {
        let current = lock.withLock { accessNow }
        return !rejectAll && current != nil && request.head.headers["authorization"] == "Bearer \(current ?? "")"
    }

    private func token(_ form: [String: String]) -> Response {
        if form["resource"] != endpoints.api { return Self.error(400, "invalid_target") }
        switch form["grant_type"] {
        case "authorization_code":
            if let fault = exchangeError { return Self.error(400, fault) }
            let found = lock.withLock { codes.removeValue(forKey: form["code"] ?? "") }
            guard let found, found.client == form["client_id"], found.redirect == form["redirect_uri"],
                  found.challenge == ChatGPTSignIn.challenge(form["code_verifier"] ?? "") else { return Self.error(400, "invalid_grant") }
            return grant(client: found.client, nonce: nonceOverride ?? found.nonce)
        case "refresh_token":
            let (fault, current, used) = lock.withLock { () -> (String?, String?, Bool) in
                refreshes += 1
                return (refreshFault, refreshNow, usedRefresh.contains(form["refresh_token"] ?? ""))
            }
            if let fault { return Self.error(400, fault) }
            if used { return Self.error(400, "refresh_token_reused") }
            guard form["refresh_token"] == current, form["client_id"] == Self.issued else { return Self.error(400, "invalid_grant") }
            return grant(client: Self.issued, nonce: nil)
        default: return Self.error(400, "unsupported_grant_type")
        }
    }

    /// 发一套新的：旧的续期凭证作废
    private func grant(client: String, nonce: String?) -> Response {
        let (access, refresh) = lock.withLock { () -> (String, String) in
            counter += 1
            if let old = refreshNow { usedRefresh.insert(old) }
            accessNow = "at-\(counter)"
            refreshNow = "rt-\(counter)"
            return ("at-\(counter)", "rt-\(counter)")
        }
        var claims: [String: JSONValue] = ["iss": .string(endpoints.issuer), "aud": .string(client), "sub": .string(Self.subject),
                                           "email": .string(Self.email), "iat": .int(Int64(now().timeIntervalSince1970)),
                                           "exp": .int(Int64(now().timeIntervalSince1970) + 3600)]
        if let nonce { claims["nonce"] = .string(nonce) }
        return .json(.object(["access_token": .string(access), "refresh_token": .string(refresh), "id_token": .string(jwt(.object(claims))),
                              "token_type": .string("Bearer"), "expires_in": .int(3600), "scope": .string(scope)]))
    }

    /// 签一张 JWT（RS256），kid 是 k1
    private func jwt(_ claims: JSONValue) -> String {
        let head = RandomText.base64URL(Data(#"{"alg":"RS256","kid":"k1","typ":"JWT"}"#.utf8))
        let body = RandomText.base64URL((try? claims.encoded()) ?? Data())
        let signed = Data((head + "." + body).utf8)
        let signature = SecKeyCreateSignature(signer ?? key, .rsaSignatureMessagePKCS1v15SHA256, signed as CFData, nil) as Data? ?? Data()
        return head + "." + body + "." + RandomText.base64URL(signature)
    }

    static func makeKey() -> SecKey {
        let attributes = [kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeySizeInBits: 2048] as CFDictionary
        return SecKeyCreateRandomKey(attributes, nil)!
    }

    /// 公钥写成 JWK：系统导出的是 DER 的 RSAPublicKey（SEQUENCE 里两个 INTEGER），拆出模数和指数
    static func jwk(_ key: SecKey) -> JSONValue {
        let der = [UInt8]((SecKeyCopyExternalRepresentation(SecKeyCopyPublicKey(key)!, nil) as Data?) ?? Data())
        var at = 0
        func length() -> Int {
            let first = Int(der[at]); at += 1
            guard first & 0x80 != 0 else { return first }
            var value = 0
            for _ in 0..<(first & 0x7f) { value = value << 8 | Int(der[at]); at += 1 }
            return value
        }
        func integer() -> Data {
            at += 1
            let count = length()
            defer { at += count }
            return Data(der[at..<at + count].drop { $0 == 0 })
        }
        at += 1
        _ = length()
        let n = integer(), e = integer()
        return .object(["kty": .string("RSA"), "kid": .string("k1"), "alg": .string("RS256"), "use": .string("sig"),
                        "n": .string(RandomText.base64URL(n)), "e": .string(RandomText.base64URL(e))])
    }

    private static func form(_ body: Data) -> [String: String] {
        var fields: [String: String] = [:]
        for pair in String(decoding: body, as: UTF8.self).split(separator: "&") {
            let parts = pair.split(separator: "=", maxSplits: 1).map { String($0).removingPercentEncoding ?? String($0) }
            fields[parts[0]] = parts.count > 1 ? parts[1] : ""
        }
        return fields
    }

    private static func error(_ status: Int, _ code: String) -> Response {
        Response(status: status, headers: [("Content-Type", "application/json")], body: Data(#"{"error":"\#(code)"}"#.utf8))
    }

    private static func sse(_ events: [String]) -> Response {
        let text = events.map { "event: x\ndata: \($0)\n\n" }.joined()
        return Response(status: 200, headers: [("Content-Type", "text/event-stream")], body: Data(text.utf8))
    }

    private static func quoted(_ text: String) -> String {
        String(decoding: (try? JSONValue.string(text).encoded()) ?? Data(), as: UTF8.self)
    }
}
