import Foundation
import Security

// 一串安全的随机字，写成 base64url（不带 =）：ChatGPT 登录的 state、nonce、PKCE 的 verifier，
// 共享给本机其他程序时每个程序的钥匙（docs/adr/0018）都用它。
enum RandomText {
    /// 32 个随机字节（256 位）写成 43 个字
    static func make(bytes count: Int = 32) -> String {
        var bytes = [UInt8](repeating: 0, count: count)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return base64URL(Data(bytes))
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
