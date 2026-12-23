import Foundation

// 按意思搜叫谁让了路以后，「搜完留多久」怎么数（本地模型统一管理第 04 张，MemoryGate 用）：平时真的等那么久；
// 检查里换成手动拨的，测试说到点才到点，不看墙上的时间（掐秒数的测试在机器忙时会偶发没过，待定第 100 张）。
struct HoldTimer: Sendable {
    /// 从现在起数一回，到点了叫 fire
    let start: @Sendable (_ fire: @escaping @Sendable () async -> Void) -> Void

    /// 等 hold 那么久
    static func after(_ hold: Duration) -> HoldTimer {
        HoldTimer { fire in
            Task {
                try? await Task.sleep(for: hold)
                await fire()
            }
        }
    }
}
