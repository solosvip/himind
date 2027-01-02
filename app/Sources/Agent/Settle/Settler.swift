import Foundation

// 归进知识树那件活（知识库第 05 张）：拆出来的条目一份一份归类、查证、交进去，说法动过的主题一页一页写成正文（SettleWork）。
// 队伍是现查的（Library+SettleQueue），后台重开不用接着谁：没归的还没归，没写的还没写。
// - 先归后写：一批几十条一起拆的，归完再写，一页不反复写；等了半小时还没轮到的先写。用户正改着知识树时也先不写。
// - 没成的先放着，不拦后面的：过一小时、过一天自己各再来一回，往后等用户点重试（SettleStuck）。
// - 模型忙、连不上：整队等着，这一件问成过的几问记着，接上时不重问。密钥不对、余额不足、连着三件一样都没做成：整队停住，写清原因，
//   隔一会儿自己放一件出去试（Comeback），做成了接上；改了模型设置、点重试、又点了开始，马上接上。
actor Settler {
    /// 存到知识库以后上不上网：查证时去找出处、找别人试过没有，写正文时去官网补缺。2026-12-30 用户定先不做，只在用户自己的收藏里比。
    /// 再开只改这一处：怎么查、怎么核、怎么写都还在；窗口里说这几步做什么的几句（FirstTree、firstSteps、aiFeatures、labelOf）跟着写会上网
    static let online = false

    struct Pace: Sendable {
        /// 接口没说等多久时，头几回各等多少秒
        var delays: [TimeInterval] = [30, 60, 120, 300, 600]
        /// 一样都没做成的连着几件就停
        var most = 3
        /// 用户改过主题以后，歇多久再写
        var rest: TimeInterval = 120
        /// 一页等了这么久，前面还有要归的也先写它
        var overdue: TimeInterval = 1800
        /// 写着的时候又动过的一页，隔多久再写
        var shelved: TimeInterval = 300
        /// 没成的隔多久自己再来
        var retries: [TimeInterval] = [3600, 86400]
        /// 读不出密钥时隔多久再试
        var keyless: TimeInterval = 600
        /// 整队停住以后多久自己再试
        var comeback = ComebackPace()
        /// 刚存进来的歇多久再自己读
        var calm: TimeInterval = Library.studyCalm
    }

    /// 窗口要写在进度上的
    struct Status: Sendable, Equatable {
        /// 手上这一件：条目 e… 或主题 n…
        var doing: String?
        /// 整队在等什么（自己会好）、等到几点
        var waits: String?
        var until: Date?
    }

    private enum Work: Sendable {
        case place(Library.ToPlace), write(String), study(Library.ToStudy), top(String), reword(String)

        var what: String {
            switch self {
            case .place(let one): one.entry.entry
            case .write(let topic), .top(let topic): topic
            case .reword(let claim): claim
            case .study(let one): one.what
            }
        }
    }

    private enum Pick {
        case work(Work)
        /// 眼下没有能做的，过多少秒再看；nil 等人叫
        case rest(TimeInterval?)
    }

    private struct Held: Error {}

    private let library: Library
    private let models: AIModelBook
    private let web: WebQuotes
    private let near: @Sendable (String) async -> [SemanticSearch.Near]
    private let finder: KnowledgeFinder
    private let pictures: any PictureReading
    private let online: Bool
    private let pace: Pace
    private lazy var loop = StepLoop { [weak self] in await self?.step() ?? .rest(nil) }
    /// 手上这一件：停下时取消它
    private var hand: (what: String, task: Task<Void, any Error>)?
    /// 手上这一件问成过的几问，和问 AI 花了多少
    private var answered: [String: SettleAnswer] = [:]
    private var spent = ExtractSpent()
    /// 模型忙了几回、连着几件一样都没做成；做成一件清零
    private var busy = 0
    private var unsure = 0
    private var pause: (until: Date, why: String)?
    private var comeback: Comeback<Never>
    /// 用户在主题那一页点了重试的：先写
    private var wanted: [String] = []
    /// 写着的时候又动过的几页，到什么时候再写
    private var shelved: [String: Date] = [:]
    /// 归着的时候知识树动过，各重来了几回
    private var moved: [String: Int] = [:]
    /// 上回跟窗口说的：等着自己读的几条、停住等用户点头的几条
    private var line: [Int] = []

    init(library: Library, models: AIModelBook, web: WebQuotes, near: @escaping @Sendable (String) async -> [SemanticSearch.Near],
         finder: KnowledgeFinder, pictures: any PictureReading = MacPictureReader(), online: Bool, pace: Pace = Pace()) {
        self.library = library
        self.models = models
        self.web = web
        self.near = near
        (self.finder, self.pictures) = (finder, pictures)
        self.online = online
        self.pace = pace
        comeback = Comeback(pace.comeback)
    }

    // MARK: - 叫它、停它

    /// 后台启动
    func resume() async {
        do { try await library.tidySettle() } catch { AgentLog.write("沉淀：旧的几行没清掉：\(error)") }
        await loop.wake()
    }

    /// 有新拆出来的、新存进来的，知识树动过了，「存进来就读」开了关了
    func wake() async {
        // 关了：手上正读着的那一条不算数，马上停
        if let hand, hand.what.hasPrefix(SettleStuck.item), (try? await library.studySince()) == .some(nil) { hand.task.cancel() }
        await loop.wake()
    }

    /// 用户改了模型设置、点了重试、又点了开始：停住的整队接上
    func carryOn() async {
        (busy, unsure, pause) = (0, 0, nil)
        comeback.reset()
        do { try await library.setSettleStopped(nil) } catch { AgentLog.write("沉淀：没接上：\(error)") }
        await loop.wake()
    }

    /// 停下一条收藏：没归的几份、等着写的几页都停着，手上正是它的，这一问作废。回有没有停下什么
    func cancel(_ item: Int64) async throws -> Bool {
        let held = try await library.holdSettle(item)
        wanted.removeAll(where: held.contains)
        if let hand, held.contains(hand.what) { hand.task.cancel() }
        return !held.isEmpty
    }

    /// 一条收藏没归成的、停下的，马上再来
    func retry(_ item: Int64) async throws {
        try await library.releaseSettle(item)
        await carryOn()
    }

    /// 主题那一页点了重试：排到最前
    func retry(topic asked: String) async throws {
        guard let topic = try await library.releaseSettle(topic: asked) else { throw Rejection(status: 404, message: "找不到这个主题，可能已被删除") }
        if !wanted.contains(topic) { wanted.append(topic) }
        await carryOn()
    }

    /// 后台停了：手上这一问不问了，下回开后台重新来
    func stop() async { await loop.stop() }

    /// 眼下能做的都做完（检查用）
    func idle() async { await loop.idle() }

    var status: Status {
        let pause = pause.flatMap { $0.until > Date() ? $0 : nil }
        return .init(doing: hand?.what, waits: pause?.why, until: pause?.until ?? comeback.next(library.now()))
    }

    // MARK: - 一步

    private func step() async -> StepLoop.Next {
        do {
            guard try await library.settles() else { return .rest(nil) }
            // 停住了，到时候放一件出去试
            if try await library.settleStopped() != nil, case let left = comeback.left(library.now()), left > 0 { return .rest(left) }
            if let left = pause?.until.timeIntervalSinceNow, left > 0 { return .rest(left) }
            pause = nil
            switch try await pick() {
            case .rest(let wait): return .rest(wait)
            case .work(let work):
                let chosen = try await library.chosenModel(for: .knowledgeSettle)
                let asker: (any AIAsker)?
                do { asker = try await models.asker(for: .knowledgeSettle) } catch {
                    AgentLog.write("沉淀：读不出所选模型的密钥：\(error)")
                    pause = (Date().addingTimeInterval(pace.keyless), "无法读取所选模型的密钥，稍后自动重试")
                    await told(work.what)
                    return .more
                }
                guard let asker else { return .rest(nil) }
                try await carry(work, asker, chosen)
                return .more
            }
        } catch {
            AgentLog.write("沉淀出错，过一会儿再看：\(error)")
            return .rest(600)
        }
    }

    /// 眼下该做哪一件
    private func pick() async throws -> Pick {
        shelved = shelved.filter { $0.value > Date() }
        // 开着「存进来就读」：说法直接从收藏读出来写进树，拆出来的不再往上归；正文照表排，只写最上面那几样
        if try await library.studySince() != nil { return try await pickStudy() }
        if let topic = wanted.first { return .work(.write(topic)) }
        let now = library.now(), due = try await library.topicsToWrite().first { shelved[$0.topic] == nil }
        let waited = due.map { now.timeIntervalSince($0.since) } ?? 0
        if let due, waited >= pace.overdue { return .work(.write(due.topic)) }
        if let one = try await library.nextToPlace() { return .work(.place(one)) }

        // 眼下没有要归的了：没成的、歇着的那几页，最早什么时候该再来
        var later = shelved.values.map(\.timeIntervalSinceNow)
        if let again = try await library.settleNextAt() { later.append(again.timeIntervalSince(now)) }
        guard let due else { return .rest(later.min()) }
        if try await library.extracting() { return .rest((later + [pace.overdue - waited]).min()) }
        let edited = try await library.lastTopicEdit().map { now.timeIntervalSince($0) } ?? pace.rest
        guard edited >= pace.rest else { return .rest((later + [pace.rest - edited]).min()) }
        return .work(.write(due.topic))
    }

    private func pickStudy() async throws -> Pick {
        if let topic = wanted.first { return .work(.top(topic)) }
        let again: Date?
        try await sayLine()
        switch try await library.nextToStudy(calm: pace.calm) {
        case .ready(let one): return .work(.study(one))
        case .none(let next): again = next
        }
        var later = [again, try await library.settleNextAt()].compactMap { $0?.timeIntervalSince(library.now()) } + shelved.values.map(\.timeIntervalSinceNow)
        // 用户正改着，等他歇下来
        let edited = try await library.lastTopicEdit().map { library.now().timeIntervalSince($0) } ?? pace.rest
        if edited >= pace.rest {
            // 老页等着重写的，换成一行一件事就好，不用问
            for _ in 0..<100 { if let old = try await library.nextToLayOut() { try await library.layOut(old) } else { break } }
            if let claim = try await library.nextToReword(), shelved[claim] == nil { return .work(.reword(claim)) }
            if let top = try await library.nextTop(), shelved[top] == nil { return .work(.top(top)) }
        } else {
            var waits = try await library.nextToLayOut() != nil
            if !waits { waits = try await library.nextToReword() != nil }
            if !waits { waits = try await library.nextTop() != nil }
            if waits { later.append(pace.rest - edited) }
        }
        return .rest(later.min().map { max($0, 1) })
    }

    /// 又存进来几条、一次进来太多停住了：跟窗口说一声
    private func sayLine() async throws {
        let now = try await library.studyLine()
        guard now != line else { return }
        line = now
        await library.studySaid()
    }

    private func carry(_ work: Work, _ asker: any AIAsker, _ chosen: [String?]) async throws {
        let what = work.what, library = library, finder = finder, pictures = pictures
        let job = SettleWork(library: library, ask: asking(asker), web: web, online: online, near: near)
        let task = Task(priority: .utility) {
            // 挑中以后、开工以前点了停下的
            guard try await !library.settleHeld(what) else { throw Held() }
            switch work {
            case .place(let one): try await job.place(one)
            case .write(let topic): try await job.write(topic)
            case .study(let one): try await job.study(one, finder, pictures)
            case .top(let topic): try await job.top(topic)
            case .reword(let claim): try await job.reword(claim)
            }
        }
        hand = (what, task)
        spent = ExtractSpent()
        await told(what)
        let result = await withTaskCancellationHandler { await task.result } onCancel: { task.cancel() }
        hand = nil
        var wrong: (any Error)?
        // 停下了、后台停了：这一件不算没成，花了的照记
        if !task.isCancelled {
            do {
                // 做到一半用户换了模型：没做成的不算在新选的头上，照新选的再来
                if case .success = result { try await finish(work, result) } else if try await library.chosenModel(for: .knowledgeSettle) == chosen {
                    try await finish(work, result)
                }
            } catch { wrong = error }
        }
        do { try await library.settleSpent(what, spent, model: asker.name) } catch { AgentLog.write("沉淀：\(what) 问 AI 花了的没记上：\(error)") }
        await told(what)
        if let wrong { throw wrong }
    }

    private func finish(_ work: Work, _ result: Result<Void, any Error>) async throws {
        let what = work.what
        switch result {
        case .success:
            (busy, unsure, answered, moved[what]) = (0, 0, [:], nil)
            try await goesOn()
            wanted.removeAll { $0 == what }
            try await library.settleDone(what)
        case .failure(let failure as AIClient.Failure):
            if let waits = failure.waits {
                busy += 1
                pause = (Date().addingTimeInterval(failure.rests(busy, pace.delays)), waits)
            } else if failure.reach == .everything {
                try await halt(failure.plain, costly: false)
            } else {
                try await miss(work, failure.plain, unsure: failure.reach == .unsure)
            }
        case .failure(let missed as SettleWork.Missed):
            // 做成了一半的：模型是好的
            if !missed.unsure { unsure = 0 }
            try await miss(work, missed.why, unsure: missed.unsure)
        case .failure(is SettleWork.Later):
            answered = [:]
            wanted.removeAll { $0 == what }
            shelved[what] = Date().addingTimeInterval(pace.shelved)
        case .failure(let changed as SettleWork.Moved):
            let times = (moved[what] ?? 0) + 1
            moved[what] = times > 2 ? nil : times
            if times > 2 { try await miss(work, changed.why, unsure: false) }
        case .failure(is Held): break
        case .failure(let error):
            AgentLog.write("沉淀：\(what) 没做成：\(error)")
            try await miss(work, "出错了，详细信息已记录在后台日志中", unsure: false)
        }
    }

    /// 记没成，先放着。一样都没做成的连着几件，整队停住，免得后面几十件白花钱
    private func miss(_ work: Work, _ why: String, unsure isUnsure: Bool) async throws {
        answered = [:]
        wanted.removeAll { $0 == work.what }
        var seen: String?
        if case .place(let one) = work { seen = one.seen }
        if case .study(let one) = work { seen = one.seen }
        try await library.settleMissed(work.what, seen: seen, why, retries: pace.retries)
        guard isUnsure else { return try await goesOn() }
        unsure += 1
        if unsure >= pace.most { try await halt("连续 \(pace.most) 次\(work.what.hasPrefix(SettleStuck.item) ? "读取" : "沉淀")失败：\(why)", costly: true) }
    }

    private func halt(_ why: String, costly: Bool) async throws {
        comeback.stopped(costly: costly, library.now())
        try await library.setSettleStopped(why)
    }

    /// 模型答话了：停着的接上
    private func goesOn() async throws {
        _ = comeback.over()
        if try await library.settleStopped() != nil { try await library.setSettleStopped(nil) }
    }

    /// 跟窗口说一声做到哪了；没说成不耽误干活
    private func told(_ what: String) async {
        do { try await library.settleStepped(what) } catch { AgentLog.write("沉淀：\(what) 的进度没报给窗口：\(error)") }
    }

    // MARK: - 问

    private func asking(_ asker: any AIAsker) -> SettleAsk {
        { [weak self] question, online in
            guard let self else { throw CancellationError() }
            return try await self.ask(asker, question, online)
        }
    }

    /// 一样的一问，这一件里问成过的不再问
    private func ask(_ asker: any AIAsker, _ question: String, _ online: Bool) async throws -> SettleAnswer {
        let mark = "\(asker.name)\n\(online)\n\(question)"
        if let known = answered[mark] { return known }
        try Task.checkCancellation()
        let result = await asker.askLong([.init(role: "user", content: question)], web: online)
        spent.count(sent: question, try? result.get())
        // 取消了的，回来的也是「没成」：先认取消
        try Task.checkCancellation()
        let reply = try result.get()
        busy = 0
        let answer = SettleAnswer(text: reply.text, model: asker.name, online: reply.looked != nil, searched: reply.looked?.searched ?? [],
                                  opened: reply.looked?.opened ?? [])
        answered[mark] = answer
        return answer
    }
}
