import Foundation

/// 整队停住以后多久自己再来一回
struct ComebackPace: Sendable {
    /// 接口不收、连不上的：没花钱，来得勤
    var refused: [TimeInterval] = [60, 300, 900, 1800, 3600]
    /// 连着几件没做成的：模型是答了的，每试一件都可能花钱，来得慢
    var missed: [TimeInterval] = [1, 2, 4, 8, 24].map { $0 * 3600 }
}

/// 整队停住以后自己再来（待定第 300 张；用户 2026-12-31 定：接口断一下又好了，不该一直停到他来点「重试」）。排着队问 AI 的几样共用。
/// - 停住时写清为什么；隔一会儿放一件出去试，没成就再等久一点，一直有下一回。原因留到真做成了一件才抹掉，窗口不会一会儿好一会儿坏。
/// - 连着两回都停在同一件身上的先放一边，拿别的试：别的做成了，就是它自己的事（接口按内容拒绝，说法没见过、认不出来），记在它头上，不再为它停住整队。
///   没有别的可试，就问一句不相干的（AIAsker.hello）看接口通没通，不把同一件一遍遍送过去——真是内容不让过的，送多了连账号都可能被停。
///   答得了，再给它一回，还不行就是它自己的事。
/// 几点恢复接口自己说了的（额度用完）不归这里管，各队照旧等到那一刻。
struct Comeback<Job: Sendable>: Sendable {
    private struct Doubt: Sendable {
        let job: Job, failure: AIClient.Failure
        var times = 0
    }

    private let pace: ComebackPace
    private var at: Date?
    private var times = 0
    private var doubts: [Int64: Doubt] = [:]
    private var blamed: Set<Int64> = []

    init(_ pace: ComebackPace) { self.pace = pace }

    /// 停着的还要等多少秒。上回停住以后后台重开过的，马上试一回
    func left(_ now: Date) -> TimeInterval { max(0, at?.timeIntervalSince(now) ?? 0) }
    /// 几点再试，窗口里写着；正在试的是 nil
    func next(_ now: Date) -> Date? { left(now) > 0 ? at : nil }

    /// 停住了，说不上是哪一件的事。costly：再试一回可能花钱
    mutating func stopped(costly: Bool = false, _ now: Date) {
        let waits = costly ? pace.missed : pace.refused
        at = now.addingTimeInterval(waits[min(times, waits.count - 1)])
        times += 1
    }

    /// 停在这一件上
    mutating func stopped(on job: Job, _ id: Int64, _ failure: AIClient.Failure, _ now: Date) {
        doubts[id] = Doubt(job: job, failure: failure, times: (doubts[id]?.times ?? 0) + 1)
        stopped(now)
    }

    /// 早认定是它自己的事：不为它停住整队
    func blames(_ id: Int64) -> Bool { blamed.contains(id) }

    /// 先放一边的几件
    var aside: [Int64] { doubts.filter { $0.value.times > 1 }.map(\.key) }

    /// 问了一句不相干的，接口答得了：不停了，放在一边的再各给一回，还不行就记在它们自己头上
    mutating func proved() {
        blamed.formUnion(aside)
        (at, times, doubts) = (nil, 0, [:])
    }

    /// 接口答话了：不停了。回放在一边的那几件：是它们自己不行
    mutating func over() -> [(job: Job, failure: AIClient.Failure)] {
        let guilty = doubts.filter { $0.value.times > 1 }
        (at, times, doubts) = (nil, 0, [:])
        blamed.formUnion(guilty.keys)
        return guilty.values.map { ($0.job, $0.failure) }
    }

    /// 用户换了模型、点了重试：从头来
    mutating func reset() { self = Comeback(pace) }
}
