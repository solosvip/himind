// EventKit 的替身：Linux 上没有提醒事项，一律「没允许」
import Foundation
import LinuxGaps

public enum EKEntityType: Sendable { case event, reminder }
public enum EKAuthorizationStatus: Sendable { case notDetermined, denied, fullAccess }
public enum EKSourceType: Sendable { case local, calDAV }

public final class EKSource: NSObject, @unchecked Sendable {
    public let sourceType = EKSourceType.local
    public let title = ""
    public func calendars(for type: EKEntityType) -> Set<EKCalendar> { [] }
}

public final class EKCalendar: NSObject, @unchecked Sendable {
    public var title = ""
    public var source: EKSource?
    public init(for type: EKEntityType, eventStore: EKEventStore) {}
}

open class EKCalendarItem: NSObject, @unchecked Sendable {
    public let calendarItemIdentifier = ""
    public var title: String?, notes: String?, url: URL?
}
public final class EKReminder: EKCalendarItem, @unchecked Sendable {}

public struct EKReminderQuery: Sendable {}

public final class EKEventStore: @unchecked Sendable {
    public let sources: [EKSource] = []
    public init() {}
    public static func authorizationStatus(for type: EKEntityType) -> EKAuthorizationStatus { .denied }
    public func requestFullAccessToReminders() async throws -> Bool { false }
    public func predicateForIncompleteReminders(withDueDateStarting: Date?, ending: Date?, calendars: [EKCalendar]?) -> EKReminderQuery { EKReminderQuery() }
    @discardableResult
    public func fetchReminders(matching query: EKReminderQuery, completion: @escaping @Sendable ([EKReminder]?) -> Void) -> Any {
        completion(nil)
        return query
    }
    public func calendarItem(withIdentifier id: String) -> EKCalendarItem? { nil }
    public func remove(_ reminder: EKReminder, commit: Bool) throws { throw NotOnLinux("提醒事项") }
    public func saveCalendar(_ calendar: EKCalendar, commit: Bool) throws { throw NotOnLinux("提醒事项") }
    public func commit() throws { throw NotOnLinux("提醒事项") }
}

extension NSNotification.Name { public static let EKEventStoreChanged = NSNotification.Name("EKEventStoreChangedNotification") }
