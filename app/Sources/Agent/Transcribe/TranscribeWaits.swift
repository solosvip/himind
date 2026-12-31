import Foundation

/// 转写那一队没通以后怎么再来（待定第 300 张）。转文字、校对、翻译各问各的接口：一样歇着，另两样照做。
/// - 接口一时不通：放回队里，这一样歇一会儿再来，自己会好。
/// - 密钥、余额不行：这一个先记成没成，写着稍后自动重试；到点先拿别的试，再轮到它。别的成了、就它两回都没成的，是它自己的事，不再自己来。
/// - 视频要临时去原网站拿、没连上的：只歇这一个。
/// 只记在内存里：后台重开，排着的马上接着做。
struct TranscribeWaits: Sendable {
    typealias Job = TranscribeRecords.Job
    typealias Step = TranscribeRecords.Step

    struct Pace: Sendable {
        /// 接口没说等多久时，头几回各等多少秒
        var delays: [TimeInterval] = [30, 60, 120, 300, 600]
        /// 临时拿声音没连上的，隔多久再去
        var media: [TimeInterval] = [60, 300, 1800, 7200]
        /// 密钥、余额不行的，隔多久再试
        var comeback = ComebackPace()
        /// 一段声音很大，同一个最多自己再传几回
        var sends = 5
    }

    private struct Gate: Sendable {
        var until: Date?
        var busy = 0
        var comeback: Comeback<Job>
    }

    /// 记成没成、到点还要自己再来的
    private struct Failed: Sendable {
        /// 连着没成几回；别的成了、就它没成几回
        var times = 0, alone = 0
        /// 正等着到点
        var waits = true
    }

    private let pace: Pace
    private var gates: [Step: Gate] = [:]
    private var failed: [Job: Failed] = [:]
    private var media: [Job: (until: Date, times: Int)] = [:]

    init(_ pace: Pace = Pace()) { self.pace = pace }

    /// 眼下歇着的几样
    func steps(_ now: Date) -> Set<Step> { Set(gates.filter { ($0.value.until ?? now) > now }.keys) }
    /// 眼下歇着的几个
    func jobs(_ now: Date) -> Set<Job> { Set(media.filter { $0.value.until > now }.keys) }
    /// 没成过的：别的先试
    var doubted: Set<Job> { Set(failed.keys) }
    /// 连着两回没成、说不准是不是它自己的事：先问一句不相干的
    func doubts(_ job: Job) -> Bool { (failed[job]?.times ?? 0) > 1 }

    /// 最早什么时候又有活
    func next(_ now: Date) -> Date? { (gates.values.compactMap(\.until) + media.values.map(\.until)).filter { $0 > now }.min() }

    /// 到点了：这几个记成没成的重新排上
    mutating func due(_ now: Date) -> [Job] {
        let open = failed.filter { $0.value.waits && (gates[$0.key.step]?.until ?? now) <= now }.map(\.key)
        for job in open { failed[job]?.waits = false }
        return open
    }

    /// 接口一时不通
    mutating func busy(_ step: Step, _ failure: AIClient.Failure, _ now: Date) {
        var gate = gates[step] ?? Gate(comeback: Comeback(pace.comeback))
        gate.busy += 1
        gate.until = now.addingTimeInterval(min(failure.rests(gate.busy, pace.delays), CategoryFinder.longestWait))
        gates[step] = gate
    }

    /// 接口不收。own：刚问过一句不相干的，接口答得了。回还自己再来不来
    mutating func refused(_ job: Job, own: Bool, _ now: Date) -> Bool {
        var gate = gates[job.step] ?? Gate(comeback: Comeback(pace.comeback)), one = failed[job] ?? Failed()
        one.times += 1
        one.waits = true
        guard !own, one.alone < 2, job.step != .speech || one.times <= pace.sends else {
            failed[job] = nil
            return false
        }
        failed[job] = one
        gate.comeback.stopped(now)
        gate.until = now.addingTimeInterval(gate.comeback.left(now))
        gates[job.step] = gate
        return true
    }

    /// 声音没拿到。回还自己再来不来
    mutating func lost(_ job: Job, _ now: Date) -> Bool {
        let times = media[job]?.times ?? 0
        guard times < pace.media.count else {
            media[job] = nil
            return false
        }
        media[job] = (now.addingTimeInterval(pace.media[times]), times + 1)
        return true
    }

    /// 这一个做成了：这一样没事；还没成的几个，是别的成了、就它们没成
    mutating func passed(_ job: Job) {
        gates[job.step] = nil
        (failed[job], media[job]) = (nil, nil)
        for other in failed.keys where other.step == job.step { failed[other]?.alone += 1 }
    }

    /// 用户改了设置、又点了一个：都马上再试，从头数
    mutating func reset() {
        (gates, media) = ([:], [:])
        failed = failed.mapValues { _ in Failed() }
    }
}
