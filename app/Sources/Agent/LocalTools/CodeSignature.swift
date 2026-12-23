import Foundation
import Security

// 核对一个程序是不是官方原版（本机 AI 工具第 03 张）：苹果签名有效（文件一个字节没被改过），签名的开发者是那一家。
// 只读文件，不运行它；冒名的、改过的、没签名的都不过。
enum CodeSignature {
    /// 签名的开发者编号（Team ID）是 team 的 Developer ID 签名
    static func requirement(team: String) -> String {
        "anchor apple generic and certificate leaf[subject.OU] = \"\(team)\""
    }

    /// 文件的签名有效、满足 requirement（苹果的写法，比如 requirement(team:)）
    static func satisfies(_ file: URL, _ requirement: String) -> Bool {
        var code: SecStaticCode?
        var needed: SecRequirement?
        guard SecStaticCodeCreateWithPath(file as CFURL, [], &code) == errSecSuccess, let code,
              SecRequirementCreateWithString(requirement as CFString, [], &needed) == errSecSuccess, let needed else { return false }
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSStrictValidate)
        return SecStaticCodeCheckValidityWithErrors(code, flags, needed, nil) == errSecSuccess
    }
}
