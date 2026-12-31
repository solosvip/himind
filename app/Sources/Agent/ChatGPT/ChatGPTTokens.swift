import Foundation
import Shared

// 和 OpenAI 的登录服务换凭证（docs/adr/0017；https://developers.openai.com/siwc/token-sharing-open-source/sign-in 第 3 步、
// profiles-and-sessions「Refreshing tokens」）：拿登录页跳回来的 code 换一套，快到期时拿续期凭证换新的一套。
// 都是表单 POST 到 token 地址，带 OpenAI 发给 himind 的编号，不带密钥（这条路本来就没有密钥）。

/// OpenAI 那几个地址：检查换成本机的假 OpenAI
struct ChatGPTEndpoints: Sendable {
    /// 登录服务，也是身份凭证里的发证方（iss）
    var issuer: String
    /// 正式接口，写到 /v1；也是登录时要的 resource
    var api: String

    static let live = ChatGPTEndpoints(issuer: "https://auth.openai.com", api: "https://api.openai.com/v1")

    var authorize: URL? { URL(string: issuer + "/api/accounts/authorize") }
    var token: URL? { URL(string: issuer + "/api/accounts/oauth/token") }
    var discovery: URL? { URL(string: issuer + "/.well-known/openid-configuration") }
    func api(_ path: String) -> URL? { URL(string: api + path) }
}

struct ChatGPTTokens: Sendable {
    let endpoints: ChatGPTEndpoints
    let session: URLSession

    /// 换回来的一套
    struct Grant: Sendable, Equatable {
        var accessToken: String
        var refreshToken: String?
        var idToken: String?
        /// 几秒后过期（OpenAI 给的是 3600）
        var expiresIn: Int
        /// 给了哪些权限；续期时没回就是 nil（沿用原来的）
        var scopes: [String]?
    }

    /// 没换成：error 是 OpenAI 机器认的那个词（invalid_grant、invalid_client……，可能没有），said 是给人看的
    struct Failure: Error, Equatable {
        var error: String?
        var said: String
    }

    /// 登录页跳回来的 code 换凭证：同一个 redirect、同一个 resource，加上 PKCE 的 verifier
    func exchange(code: String, verifier: String, redirect: String, clientID: String) async -> Result<Grant, Failure> {
        await post(["grant_type": "authorization_code", "client_id": clientID, "code": code, "code_verifier": verifier,
                    "redirect_uri": redirect, "resource": endpoints.api])
    }

    /// 续期：不带 scope（沿用原来给的权限）；回来的是新的一套，续期凭证也换了新的
    func refresh(_ refreshToken: String, clientID: String) async -> Result<Grant, Failure> {
        await post(["grant_type": "refresh_token", "client_id": clientID, "refresh_token": refreshToken, "resource": endpoints.api])
    }

    /// 登录码、续期凭证都只能用一回：只有一定还没发出去的（加密连接握不上手）隔一会儿再连，断在半路的不再发
    static func connecting<Got>(again pauses: [Duration] = [.seconds(1), .seconds(2)], _ work: () async throws -> Got) async throws -> Got {
        for pause in pauses {
            do { return try await work() } catch let error as URLError where error.code == .secureConnectionFailed { try await Task.sleep(for: pause) }
        }
        return try await work()
    }

    private func post(_ form: [String: String]) async -> Result<Grant, Failure> {
        guard let url = endpoints.token else { return .failure(Failure(error: nil, said: "登录服务的地址不对")) }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(Self.formEncoded(form).utf8)
        let data: Data, response: URLResponse
        do {
            (data, response) = try await Self.connecting { try await session.data(for: request) }
        } catch let error as URLError {
            return .failure(Failure(error: nil, said: AIClient.reason(error, host: url.host ?? endpoints.issuer)))
        } catch {
            return .failure(Failure(error: nil, said: error.localizedDescription))
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let reply = try? JSONValue.parse(data)
        guard status == 200 else {
            let error = reply?["error"].string ?? reply?["error"]["code"].string
            let detail = reply?["error_description"].string ?? reply?["error"]["message"].string ?? ""
            return .failure(Failure(error: error, said: "HTTP \(status)" + (error.map { " \($0)" } ?? "") + (detail.isEmpty ? "" : "：\(detail)")))
        }
        guard let access = reply?["access_token"].string, !access.isEmpty else {
            return .failure(Failure(error: nil, said: "登录服务回的内容里没有凭证"))
        }
        let expires = reply?["expires_in"].int.map { Int($0) } ?? 3600
        let scopes = reply?["scope"].string.map { $0.split(separator: " ").map(String.init) }
        return .success(Grant(accessToken: access, refreshToken: reply?["refresh_token"].string, idToken: reply?["id_token"].string,
                              expiresIn: expires, scopes: scopes))
    }

    /// 表单的写法：键和值都照 RFC 3986 转义（空格写 %20，+ 也转义，免得被当成空格）
    static func formEncoded(_ form: [String: String]) -> String {
        form.sorted { $0.key < $1.key }.map { "\(escape($0.key))=\(escape($0.value))" }.joined(separator: "&")
    }

    static func escape(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: unreserved) ?? text
    }

    private static let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
}
