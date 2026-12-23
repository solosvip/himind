import CryptoKit
import Foundation
import Shared

// 一回登录（docs/adr/0017，OpenAI 说明 https://developers.openai.com/siwc/token-sharing-open-source/sign-in 第 2、3、4 步）：
// 在 127.0.0.1 上开一个只认 /auth/callback 的小服务（借后台的 HTTPServer，端口系统挑），拼好登录页地址交给网页在浏览器里打开；
// 登录页跳回来以后核对 state，用 PKCE 的 verifier 把 code 换成凭证，核对身份凭证，看给了哪些权限。
// 新登记带 dynamic_agent_client 和名字「himind」（用户在 OpenAI 的页面上能改），跳回来的 client_id 是 OpenAI 发给 himind 的编号；
// 已经发过编号、凭证还没换到的（换凭证回了 invalid_grant），带那个编号再登一次，不再带名字。
// 每一回的 state、nonce、verifier 都是新的；跳回来只收第一回，收到或作废以后小服务就关掉。
final class ChatGPTSignIn: Sendable {
    enum Outcome: Sendable, Equatable {
        case signedIn(ChatGPTLogin)
        /// 没成：给人看的原因；OpenAI 发了编号、还没换到凭证的，带回来（下回登录带它）
        case failed(String, issued: String?)
        /// 作废了（又点了一回登录、退出登录、点了不等了）
        case cancelled
    }

    static let callbackPath = "/auth/callback"
    /// 第一次登记时报给 OpenAI 的名字，用户在 ChatGPT 的设置里看到的就是它
    static let name = "himind"
    static let scope = "openid profile email offline_access resource.invoke \(ChatGPTLogin.planScope)"
    static let newClient = "dynamic_agent_client"

    /// 在浏览器里打开的登录页
    let url: URL
    private let server: HTTPServer
    private let inbox: Inbox
    private let redirect: String
    private let nonce: String
    private let verifier: String
    private let pendingClient: String?

    init(endpoints: ChatGPTEndpoints, hostID: String, pendingClient: String?) throws {
        let state = RandomText.make(), nonce = RandomText.make(), verifier = RandomText.make()
        let inbox = Inbox(state: state)
        let server = try HTTPServer(port: 0, maxBodyBytes: 0) { request in inbox.answer(request) }
        let redirect = "http://\(LocalEndpoint.host):\(server.port)\(Self.callbackPath)"
        var fields = ["client_id": pendingClient ?? Self.newClient, "ext_agent_host_id": hostID, "response_type": "code",
                      "redirect_uri": redirect, "scope": Self.scope, "resource": endpoints.api, "state": state, "nonce": nonce,
                      "code_challenge_method": "S256", "code_challenge": Self.challenge(verifier)]
        if pendingClient == nil { fields["agent_name_hint"] = Self.name }
        guard let page = endpoints.authorize, let url = URL(string: page.absoluteString + "?" + ChatGPTTokens.formEncoded(fields)) else {
            server.stop()
            throw ChatGPTTokens.Failure(error: nil, said: "登录服务的地址不对")
        }
        self.url = url
        self.server = server
        self.redirect = redirect
        self.inbox = inbox
        self.nonce = nonce
        self.verifier = verifier
        self.pendingClient = pendingClient
        server.start()
    }

    /// 作废这一回：小服务关掉，等着的 result 回 cancelled
    func cancel() {
        inbox.close(timedOut: false)
        server.stop()
    }

    /// 等登录页跳回来（最多等 patience），换凭证、核对身份凭证
    func result(tokens: ChatGPTTokens, now: @escaping @Sendable () -> Date, patience: Duration) async -> Outcome {
        let timer = Task { [inbox] in
            try? await Task.sleep(for: patience)
            if !Task.isCancelled { inbox.close(timedOut: true) }
        }
        let query = await inbox.wait()
        timer.cancel()
        server.stop()
        guard let query else {
            let seconds = patience.components.seconds
            let waited = seconds >= 60 ? "\(seconds / 60) 分钟" : "\(seconds) 秒"
            return inbox.timedOut ? .failed("等了 \(waited)没等到 OpenAI 的登录页跳回来，请再点一次登录", issued: pendingClient) : .cancelled
        }
        return await finish(query, tokens: tokens, now: now)
    }

