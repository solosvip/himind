import Foundation
@testable import Agent

/// 假的提醒事项「himind」列表：检查往里放，后台收下就没了；能演系统不让读、iCloud 没开
final class FakePhoneList: @unchecked Sendable {
    private let lock = NSLock()
    private var kept: [PhoneList.Entry] = []
    private var fault: PhoneList.Problem?
    private var looked = 0
    private var bells: [AsyncStream<Void>.Continuation] = []

    /// 现在还列着的
    var texts: [String] { lock.withLock { kept.map(\.text) } }
    /// 后台看过几眼
    var looks: Int { lock.withLock { looked } }
    var problem: PhoneList.Problem? {
        get { lock.withLock { fault } }
        set { lock.withLock { fault = newValue } }
    }

    /// 手机上记了一条；ring 写 false 是系统没说有变动
    func put(_ text: String, ring: Bool = true) {
        let bells = lock.withLock {
            kept.append(.init(id: UUID().uuidString, text: text))
            return self.bells
        }
        if ring { bells.forEach { $0.yield() } }
    }

    var list: PhoneList {
        PhoneList(
            entries: { [self] in
                try lock.withLock {
                    looked += 1
                    if let fault { throw fault }
                    return kept
                }
            },
            remove: { [self] gone in lock.withLock { kept.removeAll { one in gone.contains { $0.id == one.id } } } },
            changes: { [self] in AsyncStream { bell in lock.withLock { bells.append(bell) } } }
        )
    }
}
