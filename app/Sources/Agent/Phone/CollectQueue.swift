import Foundation
import Shared

/// himind 自己一个一个去收的几条队（GitHubCollector，GitHub这条线第 05 张；BiliCollector，哔哩哔哩这条线第 10 张；
/// InsCollector，Instagram这条线第 08 张）共用的规矩：
/// - 一次只取一个，中间歇几秒。
/// - 对方说太快了：整队停到它说的时间，没说的一回比一回久，中间发来的排着；停到几点各自记在资料库里（Library.collectRest），后台重开也照它等。
/// - 连不上、对方自己出错：歇一会儿自己再来，越歇越久；对着同一个出错几回就不再自己试。
/// - 等 Telegram 回话的那几个，收出结果先记着，等它来拿。
struct CollectQueue: Sendable {
    /// 歇多久（秒）；检查调短
    struct Pace: Sendable {
        var gap = 3.0
        /// 对方没说过多久再来时等多久，连着几回一回比一回久
        var tooFast = [60.0, 300, 900]
        var offline = [30.0, 60, 120, 300]
        /// 对方对着同一个出错几回就不再自己试
        var givesUp = 3
    }

    enum Outcome: Equatable, Sendable {
        case saved(PluginProtocol.Status)
        /// 没收成，为什么
        case failed(String)
        /// 还排着
        case waiting
    }

    /// 整队停着：为什么、停到什么时候
    struct Rest: Sendable {
        let why: String
        let until: Date
        let wake: ContinuousClock.Instant
        /// 用户点「重试」能不能提前接着来：对方说了等到几点的不行
        let patient: Bool
    }

    let pace: Pace
    fileprivate(set) var rest: Rest?
    /// 正在取的那个地址
    private(set) var current: String?
    private var notBefore = ContinuousClock.now
    /// 连着几回太快了、连不上
    private var stumbles = 0
    /// 哪个地址让对方出错了几回
    private var errors: [String: Int] = [:]
    /// Telegram 在等结果的那几个（链接的 key），和已经出来的
    fileprivate var watched: Set<String> = []
    fileprivate var outcomes: [String: Outcome] = [:]

    init(pace: Pace) { self.pace = pace }

    /// 还要等几秒才能取下一个；不用等是 nil，停着的也就过去了
    mutating func wait() -> Double? {
        let left = max(notBefore, rest?.wake ?? notBefore) - .now
        if left > .zero { return left / .seconds(1) }
        rest = nil
        return nil
    }

    mutating func begin(_ url: String) { current = url }

    mutating func end() {
        current = nil
        notBefore = .now + .seconds(pace.gap)
    }

    mutating func went(_ url: String) { (stumbles, errors[url]) = (0, nil) }

    mutating func tell(_ key: String, _ outcome: Outcome) {
        if watched.contains(key) { outcomes[key] = outcome }
    }

    /// 上回后台退出时停着的，接着停到那时候
    mutating func hold(_ why: String, until: Date, now: Date) { stop(why, until.timeIntervalSince(now), now, patient: true) }

    /// 对方说太快了：seconds 是它说的过多少秒再来；回停到几点
    mutating func tooFast(_ why: String, _ seconds: Double?, now: Date) -> Date {
        stop(why, max(seconds ?? Self.next(pace.tooFast, stumbles), pace.gap), now, patient: true)
        return rest?.until ?? now
    }

    /// 连不上、自己这边出错：歇一会儿再来
    mutating func offline(_ why: String, now: Date) { stop(why, Self.next(pace.offline, stumbles), now, patient: false) }

    /// 对方对着这一个出错：还能再试的歇一会儿，回 true；到头了回 false
    mutating func broke(_ url: String, _ why: String, now: Date) -> Bool {
        guard again(url) else { return false }
        offline(why, now: now)
        return true
    }

    /// 对着这一个又没成一回：还能不能再试
    mutating func again(_ url: String) -> Bool {
        errors[url, default: 0] += 1
        return errors[url, default: 0] < pace.givesUp
    }

    /// 这一个不再试了
    mutating func drop(_ url: String) { errors[url] = nil }

    private mutating func stop(_ why: String, _ seconds: Double, _ now: Date, patient: Bool) {
        stumbles += 1
        rest = Rest(why: why, until: now.addingTimeInterval(seconds), wake: .now + .seconds(seconds), patient: patient)
    }

    private static func next(_ waits: [Double], _ count: Int) -> Double { waits[min(count, waits.count - 1)] }
}

/// 照上面那套规矩收的
protocol QueuedCollector: Actor {
    var queue: CollectQueue { get set }
    /// 刚记进名单了几个：去收
    func wake() async
}

extension QueuedCollector {
    /// 用户点了「重试」：这一条重新排上，整队歇着等联网的不等了
    func retry() async {
        if queue.rest?.patient == false { queue.rest = nil }
        await wake()
    }

    /// 去收，并且等这几个收出结果，最多等 limit；整队停着、到时候还没轮到的回「还排着」（Telegram 照它回话，一次发几十个不让人干等）
    func collect(_ keys: [String], within limit: Duration) async -> [CollectQueue.Outcome] {
        queue.watched.formUnion(keys)
        await wake()
        let deadline = ContinuousClock.now + limit
        while keys.contains(where: { queue.outcomes[$0] == nil }), queue.rest == nil, ContinuousClock.now < deadline, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(100))
        }
        queue.watched.subtract(keys)
        return keys.map { queue.outcomes.removeValue(forKey: $0) ?? .waiting }
    }

    /// 收件箱里这一条现在怎样；problem 是名单里记着的没收成的原因，again 是点「重试」有没有用
    func fetch(_ url: String, problem: String?, again: Bool = true) -> PhoneAPI.Fetch {
        if let problem { return .init(state: .failed, why: problem, canRetry: again) }
        if queue.current == url { return .init(state: .running) }
        if let rest = queue.rest { return .init(state: .paused, why: rest.why, until: rest.until, canRetry: !rest.patient) }
        return .init(state: .queued)
    }

    /// 整队停着的话，为什么、到几点接着
    func pause() -> (why: String, until: Date)? { queue.rest.map { ($0.why, $0.until) } }
}

extension Library {
    private static func restKey(_ source: Source) -> String { source.id + "Rest" }

    /// 对方说太快了，停到几点；没停着是 nil
    func collectRest(_ source: Source) throws -> Date? { try database.setting(Self.restKey(source)).flatMap(CoreDatabase.date(from:)) }

    func setCollectRest(_ source: Source, _ until: Date?) throws {
        try database.setSetting(Self.restKey(source), until.map(CoreDatabase.timestamp) ?? "")
    }

    /// 名单里最早发来、还没收也没出问题的那一条的地址
    func nextWaiting(_ source: Source) throws -> String? { try database.waiting.next(source) }

    func setWaitingProblem(_ url: String, _ problem: String?) throws { try database.waiting.setProblem(url, problem) }
}
