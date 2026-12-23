import Foundation

// 按电脑的时区（检查里固定成上海）把时间写成给人看的样子：文件夹名用到天，内容.md 用到分钟
enum LocalTime {
    /// 「2026-10-22」
    static func day(_ date: Date, _ timeZone: TimeZone) -> String {
        let parts = components(date, timeZone)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// 「2026-10-22 16:00」
    static func minute(_ date: Date, _ timeZone: TimeZone) -> String {
        let parts = components(date, timeZone)
        return day(date, timeZone) + String(format: " %02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }

    /// 「2026年10月22日 16:00」（公众号页面上标题下面那一行的写法）
    static func wechat(_ date: Date, _ timeZone: TimeZone) -> String {
        let parts = components(date, timeZone)
        return "\(parts.year ?? 0)年\(parts.month ?? 0)月\(parts.day ?? 0)日" + String(format: " %02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }

    private static func components(_ date: Date, _ timeZone: TimeZone) -> DateComponents {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
    }
}
