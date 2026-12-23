import CoreGraphics
import Foundation
import IOKit.ps

// 这台电脑现在怎样（第 1 段第 29 张工单，自动备份看的）：多久没人动键盘鼠标、插没插电。读系统的，不要什么权限；检查里换成假的。
enum MachineState {
    /// 现在的样子：时间用资料库的时钟（检查里是假的）
    static func live(now: @escaping @Sendable () -> Date) -> @Sendable () -> BackupSchedule.Machine {
        { BackupSchedule.Machine(now: now(), idle: idle(), onPower: onPower()) }
    }

    /// 多久没人动键盘、鼠标、触控板了（秒）
    static func idle() -> TimeInterval {
        // ~0 是「随便哪种输入」（kCGAnyInputEventType）
        guard let any = CGEventType(rawValue: ~0) else { return 0 }
        return max(CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: any), 0)
    }

    /// 插着电；读不出来（台式机没有电池）算插着
    static func onPower() -> Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let source = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() else { return true }
        return (source as String) != kIOPSBatteryPowerValue
    }
}
