import Foundation
@preconcurrency import UserNotifications

// 自动备份好久没备份成时发的系统通知（第 1 段第 29 张工单）。装好的 himind（用户的资料库）用系统的通知中心，
// 头一回要发时系统问用户让不让 himind 发通知；不让也没关系，设置里那一行照样标黄。检查版、检查里不发。
protocol BackupNotifier: Sendable {
    func notify(title: String, body: String) async
}

/// 检查版、检查里：不发
struct SilentNotifier: BackupNotifier {
    func notify(title: String, body: String) async {}
}

/// 装好的 himind：系统的通知中心（后台在 himind.app 里，通知上写的是 himind）
struct SystemNotifier: BackupNotifier {
    func notify(title: String, body: String) async {
        let center = UNUserNotificationCenter.current()
        do {
            guard try await center.requestAuthorization(options: [.alert, .sound]) else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            try await center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
        } catch {
            AgentLog.write("备份的通知没发出去：\(error)")
        }
    }
}
