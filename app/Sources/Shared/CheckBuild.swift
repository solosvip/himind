import Foundation

// 检查版 himind（工具/打包应用.sh 检查版）：应用编号和用户在用的 himind 分开。里面的外框、后台都是正式那一份程序，
// 只靠检查脚本给的参数（空端口、临时资料库）和用户的分开；这里再兜一层：检查版里不许连正式的端口、开正式的资料库，
// 万一有人直接双击打开留在 /tmp 里的检查版，它也碰不到用户的东西。
public enum CheckBuild {
    public static let bundleID = "com.suxingxing.himind.check"

    /// 正在跑的这个程序是不是装在检查版里（外框、后台都在 Contents/MacOS 里，认的是同一个应用编号）
    public static var isRunning: Bool { Bundle.main.bundleIdentifier == bundleID }

    public struct Refused: Error, CustomStringConvertible {
        public let description: String
    }

    /// 检查版里用到正式的端口（或正式的资料库）时报错
    public static func guardAgainstUserData(port: UInt16, sharingPort: UInt16 = 0, usesUserLibrary: Bool = false, isCheckBuild: Bool = isRunning) throws {
        guard isCheckBuild else { return }
        if port == LocalEndpoint.defaultPort { throw Refused(description: "检查版 himind 不连正式的端口 \(LocalEndpoint.defaultPort)，要写上检查用的端口") }
        if sharingPort == LocalEndpoint.sharingPort {
            throw Refused(description: "检查版 himind 不开正式的共享端口 \(LocalEndpoint.sharingPort)，要写上检查用的端口")
        }
        if usesUserLibrary { throw Refused(description: "检查版 himind 不开正式的资料库，要写上临时资料库") }
    }
}
