import Foundation
import Synchronization
@testable import Agent

/// 检查里手动拨的「搜完留多久」（待定第 100 张）：后台每留一回记一笔，测试说到点才到点，不看墙上的时间——
/// 机器忙时「睡几秒再看」会睡过头、头一回留的提前满了，测的就不是想测的那一刻。
final class ManualHold: Sendable {
    private let pending = Mutex<[@Sendable () async -> Void]>([])

    /// 交给后台的：留一回就记一笔，不自己到点
    var timer: HoldTimer {
        HoldTimer { fire in self.pending.withLock { $0.append(fire) } }
    }

    /// 还没到点的有几回
    var count: Int { pending.withLock { $0.count } }

    /// 最近留的那一回之前的都到点（后来又搜过：头一回的留满了，后来那回的还没满）
    func expireAllButLatest() async {
        let due = pending.withLock { all in
            let due = Array(all.dropLast())
            all = Array(all.suffix(1))
            return due
        }
        for fire in due { await fire() }
    }

    /// 都到点
    func expireAll() async {
        let due = pending.withLock { all in
            defer { all = [] }
            return all
        }
        for fire in due { await fire() }
    }

    /// work 做完之前，留一回就到点一回。不带 wait 搜时那一句在后台算，机器忙时测试拨的时候它还没算完，
    /// 算完又从头留一回（MemoryGate.searched）；只拨一次的话这一回永远不满，转文字一直等（待定第 106 张）
    func expireAll(until work: @escaping @Sendable () async -> Void) async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await work() }
            group.addTask {
                while !Task.isCancelled {
                    await self.expireAll()
                    try? await Task.sleep(for: .milliseconds(50))
                }
            }
            await group.next()
            group.cancelAll()
        }
    }
}
