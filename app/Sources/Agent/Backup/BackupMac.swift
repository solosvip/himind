import CryptoKit
import Foundation
import IOKit
import SystemConfiguration

// 这份备份是哪台 Mac 写的（备份整理第 02 张）：换了新 Mac、旧的还在备份时，两台往同一个位置写同一个资料库，靠它分清。
// 编号从这台 Mac 的硬件编号算出来，不存进资料库：资料库还原到新 Mac 会跟着走，存进去两台就一样了。
// 名字是「系统设置 › 通用 › 关于本机」里的电脑名，只给人看（备份页问「「MacBook Pro」还在用吗？」、还原时挑哪台）。
struct BackupMac: Equatable, Sendable {
    let id: String
    let name: String

    private static let tagPrefix = "mac:"

    /// 打在每份备份上的标签：mac:<编号>:<电脑名>。restic 照逗号拆标签，名字里的逗号换成空格
    var tag: String { Self.tagPrefix + id + ":" + name.replacingOccurrences(of: ",", with: " ") }

    /// 一份备份上「是哪台写的」那个标签；升级前备份的、留存版本没有，是 nil
    static func tag(of tags: [String]?) -> String? { tags?.first { $0.hasPrefix(tagPrefix) } }

    /// 一份备份是哪台写的；升级前备份的没有这个标签，是 nil
    static func of(_ tags: [String]?) -> BackupMac? {
        guard let tag = tag(of: tags) else { return nil }
        let rest = tag.dropFirst(tagPrefix.count)
        guard let colon = rest.firstIndex(of: ":") else { return nil }
        return BackupMac(id: String(rest[..<colon]), name: String(rest[rest.index(after: colon)...]))
    }

    /// 这台
    static let this: BackupMac = {
        let hardware = platformUUID() ?? ProcessInfo.processInfo.hostName
        let id = SHA256.hash(data: Data(hardware.utf8)).prefix(6).map { String(format: "%02x", $0) }.joined()
        let name = (SCDynamicStoreCopyComputerName(nil, nil) as String?) ?? Host.current().localizedName ?? "Mac"
        return BackupMac(id: id, name: name)
    }()

    /// 硬件编号（系统信息里的「硬件 UUID」）
    private static func platformUUID() -> String? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        return IORegistryEntryCreateCFProperty(service, "IOPlatformUUID" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String
    }
}
