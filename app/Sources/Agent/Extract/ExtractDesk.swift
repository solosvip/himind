import Foundation

// 窗口对「拆」问的、点的（知识库第 02 张）：开始以前要的几样、开始、进度、AI 的原话。真正干活的是 Extractor，试跑在 ExtractTrials。
actor ExtractDesk {
    private let library: Library
    private let models: AIModelBook
    private let extractor: Extractor
    /// 拆完以后归进知识树的那件活；没给的（检查里单看拆）只说拆的
    private let settler: Settler?
    private let picker: ExtractPicker

    init(library: Library, models: AIModelBook, extractor: Extractor, settler: Settler? = nil) {
        self.library = library
        self.models = models
        self.extractor = extractor
        self.settler = settler
        picker = ExtractPicker(library: library, models: models)
    }

    private static let gone = "找不到这条收藏，可能已被删除"
    private static let noJob = "找不到这件任务"

    private func items(_ keys: [String]) async throws -> [Int64] {
        var items: [Int64] = []
        for key in keys {
            guard let item = try await library.extractItem(key) else { throw Rejection(status: 404, message: Self.gone) }
            items.append(item)
        }
        guard !items.isEmpty else { throw Rejection(status: 400, message: "要带上 keys") }
        return items
    }

    private func noModel() async -> String? {
        do {
            return try await models.asker(for: .knowledgeSplit) == nil ? Extractor.noModel : nil
        } catch {
            return (error as? Rejection)?.message ?? "读不出所选模型的密钥"
        }
    }

    /// wait：快速决策还没想好时等它一会儿。only：方向已经定了（窗口里重新拆解一份），不去问它
    func plan(_ keys: [String], wait: Bool = false, only: String? = nil) async throws -> Knowledge.ExtractPlan {
        let items = try await items(keys)
        let directions = try await library.knowledgeDirections().offered
        let pick = if let only { ExtractPicker.Pick(answer: .init(checked: [only])) } else { await picker.pick(items, directions, wait: wait) }
        var plan = Knowledge.ExtractPlan(checked: pick.answer?.checked ?? directions.filter(\.preset).map(\.id), why: pick.answer?.why,
                                         thinking: pick.thinking ? true : nil, cannot: await noModel())
        if keys.count == 1 {
            let had = try await library.extractHad(keys[0])
            plan.split = had.isEmpty ? nil : had
        }
        var linkOnly = 0, later = false, unheard = false
        for item in items {
            if try await library.extractLinkOnly(item) {
                linkOnly += 1
                continue
            }
            switch try await library.extractReady(item) {
            case .untranscribed, .transcribing: later = true
            case .ready(let count) where count > 0: unheard = true
            default: break
            }
        }
        // 全是只有链接的，点了开始也拆不出东西：打开就说
        if linkOnly == items.count { plan.cannot = (items.count > 1 ? "这几条" : "这条") + "收藏目前只有链接，还没有内容" }
        let which = items.count > 1 ? "其中有视频还没转成文字" : "这条视频还没转成文字"
        if later { plan.note = which + "，开始后先转成文字，再拆解" } else if unheard { plan.note = which + "，只能拆解标题和简介" }
        return plan
    }

    func start(_ keys: [String], directions: [String]) async throws -> Knowledge.ExtractStarted {
        if let why = await noModel() { throw Rejection(status: 409, message: why) }
        let known = Set(try await library.knowledgeDirections().directions.map(\.id))
        var wanted: [String] = []
        for direction in directions where !wanted.contains(direction) {
            guard known.contains(direction) else { throw Rejection(status: 404, message: "找不到这个拆解方向，可能已被删除") }
            wanted.append(direction)
        }
        guard !wanted.isEmpty else { throw Rejection(status: 400, message: "请至少选择一个拆解方向") }
        var jobs: [Knowledge.ExtractStarted.One] = []
        for (key, item) in zip(keys, try await items(keys)) {
            jobs.append(.init(id: try await library.addExtract(item, directions: wanted).name, key: key))
            // 以前停下的、没归成的也一起再来
            try await library.releaseSettle(item)
        }
        await extractor.carryOn()
        await settler?.carryOn()
        return .init(jobs: jobs)
    }

    /// key 给了只回这一条最近的那一件
    func jobs(_ key: String?) async throws -> Knowledge.ExtractJobs {
        var found = try await library.listedExtracts()
        if let key {
            guard let item = try await library.extractItem(key) else { throw Rejection(status: 404, message: Self.gone) }
            found = try await library.extractJob(item: item).map { [$0] } ?? []
        }
        let ahead = Dictionary(uniqueKeysWithValues: try await library.openExtracts().enumerated().map { ($1.id, $0) })
        let stopped = try await library.extractStopped(), retriesAt = stopped == Extractor.noModel ? nil : await extractor.retriesAt
        let settled = try await library.settleProgress(found), settles = settler == nil ? false : try await library.settlesEntries()
        let settling = await settler?.status ?? .init(), settleStopped = try await library.settleStopped()
        var jobs: [Knowledge.ExtractJob] = []
        for job in found {
            guard let name = try await library.extractName(job.item) else { continue }
            var message = Self.message(job, name, ahead: ahead[job.id], stopped: stopped, retriesAt: retriesAt)
            if let progress = settled[job.item] { message.settle(progress, settling, stopped: settleStopped, settles: settles) }
            jobs.append(message)
        }
        return .init(jobs: jobs)
    }

    /// stopped 是整队为什么停住了，retriesAt 是几点自己再试
    static func message(_ job: ExtractRecords.Job, _ name: (key: String, title: String), ahead: Int?, stopped: String?,
                        retriesAt: Date? = nil) -> Knowledge.ExtractJob {
        let report = job.report
        let state: Knowledge.ExtractJob.State = switch job.state {
        case .queued: .queued
        case .running: job.stage == .splitting ? .splitting : .reading
        case .done: .done
        case .failed: .failed
        case .canceled: .canceled
        }
        func orNil<T>(_ list: [T]) -> [T]? { list.isEmpty ? nil : list }
        var message = Knowledge.ExtractJob(id: job.name, key: name.key, title: name.title, directions: report.directions, state: state, at: job.updatedAt)
        if state == .queued {
            (message.ahead, message.waits, message.until, message.why) = (ahead ?? 0, job.waits, stopped == nil ? job.until : retriesAt, stopped)
        }
        if state == .splitting { message.doing = job.todo.first }
        // 停下的：自己点的不写原因，收藏进了最近删除的写着
        if state == .failed || state == .canceled { message.why = job.why }
        message.made = orNil(report.made)
        message.nothing = orNil(report.nothing)
        message.missed = orNil(report.missed.map { Knowledge.ExtractJob.Missed(direction: $0.direction, why: $0.why, heard: $0.heard == nil ? nil : true) })
        message.dropped = orNil(report.dropped)
        message.unseen = report.unseen > 0 ? report.unseen : nil
        message.unheard = report.unheard > 0 ? report.unheard : nil
        if report.asks > 0 {
            message.spent = .init(asks: report.asks, sent: report.sent, got: report.got, cost: report.cost.map { Double($0) / 1_000_000 })
        }
        return message
    }

    func heard(_ name: String, direction: String) async throws -> String {
        guard let id = ExtractRecords.Job.id(name), let job = try await library.extractJob(id),
              let text = job.report.missed.first(where: { $0.direction == direction })?.heard else {
            throw Rejection(status: 404, message: "没有保存这次的回复")
        }
        return text
    }

    /// 停下：没拆的不拆了，拆好还没归进知识树的也停着
    func cancel(_ name: String) async throws {
        guard let id = ExtractRecords.Job.id(name), let job = try await library.extractJob(id) else { throw Rejection(status: 404, message: Self.noJob) }
        try await extractor.cancel(id)
        guard let settler, try await settler.cancel(job.item) else { return }
        try await library.changeExtract(id) { if $0.state == .done { $0.state = .canceled } }
    }

    /// 没拆成的、没归成的、停下的再来。给的是主题（那一页上点的），重写它的正文
    func retry(_ name: String) async throws {
        if KnowledgeID.kind(of: name) == .node { return try await settler?.retry(topic: name) ?? () }
        guard let id = ExtractRecords.Job.id(name), let job = try await library.extractJob(id) else { throw Rejection(status: 404, message: Self.noJob) }
        if job.state == .canceled, job.todo.isEmpty {
            // 拆完了、归着的时候停下的：接着归
            try await library.changeExtract(id) { ($0.state, $0.why) = (.done, nil) }
        } else {
            try await extractor.retry(id)
        }
        try await settler?.retry(job.item)
    }
}
