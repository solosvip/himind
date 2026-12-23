import Darwin
import Foundation
import Shared

// 叫卡住的后台重来（AgentPulse 发现它不回话时，待定 33）：
// 1. 先给它发信号：它自己那条盯着的线还活着，自己查一遍，真卡住了就记下卡在哪、各条线停在哪，再退出，系统照 KeepAlive 马上再开起来；
//    没卡住的（窗口这边忙得没看到回话）不退，接着干活。
// 2. 等 wait 还没回话（信号没接住，或者退了没人开）：正式装好的叫系统强制重开（launchctl kickstart -k）。
//    检查版没登记自启，到这一步就停，由检查自己再开。
//    到了时候最后那一问说不准的（电脑太忙，没发出去），接着问到说得准为止：问都没问到就强制重开，会把刚开好的又关掉（待定 207）。
// 进程号是上回后台自己说的；发信号前先核对这个进程真是 himind 应用里的后台，免得进程号被别的程序接着用了、把别人的程序关掉。
// 认不认、发信号、叫系统重开三样检查里换成假的（AgentRescueTests），正式的用下面的默认。
enum AgentRescue {
    struct Hands {
        var isAgent: @MainActor (Int32) -> Bool = { AgentRescue.isAgent($0) }
        var signal: @MainActor (Int32) -> Void = { _ = kill($0, AgentStatus.stallSignal) }
        var kickstart: @Sendable () throws -> Void = { try BackgroundService.kickstart() }
    }

    /// wait：发了信号等它回来多久；every：等的时候隔多久问一回
    @MainActor
    static func run(pid: Int32?, managed: Bool, wait: Duration = .seconds(20), every: Duration = .seconds(1),
                    ask: @MainActor () async -> AgentPulse.Answer, hands: Hands = Hands()) async {
        if let pid, hands.isAgent(pid) { hands.signal(pid) }
        let deadline = ContinuousClock.now + wait
        var last = AgentPulse.Answer.unsure
        while ContinuousClock.now < deadline || last == .unsure {
            if Task.isCancelled { return }
            try? await Task.sleep(for: every)
            last = await ask()
            if case .alive = last { return }
        }
        guard managed else { return }
        let kickstart = hands.kickstart
        await Task.detached {
            do { try kickstart() } catch {
                FileHandle.standardError.write(Data("himind 外框：后台卡住了，系统没能重开它：\(error)\n".utf8))
            }
        }.value
    }

    /// 这个进程是不是这个 himind 应用里带的后台（Contents/MacOS/Agent）
    static func isAgent(_ pid: Int32, bundle: URL = Bundle.main.bundleURL) -> Bool {
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return false }
        // 系统给的是实际路径（/tmp 这种替身已经换成 /private/tmp），两边都换成实际路径再比
        let path = String(cString: buffer)
        return URL(filePath: path).resolvingSymlinksInPath() == bundle.appending(path: "Contents/MacOS/Agent").resolvingSymlinksInPath()
    }
}
