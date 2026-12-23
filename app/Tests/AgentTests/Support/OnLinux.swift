// 只在 Linux 上跑检查时有用，Mac 上这个文件是空的：把「Mac 上写 import Foundation 就有、Linux 上要另外引」的几样
// 一次引进来，整个模块都看得见，别的文件不用改。替身在 app/Linux/（说法见 LinuxGaps/CoreTypes.swift）。
#if os(Linux)
@testable import Agent
@_exported import CoreImageParts
@_exported import FoundationNetworking
@_exported import FoundationXML
@_exported import LinuxGaps

/// 测试里起的程序也要停得下来（见 Agent 的 OnLinux.swift）
typealias Process = Agent.Process

/// 照后台那份取，系统的几条线程一起取会取错（见 Agent 的 OnLinux.swift）
func NSUserName() -> String { userName() }

/// 和后台用一样的网络配置（见 Agent 的 OnLinux.swift）
extension URLSessionConfiguration {
    static var ephemeral: URLSessionConfiguration { withoutCache() }
}
#endif
