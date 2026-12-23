import Foundation

/// 外框的检查里「等到某件事发生」最多等多久，全用这一份；为什么放这么宽、怎么写、怎么验真坏了查得出（HIMIND_PATIENCE=0），见 AgentTests/Support/Patience.swift
struct Patience: Sequence, IteratorProtocol {
    static let seconds = ProcessInfo.processInfo.environment["HIMIND_PATIENCE"].flatMap(Double.init) ?? 120
    /// 没等到时写进报错里的那句
    static var ranOut: String { "等了 \(Int(seconds)) 秒还没等到" }

    private let deadline = ContinuousClock.now + .seconds(Patience.seconds)

    func next() -> Void? { ContinuousClock.now < deadline ? () : nil }
}
