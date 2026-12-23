// UserNotifications 的替身：Linux 上发不了通知，一律当成用户没允许
import LinuxGaps

public struct UNAuthorizationOptions: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let alert = UNAuthorizationOptions(rawValue: 1), sound = UNAuthorizationOptions(rawValue: 2)
}

public final class UNMutableNotificationContent: @unchecked Sendable {
    public var title = "", body = ""
    public init() {}
}

public final class UNNotificationTrigger: Sendable {}
public final class UNNotificationRequest: Sendable {
    public init(identifier: String, content: UNMutableNotificationContent, trigger: UNNotificationTrigger?) {}
}

public final class UNUserNotificationCenter: Sendable {
    public static func current() -> UNUserNotificationCenter { UNUserNotificationCenter() }
    public func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool { false }
    public func add(_ request: UNNotificationRequest) async throws { throw NotOnLinux("通知") }
}
