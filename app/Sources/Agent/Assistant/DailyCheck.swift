import Foundation
import Shared

/// 每日检查（助手第 09 张）：每天一回，把上回以后新存的收藏、新整理的提示词、知识库里新写的几句看一遍，像是不对的列成一张单子（Library+Check）。
/// 只列不改，也不弹通知。没给它选模型就不动；没有新的就一次都不问；电脑睡着、关着错过了，醒来补一回。没问通的过一小时再来。
actor DailyCheck {
    struct Limits: Sendable {
        /// 一回最多看几条收藏、几条提示词、几句说法；看不完的下回接着
        var items = 240, prompts = 120, claims = 120
        /// 一趟交给它几条
        var sorting = 24, reading = 20, checking = 12
        /// 暂时不通的，等多久再来
        var pause: Duration = .seconds(5)
    }

    /// 最多歇多久就再看一眼到没到时候：用户改了电脑的时间，睡着的那会儿也算不准
    private static let nap: TimeInterval = 3600

    private let library: Library
    private let models: AIModelBook
    private let limits: Limits
    /// 他点了「立即检查」
    private var asked = false
    private var busy = false
    /// 这一回问了几次、一共交过去多少字
    private var sent = (asks: 0, length: 0)
    private lazy var loop = StepLoop { [weak self] in await self?.step() ?? .rest(nil) }

    init(library: Library, models: AIModelBook, limits: Limits = Limits()) {
        (self.library, self.models, self.limits) = (library, models, limits)
    }

    func wake() async { await loop.wake() }
    func stop() async { await loop.stop() }
    /// 眼下这一回看完了（检查用）
    func idle() async { await loop.idle() }

    func sheet() async throws -> CheckAPI.Sheet {
        var sheet = try await library.checkSheet()
        sheet.running = asked || busy
        return sheet
    }

    func run() async throws -> CheckAPI.Sheet {
        guard try await models.asker(for: .dailyCheck) != nil else {
            throw Rejection(status: AssistantAPI.noModelStatus, message: "请先在设置「AI 功能」中为「每日检查」选择模型")
        }
        if !busy { asked = true }
        await loop.wake()
        return try await sheet()
    }

    private func step() async -> StepLoop.Next {
        do {
            guard let asker = try await models.asker(for: .dailyCheck) else {
                asked = false
                return .rest(nil)
            }
            let wait = try await library.checkWait()
            guard asked || wait <= 0 else { return .rest(min(wait, Self.nap)) }
            (asked, busy) = (false, true)
            defer { busy = false }
            try await look(asker)
            return Task.isCancelled ? .rest(nil) : .more
        } catch {
            AgentLog.write("每日检查出错：\(error)")
            return .rest(Self.nap)
        }
    }

    /// 看一回：三样各看各的，前面没问通的，后面的也不问了
    private func look(_ asker: any AIAsker) async throws {
        let work = try await library.checkWork(limits)
        guard !work.isEmpty else {
            try await library.endCheck(nil)
            return
        }
        let batch = try await library.beginCheck(work, by: asker.name)
        sent = (0, 0)
        var failure: AIClient.Failure?
        do {
            for group in work.groups where failure == nil { failure = try await sort(group, batch, asker) }
            if failure == nil {
                try await library.passed(.items, work)
                failure = try await read(work.prompts, batch, asker)
            }
            if failure == nil {
                try await library.passed(.prompts, work)
                failure = try await verify(work.claims, batch, asker)
            }
            if failure == nil { try await library.passed(.claims, work) }
        } catch {
            AgentLog.write("每日检查看到一半出错：\(error)")
            failure = .init(message: "检查中途出错，详细信息已记录在后台日志中")
        }
        try await library.endCheck(batch, stopped: Task.isCancelled, problem: failure?.plain)
        let looked = work.looked
        AgentLog.write("每日检查：收藏 \(looked.items) 条、提示词 \(looked.prompts) 条、知识库 \(looked.claims) 句，问了 \(sent.asks) 次，交过去 \(sent.length) 字")
    }

    private func sort(_ group: Library.SortWork.Group, _ batch: Int64, _ asker: any AIAsker) async throws -> AIClient.Failure? {
        try await each(group.ids, limits.sorting) { [self] ids in
            let items = try await library.sortItems(ids).filter { !$0.text.isEmpty }
            guard !items.isEmpty else { return nil }
            let script = try await library.sortScript(group, said: CheckScript.sorting, ask: nil)
            switch await ask([.init(role: "system", content: script.rules([])), .init(role: "user", content: script.ask(items))], asker) {
            case .failure(let failure): return failure
            case .success(let reply):
                try await library.checked(script.read(reply, items).inOrder.map { (items[$0.key], $0.value) }, in: batch)
                return nil
            }
        }
    }

    private func read(_ ids: [Int64], _ batch: Int64, _ asker: any AIAsker) async throws -> AIClient.Failure? {
        try await each(ids, limits.reading) { [self] ids in
            let prompts = try await library.checkPrompts(ids)
            guard !prompts.isEmpty else { return nil }
            switch await ask(CheckScript.ask(prompts, shelves: try await library.listedPromptCategories()), asker) {
            case .failure(let failure): return failure
            case .success(let reply):
                try await library.checked(CheckScript.faults(reply, prompts.count).inOrder.map { (prompts[$0.key], $0.value.fault, $0.value.why) }, in: batch)
                return nil
            }
        }
    }

    private func verify(_ ids: [String], _ batch: Int64, _ asker: any AIAsker) async throws -> AIClient.Failure? {
        try await each(ids, limits.checking) { [self] ids in
            let claims = try await library.checkClaims(ids)
            guard !claims.isEmpty else { return nil }
            switch await ask(CheckScript.ask(claims), asker) {
            case .failure(let failure): return failure
            case .success(let reply):
                try await library.checked(CheckScript.verdicts(reply, claims.count).inOrder.map { (claims[$0.key], $0.value.verdict, $0.value.why) }, in: batch)
                return nil
            }
        }
    }

    /// 几条一趟看完；太长了的对半分，只剩一条还太长的跳过它
    private func each<ID: Sendable>(_ ids: [ID], _ most: Int, _ look: ([ID]) async throws -> AIClient.Failure?) async throws -> AIClient.Failure? {
        var left = ids[...], size = most
        while !left.isEmpty {
            if Task.isCancelled { return LocalTalk.cancelled }
            let some = Array(left.prefix(size))
            if let failure = try await look(some) {
                guard failure.reach == .shorter || failure.reach == .thisOne else { return failure }
                if some.count > 1 {
                    size = some.count / 2
                    continue
                }
            }
            left = left.dropFirst(some.count)
        }
        return nil
    }

    /// 暂时不通的等一会儿再来，最多三回
    private func ask(_ messages: [AIClient.Message], _ asker: any AIAsker) async -> Result<String, AIClient.Failure> {
        for turn in 1... {
            sent = (sent.asks + 1, sent.length + messages.reduce(0) { $0 + $1.content.count })
            let result = await asker.askLong(messages)
            guard case .failure(let failure) = result, failure.temporary != nil, turn < 3, !Task.isCancelled else { return result.map(\.text) }
            try? await Task.sleep(for: limits.pause * turn)
        }
        return .failure(LocalTalk.cancelled)
    }
}

private extension Dictionary where Key == Int {
    /// 照先来后到列上去：先后不能每回不一样
    var inOrder: [(key: Int, value: Value)] { sorted { $0.key < $1.key } }
}
