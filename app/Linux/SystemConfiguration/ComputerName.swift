// SystemConfiguration 的替身：问不到「这台 Mac 叫什么」，应用自己会换成主机名
import LinuxGaps

public func SCDynamicStoreCopyComputerName(_ store: UnsafeRawPointer?, _ encoding: UnsafeMutablePointer<UInt32>?) -> CFString? { nil }
