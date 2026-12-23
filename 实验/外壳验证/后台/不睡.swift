import Foundation
import IOKit.pwr_mgt

// 后台干活期间不让电脑闲着睡过去（屏幕照样可以关，合盖、手动睡也照常）：干完马上放开；
// 万一忘了放、或者卡住了，到点系统自己收回。用的是系统的「电源断言」，`pmset -g assertions` 能看到，进程退出系统也会收回。

final class StayAwake {
    private var id = IOPMAssertionID(0)
    private var held = false

    /// reason 写给人看（`pmset -g assertions` 里显示；只能写英文，带中文的名字那里显示成空的，实测）；limit 到点系统自动放开
    init(reason: String, limit: Duration) {
        let props: [String: Any] = [
            kIOPMAssertionTypeKey: kIOPMAssertionTypePreventUserIdleSystemSleep,   // 只拦「闲着自动睡」，不拦关屏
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
