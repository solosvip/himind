import Foundation
import Security

// 核对登录换回来的身份凭证（id_token，一段 JWT；docs/adr/0017，OpenAI 说明 sign-in 第 4 步）：签名照 OpenAI 公布的公钥核，
// 只认 RS256；发证方、给谁的（aud 是 OpenAI 发给 himind 的编号）、过没过期、nonce 都对上，才用它的 sub 认账号。
// 公钥在登录服务的 /.well-known/openid-configuration 里写的 jwks_uri 那一页。
enum ChatGPTIDToken {
    struct Identity: Sendable, Equatable {
        /// 账号的编号（OpenAI 的 sub）
        var subject: String
        var email: String?
    }

    struct Failure: Error, Equatable {
        var why: String
    }

    /// 核对一张身份凭证；keys 是公钥那一页的 keys。now 前后各让 60 秒（两边的钟差一点）
    static func verify(_ token: String, clientID: String, nonce: String?, issuer: String, keys: [JSONValue], now: Date) throws(Failure) -> Identity {
        let parts = token.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 3, let headBytes = base64URL(parts[0]), let bodyBytes = base64URL(parts[1]), let signature = base64URL(parts[2]),
              let head = try? JSONValue.parse(headBytes), let claims = try? JSONValue.parse(bodyBytes) else {
            throw Failure(why: "身份凭证的格式不对")
        }
        guard head["alg"].string == "RS256" else { throw Failure(why: "身份凭证的签名方式不是 RS256") }
        let kid = head["kid"].string
        let candidates = keys.filter { $0["kty"].string == "RSA" && (kid == nil || $0["kid"].string == kid) }
        guard let jwk = candidates.first, let n = jwk["n"].string.flatMap(base64URL), let e = jwk["e"].string.flatMap(base64URL),
              let key = rsaKey(modulus: n, exponent: e) else {
            throw Failure(why: "OpenAI 公布的公钥里没有签这张身份凭证的那一把")
        }
        let signed = Data((parts[0] + "." + parts[1]).utf8)
        guard SecKeyVerifySignature(key, .rsaSignatureMessagePKCS1v15SHA256, signed as CFData, signature as CFData, nil) else {
            throw Failure(why: "身份凭证的签名对不上")
        }
        guard claims["iss"].string == issuer else { throw Failure(why: "身份凭证不是 \(issuer) 发的") }
        let audiences = claims["aud"].string.map { [$0] } ?? claims["aud"].array?.compactMap(\.string) ?? []
        guard audiences.contains(clientID) else { throw Failure(why: "身份凭证不是发给这个 himind 的") }
        let seconds = now.timeIntervalSince1970
        guard let expires = claims["exp"].number, expires > seconds - 60 else { throw Failure(why: "身份凭证已经过期") }
        if let issued = claims["iat"].number, issued > seconds + 60 { throw Failure(why: "身份凭证的签发时间在将来，这台 Mac 的时间可能不对") }
        if let nonce, claims["nonce"].string != nonce { throw Failure(why: "身份凭证的 nonce 对不上，不是这一回登录的") }
        guard let subject = claims["sub"].string, !subject.isEmpty else { throw Failure(why: "身份凭证里没有账号编号") }
        return Identity(subject: subject, email: claims["email"].string)
    }

    /// 读 OpenAI 公布的公钥：先读 discovery 里写的 jwks_uri，再读那一页的 keys
    static func keys(endpoints: ChatGPTEndpoints, session: URLSession) async throws(Failure) -> [JSONValue] {
        guard let discovery = endpoints.discovery else { throw Failure(why: "登录服务的地址不对") }
        let found = try await json(discovery, session: session)
        guard found["issuer"].string == endpoints.issuer, let jwks = found["jwks_uri"].string.flatMap(URL.init(string:)) else {
            throw Failure(why: "登录服务的说明里没有公钥的地址")
        }
        guard let keys = try await json(jwks, session: session)["keys"].array, !keys.isEmpty else { throw Failure(why: "OpenAI 没有公布公钥") }
        return keys
    }

    private static func json(_ url: URL, session: URLSession) async throws(Failure) -> JSONValue {
        do {
            let (data, response) = try await session.data(from: url)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Failure(why: "读 \(url.host ?? "") 的公钥没成") }
            return try JSONValue.parse(data)
        } catch let failure as Failure {
            throw failure
        } catch let error as URLError {
            throw Failure(why: AIClient.reason(error, host: url.host ?? url.absoluteString))
        } catch {
            throw Failure(why: "读公钥没成：\(error.localizedDescription)")
        }
    }

    /// base64url（不带补齐的 =）解成字节
    static func base64URL(_ text: String) -> Data? {
        var plain = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        plain += String(repeating: "=", count: (4 - plain.count % 4) % 4)
        return Data(base64Encoded: plain)
    }

    /// 用公钥的两个数（模数、指数）拼出系统认的 RSA 公钥：DER 写的 RSAPublicKey（两个 INTEGER 组成的 SEQUENCE）
    static func rsaKey(modulus: Data, exponent: Data) -> SecKey? {
        func length(_ count: Int) -> [UInt8] {
            guard count >= 0x80 else { return [UInt8(count)] }
            let bytes = withUnsafeBytes(of: count.bigEndian, Array.init).drop { $0 == 0 }
            return [0x80 | UInt8(bytes.count)] + bytes
        }
        func integer(_ data: Data) -> [UInt8] {
            var bytes = Array(data.drop { $0 == 0 })
            if bytes.isEmpty || bytes[0] & 0x80 != 0 { bytes.insert(0, at: 0) }
            return [0x02] + length(bytes.count) + bytes
        }
        let body = integer(modulus) + integer(exponent)
        let der = Data([0x30] + length(body.count) + body)
        let attributes = [kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeyClass: kSecAttrKeyClassPublic] as CFDictionary
        return SecKeyCreateWithData(der as CFData, attributes, nil)
    }
}
