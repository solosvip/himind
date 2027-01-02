import Foundation

// 试跑（知识库第 02 张）：改拆解方向时拿一条收藏拆拆看。和真拆走同一套读法、同一套核对原话，什么都不存，只在内存里
// （问 AI 花了多少照样记账）；不排真拆的队，点了就做。一分钟没人来问就自己停。
actor ExtractTrials {
    private struct Trial {
        var result = Knowledge.ExtractTry(state: .running)
        var task: Task<Void, Never>?
        /// 最后一次有人来问是什么时候
        var asked = Date()
    }

    private let library: Library
    private let models: AIModelBook
    private let reader: any PictureReading
    private let idle: TimeInterval
    private var trials: [String: Trial] = [:]
    private var count = 0

    init(library: Library, models: AIModelBook, reader: any PictureReading = MacPictureReader(), idle: TimeInterval = 60) {
        self.library = library
        self.models = models
        self.reader = reader
        self.idle = idle
    }

    /// direction 是改的哪个方向（填它「要你填的」那几格）；正在写的新方向没有。
    /// settles 是设置里还没存的「沉淀到知识树」开关，不带照库里的
    func start(_ key: String, body: String, direction: String?, settles: Bool? = nil) async throws -> String {
        guard let asker = try await models.asker(for: .knowledgeSplit) else { throw Rejection(status: 409, message: Extractor.noModel) }
        guard let item = try await library.extractItem(key) else { throw Rejection(status: 404, message: "找不到这条收藏，可能已被删除") }
        var file: (name: String, settles: Bool, onTree: Bool, version: String)?
        if let direction { file = try await library.extractDirection(direction) }
        let instructions = try await library.knowledgeInstructions(of: direction, body: body)
        let settling = settles ?? file?.settles ?? false
        count += 1
        let id = "t" + String(format: "%010lld", Int64(count))
        trials[id] = Trial()
        trials[id]?.task = Task(priority: .utility) {
            let result = await self.run(item, asker, name: file?.name ?? "试跑", instructions: instructions, settles: settling)
            self.finish(id, result)
        }
        Task { await self.watch(id) }
        return id
    }

    private func run(_ item: Int64, _ asker: any AIAsker, name: String, instructions: String, settles: Bool) async -> Knowledge.ExtractTry {
        do {
            guard try await ExtractPictures(library: library, reader: reader).read(item, going: { !Task.isCancelled }) != nil else {
                return .init(state: .failed, why: "已停止")
            }
            let source = try await library.extractSource(item)
            let run = ExtractRun(asker: asker, name: name, instructions: instructions, settles: settles, head: source.head, body: source.body)
            let done = await run.run()
            try await library.knowledgeSpent(done.spent, .split, model: asker.name)
            switch done.outcome {
            case .unreadable: return .init(state: .failed, why: "无法识别 AI 的回复")
            case .failed(let failure): return .init(state: .failed, why: failure.plain)
            case .answer(let answer):
                let checked = try await library.checkSplit(.init(item: source.key, textVersion: source.version, direction: "", directionVersion: "",
                                                                 model: asker.name, entries: answer.entries, none: answer.none))
                let dropped = answer.dropped.map { Knowledge.SplitReply.Refused(text: $0, why: "原文中没有这一处") } + checked.refused
                return .init(state: .done, entries: checked.entries, dropped: dropped.isEmpty ? nil : dropped, none: answer.none)
            }
        } catch {
            return .init(state: .failed, why: (error as? Rejection)?.message ?? "出错了，详细信息已记录在后台日志中")
        }
    }

    private func finish(_ id: String, _ result: Knowledge.ExtractTry) {
        trials[id]?.result = result
    }

    /// wait：还在做就等一会儿（最多 20 秒）
    func look(_ id: String, wait: Bool) async throws -> Knowledge.ExtractTry {
        guard trials[id] != nil else { throw Rejection(status: 404, message: "这次试跑已经结束，请重新试跑") }
        trials[id]?.asked = Date()
        if wait {
            for _ in 0..<200 where trials[id]?.result.state == .running { try? await Task.sleep(for: .milliseconds(100)) }
        }
        return trials[id]?.result ?? .init(state: .failed, why: "已停止")
    }

    func cancel(_ id: String) {
        trials[id]?.task?.cancel()
        trials[id] = nil
    }

    private func watch(_ id: String) async {
        while let trial = trials[id] {
            if Date().timeIntervalSince(trial.asked) > idle { return cancel(id) }
            try? await Task.sleep(for: .seconds(max(idle / 6, 0.05)))
        }
    }
}
