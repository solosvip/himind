import Foundation
import ServiceManagement

/// 唯一会登记登录项的入口。仅正式、打包后的 himind 能调用；检查版与裸可执行文件都拒绝。
public enum BackgroundService {
    public struct Unavailable: Error, CustomStringConvertible {
        public let description: String
    }
    public struct ApprovalRequired: Error, CustomStringConvertible {
        public let description = "请在系统设置 → 通用 → 登录项与扩展中允许 himind 在后台运行"
        public init() {}
    }

    /// 系统设置的「登录项与扩展」那一页：后台要用户允许时，窗口上的按钮打开它（待定 07；外框只认这一个、和「提醒事项」那一个）
    public static let loginItemsSettings = "x-apple.systempreferences:com.apple.LoginItems-Settings.extension"

    private static func service() throws -> SMAppService {
        let plist = Bundle.main.bundleURL.appending(path: "Contents/Library/LaunchAgents/\(AppBuild.agentPlist)")
        guard AppBuild.isInstalled, FileManager.default.fileExists(atPath: plist.path) else {
            throw Unavailable(description: "仅正式安装的 himind 可以管理开机自启")
        }
        return SMAppService.agent(plistName: AppBuild.agentPlist)
    }

    /// 后台登记过开机启动没有：第一次打开 himind 时还没有（第 1 段第 36 张，先问资料库放哪）；不是正式装好的 himind 当登记过（不问）
    public static var registered: Bool {
        guard let service = try? service() else { return true }
        return service.status != .notRegistered && service.status != .notFound
    }

    public static func start() throws {
        let service = try service()
        if service.status == .requiresApproval { throw ApprovalRequired() }
        if service.status != .enabled {
            do { try service.register() } catch {
                if service.status == .requiresApproval { throw ApprovalRequired() }
                throw error
            }
        }
        if service.status == .requiresApproval { throw ApprovalRequired() }
    }

    public static func stop() async throws {
        let service = try service()
        guard service.status != .notRegistered && service.status != .notFound else { return }
        // 异步版本等旧进程确实退出，之后才允许重新登记；同步 unregister 不等待进程退出。
        try await service.unregister()
    }

    /// 叫系统马上重开后台（卡住了不回话、发信号也没退出时，待定 33）：launchctl kickstart -k，先杀掉再按启动配置开起来
    public static func kickstart() throws {
        _ = try service()
        let process = Process()
        process.executableURL = URL(filePath: "/bin/launchctl")
        process.arguments = ["kickstart", "-k", "gui/\(getuid())/\(AppBuild.agentLabel)"]
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Unavailable(description: "系统未能重新启动后台（launchctl 返回 \(process.terminationStatus)）") }
    }

    public static func restart() async throws {
        if try service().status == .requiresApproval { throw ApprovalRequired() }
        try await stop()
        try start()
    }
}
