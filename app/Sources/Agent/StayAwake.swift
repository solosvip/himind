import Foundation
import IOKit.pwr_mgt

// 后台干长活期间不让电脑闲着睡过去（搜索第 04 张起：准备语义搜索；以后本地处理的队列也用）。照 实验/外壳验证/后台/不睡.swift。
// 只拦「闲着自动睡」，屏幕照样可以关，合盖、手动睡也照常；干完马上放开，万一忘了放、卡住了，到点系统自己收回，进程退出系统也收回。
// 用的是系统的「电源断言」，`pmset -g assertions` 能看到。
final class StayAwake: @unchecked Sendable {   // 只在创建它的那件活里用
    private var id = IOPMAssertionID(0)
    private var held = false

    /// reason 写给人看（`pmset -g assertions` 里显示；只能写英文，带中文的那里显示成空的，实测）；limit 到点系统自动放开
    init(reason: String, limit: Duration = .seconds(12 * 3600)) {
        let props: [String: Any] = [
            kIOPMAssertionTypeKey: kIOPMAssertionTypePreventUserIdleSystemSleep,
            kIOPMAssertionNameKey: reason,
            kIOPMAssertionLevelKey: kIOPMAssertionLevelOn,
            kIOPMAssertionTimeoutKey: Double(limit.components.seconds),
            kIOPMAssertionTimeoutActionKey: kIOPMAssertionTimeoutActionRelease,
        ]
        held = IOPMAssertionCreateWithProperties(props as CFDictionary, &id) == kIOReturnSuccess
    }

    func release() {
        if held { IOPMAssertionRelease(id) }
        held = false
    }

    deinit { release() }
}
