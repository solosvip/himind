import Foundation

/// 检查里「等到某件事发生」最多等多久，全用这一份；就是等后台回话的那个数（TestAgent.swift 的 RawHTTP.patience），改那一处就够。
/// 外框的检查另有一份（ShellTests/Support/Patience.swift）。
///
/// 只是耐心，没有检查拿它判快慢：等到了马上往下走，放宽不拖慢过得了的，真坏了的晚一点报。原来各写各的，短的 1 秒、长的 30 秒；
/// 2026-12-23 二十来个窗口同时干活，CI 虚拟机只分到不到一个核，一轮「应用」17 处没过，多半是没等到，不是真坏了（v0.4.675）。
///
///     for _ in Patience() { guard 还没好 else { break }; try await Task.sleep(for: .milliseconds(10)) }
///
/// 别写成 for _ in Patience() where 还没好：好了以后那种写法只是一圈圈跳过，空转到时间用完
struct Patience: Sequence, IteratorProtocol {
    /// 放宽以后真坏了还查得出来没有，这样验：HIMIND_PATIENCE=0 再跑，一下都不等，靠等的那些应该当场没过。
    /// 还过得了的要看一眼：要么那件事问的时候就已经成了，要么等完没有核对，真坏了也不报
    static let seconds = ProcessInfo.processInfo.environment["HIMIND_PATIENCE"].flatMap(Double.init) ?? RawHTTP.patience
    /// 没等到时写进报错里的那句
    static var ranOut: String { "等了 \(Int(seconds)) 秒还没等到" }
    /// 同一个数，给要 Duration 的地方（跑一个程序最多等多久）和「没有一直等下去」那种核对用
    static var limit: Duration { .seconds(seconds) }
    /// 假装卡住的程序睡多少秒。看「卡住了会被停掉」的检查这么写：假的睡 stuck 秒，核对 limit 之内就完了。没停掉它的要等它自己睡醒，
    /// 一定超过 limit；停掉了的，机器再忙也远不到。原来假的只睡 30 秒、核对 10 秒之内，忙起来好好的也超过 10 秒（v0.4.675）
    static let stuck = 300

    /// 时限本身就是要看的东西时用（几秒没动静算卡住、开头几秒太慢算慢）：机器忙，好好的那个也会慢过时限，分不清是慢还是坏。
    /// 从短的时限试起，没过就放长再来，哪一回过了就算过；真坏了的，放多长都过不了。
    /// body 拿到这一回放长几倍，回 nil 是过了，没过回哪里不对；四回都没过就回最后一回说的
    static func stretching(_ body: (_ times: Double) async throws -> String?) async rethrows -> String? {
        var wrong: String?
        for times in [1.0, 3, 9, 27] {
            wrong = try await body(times)
            if wrong == nil { return nil }
        }
        return wrong
    }

    private let deadline = ContinuousClock.now + .seconds(Patience.seconds)

    func next() -> Void? { ContinuousClock.now < deadline ? () : nil }
}