    private func finish(_ query: [String: String], tokens: ChatGPTTokens, now: @Sendable () -> Date) async -> Outcome {
        if let error = query["error"] {
            let detail = query["error_description"].map { "：\($0)" } ?? ""
            return .failed(error == "access_denied" ? "你在 OpenAI 的页面上没有同意，himind 用不了你的 ChatGPT 订阅"
                           : "OpenAI 的登录出错：\(error)\(detail)", issued: pendingClient)
        }
        let returned = query["client_id"]
        if let pendingClient, let returned, returned != pendingClient {
            return .failed("跳回来的软件编号和上回 OpenAI 发给 himind 的对不上，请再登录一次", issued: nil)
        }
        guard let clientID = returned ?? pendingClient, !clientID.isEmpty, clientID != Self.newClient else {
            return .failed("OpenAI 没有发给 himind 软件编号，登记没完成，请再登录一次", issued: nil)
        }
        guard let code = query["code"], !code.isEmpty else { return .failed("OpenAI 的登录页跳回来时没带 code，请再登录一次", issued: clientID) }
        let grant: ChatGPTTokens.Grant
        switch await tokens.exchange(code: code, verifier: verifier, redirect: redirect, clientID: clientID) {
        case .success(let got): grant = got
        case .failure(let failure) where failure.error == "invalid_grant":
            return .failed("OpenAI 没收下这一回的登录（invalid_grant），请再点一次登录", issued: clientID)
        case .failure(let failure): return .failed("换登录凭证没成：\(failure.said)", issued: clientID)
        }
        guard let idToken = grant.idToken else { return .failed("OpenAI 没有给身份凭证，请再登录一次", issued: clientID) }
        let identity: ChatGPTIDToken.Identity
        do throws(ChatGPTIDToken.Failure) {
            let keys = try await ChatGPTIDToken.keys(endpoints: tokens.endpoints, session: tokens.session)
            identity = try ChatGPTIDToken.verify(idToken, clientID: clientID, nonce: nonce, issuer: tokens.endpoints.issuer, keys: keys, now: now())
        } catch {
            return .failed("核对 OpenAI 发的身份凭证没通过：\(error.why)", issued: clientID)
        }
        return .signedIn(ChatGPTLogin(clientID: clientID, subject: identity.subject, email: identity.email, idToken: idToken,
                                      accessToken: grant.accessToken, refreshToken: grant.refreshToken,
                                      expiresAt: now().addingTimeInterval(TimeInterval(grant.expiresIn)), scopes: grant.scopes ?? []))
    }

    /// PKCE 的 S256：verifier 的 SHA-256 写成 base64url
    static func challenge(_ verifier: String) -> String { RandomText.base64URL(Data(SHA256.hash(data: Data(verifier.utf8)))) }
}

/// 登录页跳回来的那一下：只收 state 对得上的第一回，交给等着的 result
private final class Inbox: @unchecked Sendable {
    private let state: String
    private let lock = NSLock()
    private var heard: [String: String]?
    private var closed = false
    private var waiter: CheckedContinuation<[String: String]?, Never>?
    private var timeout = false
    /// 是等太久作废的（不是又点了一回登录、退出登录）
    var timedOut: Bool { lock.withLock { timeout } }

    init(state: String) { self.state = state }

    func answer(_ request: Request) -> Response {
        guard request.method == "GET", request.path == ChatGPTSignIn.callbackPath else { return Self.page(404, "这里没有这一页。") }
        guard request.query["state"] == state else { return Self.page(400, "这一页不是 himind 这一回的登录，请回到 himind 再点一次登录。") }
        let first = lock.withLock { () -> Bool in
            guard heard == nil, !closed else { return false }
            heard = request.query
            return true
        }
        guard first else { return Self.page(409, "这一回的登录已经收到了，回到 himind 看看就行。") }
        deliver(request.query)
        return request.query["error"] == nil ? Self.page(200, "已经收到 OpenAI 的登录，这一页可以关掉了，回到 himind 就能用。")
            : Self.page(200, "这一回没有登录成，回到 himind 看看原因。")
    }

    func wait() async -> [String: String]? {
        await withCheckedContinuation { waiting in
            let ready = lock.withLock { () -> [String: String]?? in
                if let heard { return .some(heard) }
                if closed { return .some(nil) }
                waiter = waiting
                return nil
            }
            if let ready { waiting.resume(returning: ready) }
        }
    }

    func close(timedOut: Bool) {
        lock.withLock {
            if heard == nil, !closed { timeout = timedOut }
            closed = true
        }
        deliver(nil)
    }

    private func deliver(_ query: [String: String]?) {
        let waiting = lock.withLock { () -> CheckedContinuation<[String: String]?, Never>? in
            defer { waiter = nil }
            return waiter
        }
        waiting?.resume(returning: query)
    }

    /// 浏览器里看到的那一页：一句话，系统字体，跟着系统的浅色深色
    private static func page(_ status: Int, _ words: String) -> Response {
        let html = "<!doctype html><html lang=\"zh-CN\"><meta charset=\"utf-8\"><meta name=\"color-scheme\" content=\"light dark\">"
            + "<title>himind</title><body style=\"font:15px/1.6 -apple-system,sans-serif;display:grid;place-items:center;min-height:90vh;margin:0\">"
            + "<p>\(words)</p></body></html>"
        return Response(status: status, headers: [("Content-Type", "text/html; charset=utf-8"), ("Cache-Control", "no-store")], body: Data(html.utf8))
    }
}
