import EventKit
import Foundation
import Shared

// 提醒事项里的「himind」列表（PhoneAPI.listName）：iPhone 的快捷指令往里加一条，iCloud 同步到这台 Mac，后台收下就删掉。
// 从前走 iCloud 云盘里的小文件，iPhone 什么时候上传没个准（几秒到十分钟），提醒事项一记就传，用户在自己手机上试过才换的（2026-12-14）。
// 只看自己这个列表，别的列表一条都不读。列表没有就在 iCloud 账号里建一个：只在这台 Mac 上的列表，手机看不到。
actor RemindersList {
    private let name: String
    private var opened: EKEventStore?

    init(name: String) { self.name = name }

    static func system(name: String = PhoneAPI.listName) -> PhoneList {
        let list = RemindersList(name: name)
        return PhoneList(entries: { try await list.entries() }, remove: { try await list.remove($0) }, changes: { changes() })
    }

    func entries() async throws -> [PhoneList.Entry] {
        let store = try await open()
        let wanted = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: try lists(in: store))
        return await withCheckedContinuation { answer in
            store.fetchReminders(matching: wanted) { found in
                answer.resume(returning: (found ?? []).map { one in
                    let texts = [one.title, one.notes, one.url?.absoluteString].compactMap(\.self)
                    return PhoneList.Entry(id: one.calendarItemIdentifier, text: texts.joined(separator: "\n"))
                })
            }
        }
    }

    func remove(_ entries: [PhoneList.Entry]) async throws {
        let store = try await open()
        for one in entries {
            guard let reminder = store.calendarItem(withIdentifier: one.id) as? EKReminder else { continue }
            try store.remove(reminder, commit: false)
        }
        try store.commit()
    }

    /// 拿到权限再开：先开好、后给的权限，原来那个 EKEventStore 里还是空的
    private func open() async throws -> EKEventStore {
        if let opened, EKEventStore.authorizationStatus(for: .reminder) == .fullAccess { return opened }
        opened = nil
        guard try await EKEventStore().requestFullAccessToReminders() else { throw PhoneList.Problem.denied }
        let store = EKEventStore()
        opened = store
        return store
    }

    /// 两台设备各建过一个时会有同名的两个，都看
    private func lists(in store: EKEventStore) throws -> [EKCalendar] {
        guard let cloud = store.sources.first(where: { $0.sourceType == .calDAV && $0.title == "iCloud" }) else { throw PhoneList.Problem.noICloud }
        let mine = cloud.calendars(for: .reminder).filter { $0.title == name }
        if !mine.isEmpty { return Array(mine) }
        let list = EKCalendar(for: .reminder, eventStore: store)
        list.title = name
        list.source = cloud
        try store.saveCalendar(list, commit: true)
        return [list]
    }

    private static func changes() -> AsyncStream<Void> {
        AsyncStream { stream in
            let watch = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: nil, queue: nil) { _ in stream.yield() }
            nonisolated(unsafe) let watching = watch
            stream.onTermination = { _ in NotificationCenter.default.removeObserver(watching) }
        }
    }
}
