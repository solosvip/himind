// ServiceManagement 的替身：Linux 上没有开机自启，一律「没登记过」
import LinuxGaps

public final class SMAppService: Sendable {
    public enum Status: Sendable { case notRegistered, enabled, requiresApproval, notFound }
    public var status: Status { .notFound }
    public static func agent(plistName: String) -> SMAppService { SMAppService() }
    public func register() throws { throw NotOnLinux("开机自启") }
    public func unregister() async throws { throw NotOnLinux("开机自启") }
}
