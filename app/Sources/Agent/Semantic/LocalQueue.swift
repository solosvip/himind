import Foundation
import Shared

// 本地处理队列（搜索第 06 张，主规格「本地处理队列」，设置「本地处理」那一页）：语义搜索要算、又不急的什么时候算——
// 导入的旧推文、打开语义搜索以前存的、马上算没算成的。新存的不归这里管：SemanticWorker 一直先算马上要算的，没有了才来问这里。
// - 什么时候处理：只在夜里（默认 23:00～08:00）/ 马上 / 电脑空闲时（10 分钟没人动键盘鼠标，和自动备份一样）；只在插电时（默认勾着）；慢速（每条之间歇一下）。
// - 点「现在开始」：不管时段、插没插电，一直算到算完或点暂停。点「暂停」：算完手上这条就停（在算新存的也停，还没算的留到不急的；之后新存的照旧马上算），到下一个时段开头再接着
//   （只在夜里的是下一晚，电脑空闲时的是下回空下来）；「马上」的没有下一个时段，一直停着，等再点「现在开始」。
// - 一条算不成（向量服务出错）：这条排到不急的最后，隔 retryAfter 再试，不一条接一条地撞。
// - 补队伍：核心库里有内容、没算过也没排着的排进来，一小段一小段来（中间收件、取列表照常）；打开语义搜索、后台开起来、每回时段开始时补。
// - 找接口算的（待定第 303 张）：不占这台电脑，时段、插电、慢速都不管，有就算；点了「暂停」停到再点「立即开始」。一时没问通的歇到几点看 VectorRest。
// - 每分钟看一回（时钟、这台电脑怎样由外面给，检查里是假的），能算了就按语义搜索的门铃。算不急的期间电脑不睡（SemanticWorker 拿着 StayAwake）。
actor LocalQueue {
    /// 记在核心库的设置里（跟着资料库走）
    struct Stored: Codable, Sendable, Equatable {
        var mode: LocalModelAPI.Mode = .night
        var from = "23:00"
        var to = "08:00"
        var plug = true
        var slow = false
        /// 点了「暂停」：到下一个时段开头清掉
        var paused = false
        /// 点了「现在开始」：不管时段，算完或点暂停清掉
        var startedNow = false
    }

    /// 补队伍一回看多少条
    static let topUpChunk = 2000
    /// 算不成以后隔多久再试
    static let retryAfter: TimeInterval = 600
    /// 量一条几秒时看最近几条
    static let measured = 20

    private let library: Library
    private let setup: SemanticSetup
    private let machine: @Sendable () -> BackupSchedule.Machine
    private let calendar: Calendar
    private let every: Duration
    /// 慢速时每条之间歇多久
    private let slowPause: Duration
    private var loop: Task<Void, Never>?
    private var topping: Task<Void, Never>?
    /// 补到第几回了
    private var toppings = 0
    /// 上回看时找谁算（不能用是 nil）、在不在时段里（后台刚开起来还没看过是 nil：这时在时段里不算「时段开头」，点过的暂停不清掉）
    private var wasMaker: String?
    private var wasOpen: Bool?
    private var retryAt: Date?
    /// SemanticWorker 正在算（新存的、不急的都算）；awake 是它拿着 StayAwake；pausing 是点了「暂停」、手上那条还没算完
    private var working = false
    private var awake = false
    private var pausing = false
    /// 最近几条各花了几秒
    private var seconds: [Double] = []

    init(library: Library, setup: SemanticSetup, machine: @escaping @Sendable () -> BackupSchedule.Machine, calendar: Calendar,
         every: Duration = .seconds(60), slowPause: Duration = .seconds(3)) {
        self.library = library
        self.setup = setup
        self.machine = machine
        self.calendar = calendar
        self.every = every
        self.slowPause = slowPause
    }

    /// 开始每隔 every 看一回（后台一开起来就开始）
    func resume() {
        guard loop == nil else { return }
        let every = every
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.tick()
                try? await Task.sleep(for: every)
            }
        }
    }

    func stop() {
        loop?.cancel()
        loop = nil
        topping?.cancel()
    }

    /// 看一回：刚能用了、时段刚开始，补队伍（时段开头顺带清掉点过的暂停）；能算了按门铃
    func tick() async {
        let usable = await setup.usable(), source = await setup.source(), maker = usable ? source.maker : nil
        guard var stored = try? await library.storedLocalQueue() else { return }
        let open = source.online != nil || Self.open(stored, machine(), calendar)
        let opened = open && wasOpen == false
        if opened, stored.paused {
            stored.paused = false
            try? await library.setStoredLocalQueue(stored)
        }
        if usable, maker != wasMaker || opened { topUp(over: maker != wasMaker) }
        wasMaker = maker
        wasOpen = open
        guard usable else { return }
        // 找接口算的：歇到点了，新存的、知识库的都接着来
        if source.online != nil, await setup.resting() == nil {
            library.semanticBell.ring()
            library.knowledgeBell.ring()
        } else if await mayRun() { library.semanticBell.ring() }
    }

    /// 换了谁来算、改了接口的密钥：歇着的不歇了，换了人的从头补队伍
    func moved() async {
        await setup.again()
        await tick()
    }

    // MARK: 设置页

    func state() async throws -> LocalModelAPI.Queue {
        let stored = try await library.storedLocalQueue()
        let progress = try await library.semanticProgress()
        // 刚点了「立即开始」、SemanticWorker 还没动起来的那一下也算在处理：回话里照实说开始了没有
        let retrying = retryAt.map { machine().now < $0 } ?? false
        var starting = false
        let rest = await setup.resting(), source = await setup.source()
        if stored.startedNow, progress.left > 0, !retrying, rest == nil { starting = await setup.usable() }
        return LocalModelAPI.Queue(done: progress.total - progress.left, total: progress.total, running: working && !pausing || starting,
                                   finishing: working && pausing, awake: awake || starting && source == .local, mode: stored.mode,
                                   from: stored.from, to: stored.to, plug: stored.plug, slow: stored.slow,
                                   perItem: seconds.isEmpty ? nil : seconds.reduce(0, +) / Double(seconds.count), waitingFor: await setup.waitingFor(),
                                   paused: source.online != nil && stored.paused ? true : nil, held: rest?.held, stopped: rest?.stopped, until: rest?.until)
    }

    func change(_ change: LocalModelAPI.QueueChange) async throws -> LocalModelAPI.Queue {
        var stored = try await library.storedLocalQueue()
        for clock in [change.from, change.to].compactMap({ $0 }) where Self.minutes(clock) == nil {
            throw Rejection.badRequest("钟点照「23:00」写：\(clock)")
        }
        if let running = change.running {
            stored.startedNow = running
            stored.paused = !running
            if running {
                retryAt = nil
                await setup.again()
            }
            // 点了「暂停」：这一批新存的还没算的留到不急的；之后新存的照旧马上算
            if !running { try await library.deferSemantic() }
            pausing = !running && working
        }
        if let mode = change.mode { stored.mode = mode }
        if let from = change.from { stored.from = from }
        if let to = change.to { stored.to = to }
        if let plug = change.plug { stored.plug = plug }
        if let slow = change.slow { stored.slow = slow }
        try await library.setStoredLocalQueue(stored)
        // 换了什么时候处理：照新的重新算「时段开头」，不把这一下当成开头
        if change.mode != nil || change.from != nil || change.to != nil { wasOpen = Self.open(stored, machine(), calendar) }
        library.semanticBell.ring()
        if change.running == true { library.knowledgeBell.ring() }
        return try await state()
    }

    /// 这几条现在就处理：排到马上要算的里（一条收藏的「现在处理」，算过的照新的再过一遍，字一样的不重算）
    func processNow(_ ids: [Int64]) async throws -> Int {
        guard await setup.usable() else { throw Rejection(status: 409, message: "语义搜索未开启") }
        await library.queueSemantic(ids)
        return ids.count
    }

    /// 补队伍：没在补才开始；over 是换了谁来算，补到一半的从头来
    func topUp(over: Bool = false) {
        if over { topping?.cancel() } else if topping != nil { return }
        toppings += 1
        let turn = toppings
        topping = Task {
            var after: Int64 = 0
            while !Task.isCancelled {
                do {
                    guard let next = try await library.topUpSemantic(after: after, limit: Self.topUpChunk) else { break }
                    after = next
                } catch {
                    AgentLog.write("本地处理队列：补队伍补到第 \(after) 条停住了，下回再补：\(error)")
                    break
                }
            }
            self.toppedUp(turn)
        }
    }

    private func toppedUp(_ turn: Int) {
        guard turn == toppings else { return }
        topping = nil
        library.semanticBell.ring()
    }

    /// 等补队伍补完（检查用）
    func settled() async {
        await topping?.value
    }

    // MARK: 给 SemanticWorker

    /// 现在能不能算不急的
    func mayRun() async -> Bool {
        guard let stored = try? await library.storedLocalQueue(), !stored.paused else { return false }
        if await setup.source().online != nil { return true }
        let machine = machine()
        if let retryAt, machine.now < retryAt { return false }
        if stored.startedNow { return true }
        if stored.plug, !machine.onPower { return false }
        return Self.open(stored, machine, calendar)
    }

    /// 慢速时每条之间歇多久；不是慢速是 nil
    func pause() async -> Duration? {
        guard await setup.source() == .local else { return nil }
        return (try? await library.storedLocalQueue().slow) == true ? slowPause : nil
    }

    /// 开始算一条。暂停时新存的都留到不急的了，这时还有要算的就是暂停以后来的：不再是「算完手上这条就停」
    func began(awake: Bool) {
        working = true
        self.awake = awake
        pausing = false
    }

    /// 停下了
    func ended() {
        working = false
        awake = false
        pausing = false
    }

    /// 点了「立即开始」、还没算完：新存的也算在里面，期间电脑不睡
    func startedNow() async -> Bool {
        (try? await library.storedLocalQueue().startedNow) == true
    }

    /// 算完一条，花了多久
    func did(_ took: Duration) {
        seconds.append(Double(took.components.seconds) + Double(took.components.attoseconds) / 1e18)
        if seconds.count > Self.measured { seconds.removeFirst(seconds.count - Self.measured) }
    }

    /// 算不成：隔 retryAfter 再试
    func failed() {
        retryAt = machine().now.addingTimeInterval(Self.retryAfter)
    }

    /// 不急的都算完了：点过的「现在开始」清掉
    func emptied() async {
        guard var stored = try? await library.storedLocalQueue(), stored.startedNow else { return }
        stored.startedNow = false
        try? await library.setStoredLocalQueue(stored)
    }

    // MARK: 时段

    /// 照设的规矩现在在不在时段里（暂停、插电另外看）
    static func open(_ stored: Stored, _ machine: BackupSchedule.Machine, _ calendar: Calendar) -> Bool {
        switch stored.mode {
        case .now: return true
        case .idle: return machine.idle >= BackupSchedule.idleAfter
        case .night:
            guard let from = minutes(stored.from), let to = minutes(stored.to) else { return false }
            let parts = calendar.dateComponents([.hour, .minute], from: machine.now)
            let now = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            if from == to { return true }
            return from < to ? (from <= now && now < to) : (now >= from || now < to)
        }
    }

    /// 「23:00」是一天里的第几分钟；不像钟点的是 nil
    static func minutes(_ clock: String) -> Int? {
        let parts = clock.split(separator: ":")
        guard clock.count == 5, parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]), (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
        return hour * 60 + minute
    }
}
