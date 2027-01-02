import Foundation

// 拆的那件活（知识库第 02 张）：照队伍一件一件做（Library+Extract），一个方向问一回，问完一个存一个，后台半路重开只重问手上那一个。
// - 先认图里的字，再照勾的方向一个个问。视频没转过文字的先让它转；还在下载、在转的让后面的先做。
// - 模型忙、连不上：接口说等几秒等几秒，没说的 30 秒、1 分、2 分、5 分，往后 10 分钟一回；整队等着。
// - 没选模型：整队停住，选了接上。密钥不对、余额不足：整队停住，写清原因，隔一会儿自己放一问出去试（Comeback），问成了接上；
//   改了模型设置、点重试、又点了开始，马上接上。
// - 说不准的（接口不收、没回内容、读不懂）连着三回也停，免得后面一百条白花钱；自己再试得更稀。
actor Extractor {
    struct Pace: Sendable {
        /// 接口没说等多久时，头几回各等多少秒
        var delays: [TimeInterval] = [30, 60, 120, 300, 600]
        /// 等材料（下载、转文字）时多久看一回
        var look: TimeInterval = 5
        /// 说不准的连着几回就停
        var most = 3
        /// 整队停住以后多久自己再试
        var comeback = ComebackPace()
    }

    static let noModel = "未选择模型，请在设置的「AI 功能」中为「知识库拆解」选择"
    static let downloading = "等下载完成", transcribing = "等待视频转成文字"
    static let trashed = "收藏已移到最近删除"

    private let library: Library
    private let models: AIModelBook
    private let reader: any PictureReading
    /// 叫转文字那件活把这几条里还没转的视频排上
    private let transcribe: @Sendable ([Int64]) async throws -> Void
    private let pace: Pace
    private var job: Task<Void, Never>?
    /// 做着的时候又排进来了（或者设置改了）：做完手上的再看一遍队伍
    private var again = false
    /// 等到时候了、材料齐了
    private var alarm: Task<Void, Never>?
    private var waiters: [CheckedContinuation<Void, Never>] = []
    /// 手上这一问：停下时取消它
    private var asking: (id: Int64, task: Task<(outcome: ExtractRun.Outcome, spent: ExtractSpent, soFar: ExtractRun.SoFar), Never>)?
    /// 长的分几回问，每件活每个方向问成过哪几段：整队等过、停过以后接着问。只在内存里，后台重开重问这一个方向
    private var answered: [String: ExtractRun.SoFar] = [:]
    /// 模型忙了几回、说不准了几回；问成一回清零
    private var busy = 0
    private var unsure = 0
    private var comeback: Comeback<Never>

    init(library: Library, models: AIModelBook, reader: any PictureReading = MacPictureReader(),
         transcribe: @escaping @Sendable ([Int64]) async throws -> Void, pace: Pace = Pace()) {
        self.library = library
        self.models = models
        self.reader = reader
        self.transcribe = transcribe
        self.pace = pace
        comeback = Comeback(pace.comeback)
    }

    /// 后台启动：上回在做的改回排着
    func resume() async {
        do { try await library.resumeExtracts() } catch { AgentLog.write("拆：上回在做的没改回排着：\(error)") }
        wake()
    }

    /// 有新排上的、到时候了：照队伍做
    func wake() {
        alarm?.cancel()
        alarm = nil
        guard job == nil else {
            again = true
            return
        }
        job = Task(priority: .utility) { await AskAgain.$queued.withValue(true) { await run() } }
    }

    /// 整队停住了，几点自己再试一回：进度窗口里写着。没停、正在试、没选模型的是 nil
    var retriesAt: Date? { comeback.next(library.now()) }

    /// 用户改了模型设置、点了重试、又点了开始：停住的整队接上
    func carryOn() async {
        (busy, unsure) = (0, 0)
        comeback.reset()
        do {
            try await library.setExtractStopped(nil)
            for one in try await library.openExtracts() where one.until != nil {
                try await library.changeExtract(one.id) { ($0.until, $0.waits) = (nil, nil) }
            }
        } catch {
            AgentLog.write("拆：没接上：\(error)")
        }
        wake()
    }

    /// 停下这一件：手上那一问作废，前面拆好的留着
    func cancel(_ id: Int64) async throws {
        try await library.changeExtract(id) { job in
            guard job.state == .queued || job.state == .running else { return }
            (job.state, job.stage, job.why, job.waits, job.until) = (.canceled, nil, nil, nil, nil)
        }
        if asking?.id == id { asking?.task.cancel() }
    }

    /// 没拆成的再来一回；停下的接着做剩下的；排着的马上再试
    func retry(_ id: Int64) async throws {
        guard let one = try await library.extractJob(id) else { return }
        switch one.state {
        case .failed, .done:
            // 没拆成的，加上还没轮到就出错了的
            let missed = one.report.missed.map(\.direction)
            let todo = missed + one.todo.filter { !missed.contains($0) }
            guard !todo.isEmpty else { return }
            try await library.requeueExtract(id) { job in
                job.todo = todo
                job.report.forget(Set(missed))
            }
        case .canceled:
            guard !one.todo.isEmpty else { return }
            try await library.requeueExtract(id) { _ in }
        case .queued, .running: break
        }
        await carryOn()
    }

    /// 后台停了：手上那一问不问了，它还排着，下回开后台接着问
    func stop() async {
        alarm?.cancel()
        job?.cancel()
        asking?.task.cancel()
        await job?.value
    }

    /// 眼下能做的都做完（检查用）
    func idle() async {
        guard job != nil else { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    private func run() async {
        var wait: TimeInterval?
        repeat {
            again = false
            while !Task.isCancelled, await step() {}
            // 趁还算「在做」先问好下回什么时候看：问的这一下又有人叫，再做一趟。先收工再问的话，这一下又开工了，
            // 等新这一趟的人会被旧的一趟放走（待定第 238 张）
            wait = Task.isCancelled ? nil : await nextLook()
        } while again && !Task.isCancelled
        job = nil
        if let wait { arm(wait) }
        for waiter in waiters { waiter.resume() }
        waiters = []
    }

    /// 还有排着的：多少秒以后再看；没有是 nil，等人叫
    private func nextLook() async -> TimeInterval? {
        guard let open = try? await library.openExtracts(), !open.isEmpty else { return nil }
        if let why = try? await library.extractStopped() { return why == Self.noModel ? nil : max(comeback.left(library.now()), 0.05) }
        return open.compactMap(\.until).first.map { max($0.timeIntervalSinceNow, 0.05) } ?? pace.look
    }

    private func arm(_ wait: TimeInterval) {
        alarm?.cancel()
        alarm = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled else { return }
            await self?.wake()
        }
    }

    /// 挑能做的头一件做掉；没有能做的回 false
    private func step() async -> Bool {
        do {
            // 停住了：没选模型的等他选，别的到时候放一问出去试
            if let why = try await library.extractStopped(), why == Self.noModel || comeback.left(library.now()) > 0 { return false }
            for one in try await library.openExtracts() {
                // 模型忙、连不上：整队等到时候
                if let until = one.until, until > Date() { return false }
                var unheard = 0
                switch try await library.extractReady(one.item) {
                case .gone:
                    // 一直排着的话每几秒看一回、还占着「前面还有几件」：记成停下，恢复以后点重试接着做
                    try await library.changeExtract(one.id) { job in
                        guard job.state == .queued else { return }
                        (job.state, job.why, job.waits, job.until) = (.canceled, Self.trashed, nil, nil)
                    }
                    continue
                case .downloading:
                    try await hold(one, Self.downloading)
                    continue
                case .transcribing:
                    try await hold(one, Self.transcribing)
                    continue
                case .untranscribed(let count):
                    do { try await transcribe([one.item]) } catch { AgentLog.write("拆：视频没排上转文字，照现有的字拆：\(error)") }
                    if try await library.extractReady(one.item) == .transcribing {
                        try await hold(one, Self.transcribing)
                        continue
                    }
                    unheard = count
                case .ready(let count): unheard = count
                }
                do { try await work(one.id, unheard: unheard) } catch {
                    try await fail(one.id, error)
                }
                return true
            }
            return false
        } catch {
            AgentLog.write("拆出错，过一会儿再看：\(error)")
            return false
        }
    }

    /// 做着做着出错了（原始数据丢了、写不进去）：这一件记没拆成，不让整队卡在它上面
    private func fail(_ id: Int64, _ error: any Error) async throws {
        AgentLog.write("拆：这一件没做成：\(error)")
        let why = (error as? Rejection)?.message ?? "出错了，详细信息已记录在后台日志中"
        try await library.changeExtract(id) { job in
            guard job.state == .running else { return }
            (job.state, job.stage, job.why) = (.failed, nil, why)
        }
    }

    private func hold(_ one: ExtractRecords.Job, _ why: String) async throws {
        guard one.waits != why || one.until != nil else { return }
        try await library.changeExtract(one.id) { job in
            guard job.state == .queued else { return }
            (job.waits, job.until) = (why, nil)
        }
    }

    private func running(_ id: Int64) async throws -> ExtractRecords.Job? {
        guard let one = try await library.extractJob(id), one.state == .running, !Task.isCancelled else { return nil }
        return one
    }

    private func work(_ id: Int64, unheard: Int) async throws {
        // 挑中以后、开工以前点了停下的，不能又改回在做
        try await library.changeExtract(id) { job in
            guard job.state == .queued else { return }
            (job.state, job.stage, job.why, job.waits, job.until) = (.running, .reading, nil, nil, nil)
            job.report.unheard = unheard
        }
        guard var one = try await running(id) else { return }
        try await readPictures(one)
        if let why = try await library.wordless(one.item) {
            try await library.changeExtract(id) { job in
                guard job.state == .running else { return }
                job.report.nothing += job.todo.map { .init(direction: $0, why: why) }
                job.todo = []
            }
        }
        while let next = try await running(id) {
            one = next
            guard let direction = one.todo.first else { break }
            guard try await split(one, direction) else { return }
        }
        try await library.changeExtract(id) { job in
            guard job.state == .running, job.todo.isEmpty else { return }
            job.state = job.report.made.isEmpty && job.report.nothing.isEmpty && !job.report.missed.isEmpty ? .failed : .done
            job.why = job.state == .failed ? job.report.missed.first?.why : nil
            job.stage = nil
        }
    }

    /// 认图里的字
    private func readPictures(_ one: ExtractRecords.Job) async throws {
        let id = one.id
        let pictures = ExtractPictures(library: library, reader: reader)
        guard let unseen = try await pictures.read(one.item, going: { [library] in try await library.extractJob(id)?.state == .running }) else { return }
        try await library.changeExtract(id) { $0.report.unseen = unseen }
    }

    /// 照一个方向拆一回。回 false：这一件先放下（停下了、要等、整队停住）
    private func split(_ one: ExtractRecords.Job, _ direction: String) async throws -> Bool {
        let id = one.id
        try await library.changeExtract(id) { job in
            guard job.state == .running else { return }
            job.stage = .splitting
        }
        guard let file = try await library.extractDirection(direction) else {
            try await library.changeExtract(id) { job in
                job.todo.removeAll { $0 == direction }
                job.report.missed.append(.init(direction: direction, why: "这个拆解方向已删除"))
            }
            return true
        }
        let chosen = try await library.chosenModel(for: .knowledgeSplit)
        guard let asker = try await models.asker(for: .knowledgeSplit) else {
            try await halt(id, Self.noModel)
            return false
        }
        let source = try await library.extractSource(one.item)
        let run = ExtractRun(asker: asker, name: file.name, instructions: try await library.knowledgeInstructions(of: direction, body: nil),
                             settles: file.settles, head: source.head, body: source.body)
        let mark = "\(id) \(direction) \(source.version) \(file.version)"
        let known = answered[mark] ?? [:]
        // 问出去以前再看一眼：刚停下的不花这一问
        guard try await running(id) != nil else { return false }
        let task = Task(priority: .utility) { await run.run(known: known) }
        asking = (id, task)
        let (outcome, spent, soFar) = await task.value
        asking = nil
        answered[mark] = soFar
        // 这回多问成了几段，忙的等待从头算起
        if soFar.count > known.count { busy = 0 }
        try await library.extractSpent(id, spent, model: asker.name)
        // 停下了、后台停了：这一问作废，花了的上面照记
        guard try await running(id) != nil else { return false }
        // 问到一半用户换了模型：没问成的不算在新选的头上，这个方向照新选的再问
        if case .answer = outcome {} else if try await library.chosenModel(for: .knowledgeSplit) != chosen { return true }
        switch outcome {
        case .answer(let answer):
            (busy, unsure, answered[mark]) = (0, 0, nil)
            try await goesOn()
            try await keep(answer, id, onTree: file.onTree, Knowledge.Split(
                item: source.key, textVersion: source.version, direction: direction, directionVersion: file.version, model: asker.name,
                entries: answer.entries, none: answer.none
            ))
        case .unreadable(let heard):
            unsure += 1
            answered[mark] = nil
            try await miss(id, direction, "无法识别 AI 的回复", heard: heard)
        case .failed(let failure):
            if let waits = failure.waits {
                try await pause(id, failure, waits)
                return false
            }
            switch failure.reach {
            case .everything:
                comeback.stopped(library.now())
                try await halt(id, failure.plain)
                return false
            case .unsure:
                unsure += 1
                answered[mark] = nil
                try await miss(id, direction, failure.plain)
            case .thisOne, .shorter:
                answered[mark] = nil
                try await goesOn()
                try await miss(id, direction, failure.plain)
            }
        }
        guard unsure < pace.most else {
            let why = try await library.extractJob(id)?.report.missed.last?.why ?? "没问成"
            comeback.stopped(costly: true, library.now())
            try await library.setExtractStopped("连续 \(pace.most) 次拆解失败：\(why)")
            try await library.changeExtract(id) { job in
                guard job.state == .running, !job.todo.isEmpty else { return }
                (job.state, job.stage) = (.queued, nil)
            }
            // 这一件没有剩下的方向了：照做完收尾
            return try await library.extractJob(id)?.todo.isEmpty == true
        }
        return true
    }

    /// 交给「存」：原话由它逐句核对，没收下的记进丢掉了几句
    private func keep(_ answer: ExtractAnswer, _ id: Int64, onTree: Bool, _ split: Knowledge.Split) async throws {
        let direction = split.direction
        let reply: Knowledge.SplitReply
        do { reply = try await library.storeSplit(split) } catch let rejection as Rejection {
            return try await miss(id, direction, rejection.message)
        }
        try await library.changeExtract(id) { job in
            job.todo.removeAll { $0 == direction }
            if reply.entries.isEmpty {
                job.report.nothing.append(.init(direction: direction, why: split.none ?? ""))
            } else {
                job.report.made.append(.init(direction: direction, entries: reply.entries.count, says: onTree ? reply.claims.count : nil))
            }
            job.report.dropped += answer.dropped.map { .init(direction: direction, text: $0, why: "原文中没有这一处") }
            job.report.dropped += reply.refused.map { .init(direction: direction, text: $0.text, why: $0.why) }
        }
    }

    private func miss(_ id: Int64, _ direction: String, _ why: String, heard: String? = nil) async throws {
        try await library.changeExtract(id) { job in
            job.todo.removeAll { $0 == direction }
            job.report.missed.append(.init(direction: direction, why: why, heard: heard))
        }
    }

    /// 暂时不通：整队等着，到时候自己接着
    private func pause(_ id: Int64, _ failure: AIClient.Failure, _ waits: String) async throws {
        busy += 1
        let until = Date().addingTimeInterval(failure.rests(busy, pace.delays))
        try await library.changeExtract(id) { job in
            guard job.state == .running else { return }
            (job.state, job.stage, job.waits, job.until) = (.queued, nil, waits, until)
        }
    }

    /// 模型答话了：停着的接上
    private func goesOn() async throws {
        _ = comeback.over()
        if try await library.extractStopped() != nil { try await library.setExtractStopped(nil) }
    }

    /// 要用户去改的：整队停在这里
    private func halt(_ id: Int64, _ why: String) async throws {
        try await library.setExtractStopped(why)
        try await library.changeExtract(id) { job in
            guard job.state == .running else { return }
            (job.state, job.stage) = (.queued, nil)
        }
    }
}
