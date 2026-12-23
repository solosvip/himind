import Darwin
import Foundation
import Shared

// 本地模型的服务（搜索第 04 张的向量服务起，视频转文字第 03 张起几个本地模型共用）：用资料库里装好的 Python 跑应用里带的脚本，只听本机。
// 要用时起来（加载模型要几秒），闲 idle（10 分钟）没活后台叫它退出，省下几 GB 内存；下回要用再起。
// 它自己也看着：后台没了（--parent）、闲得比后台说的还久（--idle）都自己退，不会留在电脑上白占内存。
// 端口它自己挑空着的，写进 --port-file；后台等那个文件里有数、/health 回话了才算起来。
// 这里只管起停和把一件活 POST 过去；算什么、怎么读回话归各自的那一层（EmbeddingService 算向量）。
// 起服务（把模型装进内存）前先问内存统筹（MemoryGate，docs/adr/0012）：内存不够时排着，轮到了才起；
// 用它的那一层把「一件活」包在 session 里（转文字一整个视频、算语义索引一条收藏），有别的模型排着时这件活一做完就停掉服务让给它。
// 按意思搜让路（第 04 张）：搜索先 makeRoom，内存不够时别的模型在做的活也停（preempt）——交出去的那一回没了回话，这里不当没成，
// 等内存统筹轮到它、起好服务，把那一回重交一遍（转文字一回交一段约 30 秒，最多白做这么多）；按意思搜的那几回算完叫统筹再留一分钟。
// 交过去的每一回先在这个模型的队里排到（Turns 分档，docs/adr/0018）：同一时间只交一回，按意思搜的最先、himind 自己的别的活其次、外来的最后；
// 被叫停让路的那一回先让出队里的这一轮，重交时再排（不然按意思搜排在它后面，它又在等按意思搜让出的内存，两边干等）。
actor ModelService {
    struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    /// 谁交的这一回：在这个模型的队里照它分档（数小的先轮，同一档先来先轮）
    enum Who: Int, Sendable {
        /// himind 按意思搜的那一句
        case search
        /// himind 自己的别的活（建索引、转文字）
        case himind
        /// 外来的（别的程序经共享发来的）
        case outside
    }

    /// 起服务要的：哪个 Python、哪个脚本、哪个模型、日志写到哪
    struct Launch: Sendable, Equatable {
        var python: URL
        var script: URL
        var model: URL
        var log: URL
    }

    /// 内存统筹：问谁、自己是哪个本地模型、干活时叫什么（「转写」）、约占多少内存、按意思搜时叫什么（只有向量服务有：「搜索」）
    struct Memory: Sendable {
        var gate: MemoryGate
        var key: LocalModelAPI.Key
        var work: String
        var need: Int64
        var urgentWork: String? = nil
    }

    /// 叫什么（「向量服务」）：日志、端口文件、没起来时说的话里用
    let name: String
    /// 是哪个本地模型的（「语义搜索」）：写日志时打头
    private let owner: String
    private let idle: Duration
    private let startLimit: Duration
    private var process: Process?
    private var port: Int?
    private var launched: Launch?
    /// 正在起的那一回：起的时候又来活的，等这一回起好，不另起一个（不然两个互相把对方停掉）
    private var starting: Task<Int, Error>?
    /// 第几回起：换了 Python 或模型、旧的那回被停掉另起一回时加一（旧的那回没起成时只认最新那回，见 start）
    private var generation = 0
    /// 这会儿有几件在做：都做完了才开始数闲了多久
    private var active = 0
    /// 每用一回加一：闲着的那个计时只认它开始时的那一回
    private var uses = 0
    private var idleTimer: Task<Void, Never>?
    private let memory: Memory?
    private var joined = false
    /// 正在做的几件活里，想知道排着等谁的（转文字记进那个视频的状态）
    private var listeners: [UUID: @Sendable (String?) async -> Void] = [:]
    /// 被叫停让路一回加一：交出去的那一回没回话时看它变没变，变了是让路停的，轮到了重交
    private var preemptions = 0
    /// 这个模型的那条队
    private let turns = Turns()

    init(name: String, owner: String, idle: Duration = .seconds(600), startLimit: Duration = .seconds(180), memory: Memory? = nil) {
        self.name = name
        self.owner = owner
        self.idle = idle
        self.startLimit = startLimit
        self.memory = memory
    }

    var running: Bool { process?.isRunning == true }

    /// 把一件活 POST 到 path（没起着先起），回它说的；回的不是 200 时照 failed 说（后面接它回的头几百个字）。
    /// 先在队里排到（who 是谁交的）；交出去以后被叫停让路：轮到了重交这一回。按意思搜的那一回（search）算完叫内存统筹再留一分钟
    func post(_ path: String, _ body: some Encodable & Sendable, using launch: Launch, failed: String, who: Who = .himind) async throws -> Data {
        let urgent = who == .search
        await begin()
        if urgent, let memory { await memory.gate.search(memory.key) }
        do {
            let data = try await sendAgainIfPreempted(path, body, using: launch, failed: failed, who: who)
            await finish(urgent: urgent)
            return data
        } catch {
            await finish(urgent: urgent)
            throw error
        }
    }

    /// 按意思搜要用这个模型：马上腾地方（内存不够叫别的模型停下让路），回让路的那几个干活时叫什么
    func makeRoom() async -> [String] {
        guard let memory else { return [] }
        await join(memory)
        return await memory.gate.makeRoom(memory.key)
    }

    /// 一件活：body 里 POST 几回都算这一件，中间不因为别的模型排着被停掉；做完时有别的模型排着，马上停掉服务让给它。
    /// waiting：这件活因为内存不够排着时说在等谁（那个模型干活时叫什么），轮到了说 nil
    func session<T: Sendable>(waiting: (@Sendable (String?) async -> Void)? = nil, _ body: @Sendable () async throws -> T) async throws -> T {
        let id = UUID()
        await begin()
        if let waiting, let memory {
            listeners[id] = waiting
            await memory.gate.replay(memory.key)
        }
        do {
            let value = try await body()
            listeners[id] = nil
            await end()
            return value
        } catch {
            listeners[id] = nil
            await end()
            throw error
        }
    }

    /// 现在排着等谁做完（设置「本地处理」里写）；没排着是 nil
    func waitingFor() async -> String? {
        guard let memory else { return nil }
        return await memory.gate.waiting(memory.key)
    }

    /// 现在开始一件活的话要不要排着、等谁做完（用户点了以后的提示条）；不用等是 nil
    func wouldWait() async -> String? {
        guard let memory else { return nil }
        return await memory.gate.wouldWait(memory.key)
    }

    private func begin() async {
        uses += 1
        active += 1
        idleTimer?.cancel()
        idleTimer = nil
        if active == 1, let memory {
            await join(memory)
            await memory.gate.working(memory.key, true)
        }
    }

    private func finish(urgent: Bool) async {
        if urgent, let memory { await memory.gate.searched(memory.key) }
        await end()
    }

    private func end() async {
        active -= 1
        guard active == 0 else { return }
        restartIdleTimer()
        if let memory { await memory.gate.working(memory.key, false) }
    }

    private func join(_ memory: Memory) async {
        guard !joined else { return }
        joined = true
        await memory.gate.join(memory.key, .init(work: memory.work, need: memory.need, unload: { [weak self] in await self?.yieldMemory() ?? true },
                                                 preempt: { [weak self] in await self?.preempt() }, urgentWork: memory.urgentWork))
        await memory.gate.watch(memory.key) { [weak self] who in await self?.heard(who) }
    }

    private func heard(_ who: String?) async {
        for listener in listeners.values { await listener(who) }
    }

    /// 内存统筹叫它让出来：刚好又来了一件活就不停（回 false，这一件做完再说），不然停掉
    private func yieldMemory() async -> Bool {
        guard active == 0 else { return false }
        AgentLog.write("\(owner)：别的本地模型在等内存，\(name)先退出")
        await quit()
        return true
    }

    /// 内存统筹叫它马上让路（按意思搜要装模型、内存不够）：手上有活也停。统筹那边已经记成没装着，这里不再去说
    private func preempt() {
        preemptions += 1
        AgentLog.write("\(owner)：按意思搜要用内存，\(name)先停下让路，搜完接着做")
        halt()
    }

    /// 在队里排到了交一回；交出去以后被叫停让路的（不是自己被取消）：先让出这一轮，再排、等内存统筹轮到、起好服务，重交这一回
    private func sendAgainIfPreempted(_ path: String, _ body: some Encodable & Sendable, using launch: Launch, failed: String,
                                      who: Who) async throws -> Data {
        while true {
            try await turns.take(rank: who.rawValue)
            let mark = preemptions
            do {
                let data = try await send(path, body, using: launch, failed: failed)
                await turns.give()
                return data
            } catch where preemptions != mark && !Task.isCancelled {
                await turns.give()
                AgentLog.write("\(owner)：\(name)让路停下的那一回，轮到了重交")
            } catch {
                await turns.give()
                throw error
            }
        }
    }

    /// 队里排着几回（检查看排上了没有）
    var queued: Int {
        get async { await turns.queued }
    }

    private func send(_ path: String, _ body: some Encodable & Sendable, using launch: Launch, failed: String) async throws -> Data {
        let port = try await ensure(launch)
        var request = URLRequest(url: URL(string: "http://127.0.0.1:\(port)\(path)")!, timeoutInterval: 600)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        let (data, response) = try await URLSession(configuration: .ephemeral).data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw Failure(description: "\(failed)：\(String(decoding: data.prefix(300), as: UTF8.self))")
        }
        return data
    }

    /// 叫它退出（关掉、删模型、后台退出时）；队里排着的一起作罢，排着等内存的不排了
    func stop() async {
        await turns.drop(Failure(description: "\(name)已停止"))
        await quit()
    }

    /// 停掉进程、告诉内存统筹它没装着；队里排着的照排（闲久了、让给别的模型时没人排着；没起来时排着的另外照没起来的原因作罢）
    private func quit() async {
        halt()
        if let memory { await memory.gate.unloaded(memory.key) }
    }

    /// 停掉进程，不告诉内存统筹（换个 Python、模型重起时用：中间不让出内存，也不在这里停下来等，免得同时来的两件活各起一个）
    private func halt() {
        idleTimer?.cancel()
        idleTimer = nil
        starting?.cancel()
        starting = nil
        if let process, process.isRunning { process.terminate() }
        process = nil
        port = nil
    }

    private func restartIdleTimer() {
        let started = uses
        idleTimer = Task { [idle] in
            try? await Task.sleep(for: idle)
            if !Task.isCancelled { await self.stopIfIdle(since: started) }
        }
    }

    private func stopIfIdle(since use: Int) async {
        guard use == uses, active == 0 else { return }
        AgentLog.write("\(owner)：\(name)闲了 \(idle)，叫它退出")
        await quit()
    }

    /// 没在跑就起一个，等它能回话；换了 Python 或模型（删了重下）也重起；正在起同一个的，等它起好
    private func ensure(_ launch: Launch) async throws -> Int {
        if let port, running, launched == launch { return port }
        if let starting, launched == launch { return try await starting.value }
        halt()
        launched = launch
        generation += 1
        let task = Task { [generation] in try await self.start(launch, generation) }
        starting = task
        defer { if starting == task { starting = nil } }
        return try await task.value
    }

    private func start(_ launch: Launch, _ mine: Int) async throws -> Int {
        do {
            // 内存统筹：排着等别的模型做完、卸掉（停服务、后台退出时不排了）
            if let memory {
                await join(memory)
                await memory.gate.admit(memory.key)
                try Task.checkCancellation()
            }
            return try await launchProcess(launch)
        } catch {
            // 没起来、排着时被停掉（也可能刚轮到就被停掉）：告诉内存统筹它没装着，不然排着的一直等它。
            // 已经另起了一回（换了 Python 或模型）就不说：内存统筹里那个位置归新的那回了（它看见已经装着就直接起），这里一说，统筹会以为没装着、把另一个模型也放进来
            if process == nil, generation == mine, let memory { await memory.gate.unloaded(memory.key) }
            throw error
        }
    }

    private func launchProcess(_ launch: Launch) async throws -> Int {
        let portFile = launch.log.deletingLastPathComponent().appending(path: "\(name).port")
        try FileManager.default.createDirectory(at: portFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: portFile)
        if !FileManager.default.fileExists(atPath: launch.log.path) { FileManager.default.createFile(atPath: launch.log.path, contents: nil) }
        let out = try FileHandle(forWritingTo: launch.log)
        try out.seekToEnd()
        let child = Process()
        child.executableURL = launch.python
        child.arguments = ["-I", launch.script.path, "--model", launch.model.path, "--port-file", portFile.path,
                           "--idle", "\(Int(idle.components.seconds) + 60)", "--parent", "\(getpid())"]
        // 模型已在本地，不让它去网上找
        child.environment = ModelRuntime.bare.merging(["HF_HUB_OFFLINE": "1", "TRANSFORMERS_OFFLINE": "1"]) { $1 }
        child.standardOutput = out
        child.standardError = out
        try child.run()
        try? out.close()
        process = child
        AgentLog.write("\(owner)：\(name)起来了，进程 \(child.processIdentifier)，等它加载模型")
        let deadline = ContinuousClock.now + startLimit
        while ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(100))
            guard child.isRunning else {
                let failure = Failure(description: "\(name)未能启动（退出码 \(child.terminationStatus)），详细信息位于资料库的 缓存/日志/\(launch.log.lastPathComponent)")
                if process === child { await giveUp(failure) }
                throw failure
            }
            if let text = try? String(contentsOf: portFile, encoding: .utf8), let found = Int(text.trimmingCharacters(in: .whitespacesAndNewlines)),
               await Self.healthy(found) {
                port = found
                return found
            }
        }
        let failure = Failure(description: "\(name)启动超时（\(startLimit.components.seconds) 秒）")
        await giveUp(failure)
        throw failure
    }

    /// 没起来：停掉、队里排着的照这个原因一起作罢（不然一个个接着起、各等一回 startLimit；以前几件一起来时也是同一个原因一起没成）
    private func giveUp(_ failure: Failure) async {
        await turns.drop(failure)
        await quit()
    }

    private static func healthy(_ port: Int) async -> Bool {
        let request = URLRequest(url: URL(string: "http://127.0.0.1:\(port)/health")!, timeoutInterval: 2)
        guard let (data, response) = try? await URLSession(configuration: .ephemeral).data(for: request) else { return false }
        return (response as? HTTPURLResponse)?.statusCode == 200 && (try? JSONDecoder().decode(Health.self, from: data))?.ok == true
    }

    private struct Health: Decodable { let ok: Bool }
}
