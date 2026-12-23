import Foundation

/// 原生外框核对后台版本、隔一会儿问一回后台还在不在（待定 33）；不经网页桥转发。
public struct AgentStatus: Codable, Equatable, Sendable {
    public static let path = "/v1/agent/status"
    /// 只给检查：让后台的资料库卡住几秒（后台写了 --stall-switch 才有）
    public static let stallPath = "/v1/agent/stall"
    /// 后台卡住时外框给它发这个信号：它记下各条线停在哪再退出，系统马上再开起来
    public static let stallSignal = SIGUSR1
    public let build: String
    public let today: Int
    /// 后台的进程号：外框发现它不回话时给它发 stallSignal（旧后台没有这一项）
    public let pid: Int32?

    public init(build: String, today: Int, pid: Int32? = ProcessInfo.processInfo.processIdentifier) {
        self.build = build
        self.today = today
        self.pid = pid
    }
}

public enum AppBuild {
    public static let bundleID = "com.suxingxing.himind"
    /// 后台在系统里登记的名字（启动配置里的 Label）
    public static let agentLabel = bundleID + ".agent"
    public static let agentPlist = agentLabel + ".plist"
    /// 外框和后台读取同一个、受签名保护的打包标识。
    public static var current: String { Bundle.main.object(forInfoDictionaryKey: "HimindBuild") as? String ?? "development" }
    public static var isInstalled: Bool { Bundle.main.bundleIdentifier == bundleID }
}
