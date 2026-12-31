import Foundation

// 马上算向量的那件活（搜索第 05 张，规格「新存的、重新抓取的存完马上算」）：资料库把内容变了的排进语义索引的队伍、按门铃（Library.queueSemantic），
// 这里一条一条算：照原始数据切好的几段，字一样、算过的照用，没算过的交给向量服务（SemanticSetup.vectors：开着、下好了才算），整条存回去。
// 没开语义搜索：排着的等着，打开时（SemanticSetup 按门铃）、后台重开时接着算。
// 一条算不成（向量服务起不来、回错）：这一条放到夜里那一遍（搜索第 06 张），这一回先停下，下回门铃响再接着算后面的——
// 向量服务坏了时不会一条接一条地试、把队伍里的全推到夜里。
// 马上要算的没了，本地处理队列（LocalQueue，搜索第 06 张）说能算时，一条条算不急的：每条之前都问一回（暂停了、到点了算完手上这条就停），
// 每条之前还是先看有没有马上要算的（新存的插在前面）；算不急的、点了「立即开始」的期间电脑不睡（屏幕可以关），停了放开。
// 找接口算的（待定第 303 张）一时没问通：整队歇着，急的也等，到点由 LocalQueue 叫醒。
// 每开始算一条、停下来都告诉 LocalQueue（设置「本地处理」照它写正在处理没有）。
actor SemanticWorker {
    private let library: Library
    private let setup: SemanticSetup
    private let queue: LocalQueue?
    private var job: Task<Void, Never>?
    /// 在算的时候门铃又响了：算完手上的再看一遍队伍
    private var again = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    init(library: Library, setup: SemanticSetup, queue: LocalQueue? = nil) {
        self.library = library
        self.setup = setup
        self.queue = queue
    }

    func wake() {
        guard job == nil else {
            again = true
            return
        }
        job = Task { await run() }
    }

    /// 后台停了：手上那条不算了（它还在队伍里），下回开后台接着
    func stop() async {
        job?.cancel()
        await job?.value
    }

    /// 等队伍里能算的都算完（检查用）
    func idle() async {
        guard job != nil else { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    private func run() async {
        var awake: StayAwake?
        repeat {
            again = false
            while !Task.isCancelled, await setup.usable(), await setup.resting() == nil {
                let urgent: Library.SemanticWork?
                do {
                    urgent = try await library.nextSemantic()
                } catch {
                    AgentLog.write("语义搜索：没从队伍里拿到下一条：\(error)")
                    break
                }
                if let urgent {
                    if awake == nil, await setup.source() == .local, await queue?.startedNow() == true { awake = Self.stayAwake() }
                    await queue?.began(awake: awake != nil)
                    guard await compute(urgent) else { break }
                    continue
                }
                guard let queue, await queue.mayRun() else { break }
                let later: Library.SemanticWork
                do {
                    guard let next = try await library.nextSemantic(urgent: false) else {
                        await queue.emptied()
                        break
                    }
                    later = next
                } catch {
                    AgentLog.write("语义搜索：没从不急的队伍里拿到下一条：\(error)")
                    break
                }
                // 找接口算的不拦电脑睡眠：醒了接着
                if awake == nil, await setup.source() == .local { awake = Self.stayAwake() }
                await queue.began(awake: awake != nil)
                let started = ContinuousClock.now
                guard await compute(later) else {
                    if !Task.isCancelled { await queue.failed() }
                    break
                }
                await queue.did(started.duration(to: .now))
                if let pause = await queue.pause() { try? await Task.sleep(for: pause) }
            }
        } while again && !Task.isCancelled
        awake?.release()
        await queue?.ended()
        job = nil
        for waiter in waiters { waiter.resume() }
        waiters = []
    }

    private static func stayAwake() -> StayAwake {
        StayAwake(reason: "himind is indexing saved items for semantic search")
    }

    /// 算一条、存进去；算不成回 false（这一回先停下）。字先算；图片、视频画面交给 MediaVectors（搜索第 07 张）。
    /// 一条算一件活（SemanticSetup.session）：内存不够两个本地模型一起跑时，算到一半不被停掉，算完这条才让给排着的
    private func compute(_ work: Library.SemanticWork) async -> Bool {
        let missing = work.missing
        let setup = self.setup
        do {
            let passages = try await setup.session {
                let vectors = missing.isEmpty ? [] : try await setup.vectors(missing, instruction: nil)
                var known = work.known
                for (text, vector) in zip(missing, vectors) { known[text] = SemanticIndex.encode(vector) }
                return try await MediaVectors.expand(work, known: known) { try await setup.vectors(images: $0) }
            }
            try await library.storeSemantic(work, passages: passages)
            return true
        } catch where error is AIClient.Failure || error is VectorResting {
            return false  // 接口没问通，不是这一条的事：留在原处，歇到点再来（VectorRest）
        } catch {
            if Task.isCancelled { return false }
            AgentLog.write("语义搜索：第 \(work.job.item) 条没算成，放到夜里那一遍：\(error)")
            try? await library.postponeSemantic(work)
            return false
        }
    }
}
