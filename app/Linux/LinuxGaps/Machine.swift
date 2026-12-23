// 问这台机器的几样：内存真问（/proc），电源、别睡着、机器编号 Linux 上没有，照「插着电、没拿到」回。
// Swift 的模块不能分小模块（IOKit.ps），所以 IOKit、Darwin 那两个文件夹是空壳，名字都放在这里。
import Foundation
import Glibc

public typealias integer_t = Int32
public typealias mach_msg_type_number_t = UInt32
public typealias task_flavor_t = UInt32
public let KERN_SUCCESS: Int32 = 0
public let HOST_VM_INFO64: Int32 = 4
public let TASK_VM_INFO: Int32 = 22
public let mach_task_self_: UInt32 = 0

public struct vm_statistics64 {
    public var free_count: UInt32 = 0, inactive_count: UInt32 = 0, speculative_count: UInt32 = 0
    public init() {}
}
public typealias vm_statistics64_data_t = vm_statistics64

public struct task_vm_info_data_t {
    public var phys_footprint: UInt64 = 0
    public init() {}
}

public func mach_host_self() -> UInt32 { 0 }

/// 能腾出来的内存，折成几页，都记在 free_count 里
public func host_statistics64(_ host: UInt32, _ flavor: Int32, _ out: UnsafeMutablePointer<integer_t>,
                              _ count: UnsafeMutablePointer<mach_msg_type_number_t>) -> Int32 {
    guard let bytes = kilobytes("MemAvailable:", in: "/proc/meminfo") else { return -1 }
    UnsafeMutableRawPointer(out).storeBytes(of: UInt32(clamping: bytes / Int64(getpagesize())), as: UInt32.self)
    return KERN_SUCCESS
}

/// 这个进程占了多少内存
public func task_info(_ task: UInt32, _ flavor: task_flavor_t, _ out: UnsafeMutablePointer<integer_t>,
                      _ count: UnsafeMutablePointer<mach_msg_type_number_t>) -> Int32 {
    guard let bytes = kilobytes("VmRSS:", in: "/proc/self/status") else { return -1 }
    UnsafeMutableRawPointer(out).storeBytes(of: UInt64(bytes), as: UInt64.self)
    return KERN_SUCCESS
}

private func kilobytes(_ name: String, in file: String) -> Int64? {
    let text = (try? String(contentsOfFile: file, encoding: .utf8)) ?? ""
    return text.split(separator: "\n").first { $0.hasPrefix(name) }?.split(separator: " ").compactMap { Int64($0) }.first.map { $0 * 1024 }
}

/// Mac 上「拿到以后归谁管」的那层包装，这里只是把值交出来
public struct Handed {
    let value: Any
    public func takeRetainedValue() -> CFTypeRef { value }
    public func takeUnretainedValue() -> CFString { value as? String ?? "" }
}

public let kIOMainPortDefault: UInt32 = 0
public func IOServiceMatching(_ name: String) -> CFDictionary? { nil }
public func IOServiceGetMatchingService(_ port: UInt32, _ matching: CFDictionary?) -> UInt32 { 0 }
@discardableResult public func IOObjectRelease(_ object: UInt32) -> Int32 { 0 }
public func IORegistryEntryCreateCFProperty(_ entry: UInt32, _ key: CFString, _ allocator: CFAllocator?, _ options: UInt32) -> Handed? { nil }

public let kIOPSBatteryPowerValue = "Battery Power"
public func IOPSCopyPowerSourcesInfo() -> Handed? { nil }
public func IOPSGetProvidingPowerSourceType(_ info: CFTypeRef) -> Handed? { nil }

public typealias IOPMAssertionID = UInt32
public let kIOPMAssertionTypeKey = "AssertType"
public let kIOPMAssertionNameKey = "AssertName"
public let kIOPMAssertionLevelKey = "AssertLevel"
public let kIOPMAssertionTimeoutKey = "TimeoutSeconds"
public let kIOPMAssertionTimeoutActionKey = "TimeoutAction"
public let kIOPMAssertionTypePreventUserIdleSystemSleep = "PreventUserIdleSystemSleep"
public let kIOPMAssertionTimeoutActionRelease = "TimeoutActionRelease"
public let kIOPMAssertionLevelOn = 255
public let kIOReturnSuccess: Int32 = 0
public func IOPMAssertionCreateWithProperties(_ properties: CFDictionary, _ id: UnsafeMutablePointer<IOPMAssertionID>) -> Int32 { -1 }
@discardableResult public func IOPMAssertionRelease(_ id: IOPMAssertionID) -> Int32 { 0 }
