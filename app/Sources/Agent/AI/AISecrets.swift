import Foundation
import Security

// AI 模型的密钥（第 1 段第 22 张工单）：只存在这台 Mac 的钥匙串里，不写进资料库、不跟着备份走（换新 Mac 要重填）。
// 一个模型一条「通用密码」，在「钥匙串访问」里叫「himind AI 模型密钥」，账户名是模型的 id。
// 正式版、检查版、裸跑的后台各用各的一组（服务名带应用编号）：检查碰不到用户 himind 存的密钥。
// Telegram 机器人的口令（第 26 张工单）也用它存，另一组：「himind Telegram 机器人口令」，账户名是 TelegramBot.account。
// 备份密码（第 27 张工单）、看 GitHub 星标用的只读钥匙（GitHub这条线第 07 张）也是，各一组。
protocol AISecrets: Sendable {
    func key(for id: String) throws -> String?
    /// 有没有（只看有没有这一条，不读密钥本身：签名换了也不会弹窗问用户）
    func hasKey(for id: String) throws -> Bool
    func setKey(_ key: String, for id: String) throws
    /// 没有也不算错
    func removeKey(for id: String) throws
}

struct KeychainSecrets: AISecrets {
    let service: String
    /// 在「钥匙串访问」里叫什么
    var label = "himind AI 模型密钥"

    /// 跟着这个程序的应用编号：正式版 com.suxingxing.himind、检查版 com.suxingxing.himind.check；裸跑的（swift build 出来的）没有编号，另用一组
    static var live: KeychainSecrets {
        KeychainSecrets(service: "\(Bundle.main.bundleIdentifier ?? "com.suxingxing.himind.bare").ai-model-keys")
    }

    /// Telegram 机器人的口令那一组
    static var telegram: KeychainSecrets {
        KeychainSecrets(service: "\(Bundle.main.bundleIdentifier ?? "com.suxingxing.himind.bare").telegram-bot", label: "himind Telegram 机器人口令")
    }

    /// 看 GitHub 星标用的只读钥匙那一组（GitHub这条线第 07 张）：账户名是 StarFollower.account
    static var gitHubStars: KeychainSecrets {
        KeychainSecrets(service: "\(Bundle.main.bundleIdentifier ?? "com.suxingxing.himind.bare").github-stars", label: "himind GitHub 只读密钥")
    }

    /// 备份密码那一组（第 27 张工单）：账户名是 Backups.account
    static var backup: KeychainSecrets {
        KeychainSecrets(service: "\(Bundle.main.bundleIdentifier ?? "com.suxingxing.himind.bare").backup", label: "himind 备份密码")
    }

    /// 语音识别服务的密钥那一组（视频转文字第 01 张）：账户名是 SpeechSettings.account
    static var transcribe: KeychainSecrets {
        KeychainSecrets(service: "\(Bundle.main.bundleIdentifier ?? "com.suxingxing.himind.bare").transcribe", label: "himind 语音识别密钥")
    }

    /// ChatGPT 订阅的登录那一组（本机 AI 工具第 05 张）：账户名见 ChatGPTVault
    static var chatgpt: KeychainSecrets {
        KeychainSecrets(service: "\(Bundle.main.bundleIdentifier ?? "com.suxingxing.himind.bare").chatgpt", label: "himind ChatGPT 登录")
    }

    /// 共享给本机其他程序时每个程序的钥匙那一组（docs/adr/0018）：账户名是程序的编号（ModelSharing）
    static var programs: KeychainSecrets {
        KeychainSecrets(service: "\(Bundle.main.bundleIdentifier ?? "com.suxingxing.himind.bare").program-keys", label: "himind 本机程序钥匙")
    }

    struct Failure: Error, CustomStringConvertible {
        let status: OSStatus
        var description: String {
            let said = SecCopyErrorMessageString(status, nil).map { $0 as String } ?? ""
            return "钥匙串返回错误 \(status)\(said.isEmpty ? "" : "：\(said)")"
        }
    }

    private func query(_ id: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: id]
    }

    func key(for id: String) throws -> String? {
        var query = query(id)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var found: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &found)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = found as? Data else { throw Failure(status: status) }
        return String(decoding: data, as: UTF8.self)
    }

    func hasKey(for id: String) throws -> Bool {
        var query = query(id)
        query[kSecReturnAttributes as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var found: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &found)
        if status == errSecItemNotFound { return false }
        guard status == errSecSuccess else { throw Failure(status: status) }
        return true
    }

    func setKey(_ key: String, for id: String) throws {
        let data = Data(key.utf8)
        let updated = SecItemUpdate(query(id) as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if updated == errSecSuccess { return }
        guard updated == errSecItemNotFound else { throw Failure(status: updated) }
        var add = query(id)
        add[kSecValueData as String] = data
        add[kSecAttrLabel as String] = label
        let added = SecItemAdd(add as CFDictionary, nil)
        guard added == errSecSuccess else { throw Failure(status: added) }
    }

    func removeKey(for id: String) throws {
        let status = SecItemDelete(query(id) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Failure(status: status) }
    }
}
