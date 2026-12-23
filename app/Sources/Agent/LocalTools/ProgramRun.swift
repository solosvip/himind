import Foundation

// 跑一个外部程序、拿它说的话（本机 AI 工具第 03 张：问版本、看帮助、查登录，在登录 shell 里问程序在哪；第 04、06 张：问本机 AI 工具一句）。
// 要交给它的话经标准输入给（不放进命令行参数，别的程序看得到参数），可以一开始给齐，也可以边听边给（Feed）；
// 它先退了、没读完也不出事（这一路关掉 SIGPIPE）。
// 卡住了停：问一句短命令的到点没跑完；问 AI 的起步多久没出字、出字以后多久没新字（Patience）。
// 停的时候先请它和它起的子进程、孙进程停，grace 内还不停就整棵强行停掉（交互式的 zsh 不理会「停」，它卡住的命令不能留在后台接着跑）；
// 停完了才回。叫它的那件事被取消了也照这样停。它的子进程只认请它停那一刻和强停那一刻还挂在它名下的（够用：要停的都是它直接起的）。
// 标准输出可以逐行交给 lines 听（问 AI 时边出字边看），这样就不攒在 out 里；攒着的两路各最多留 maxOutput 字节，多的读掉不留。
// 程序退出后它留下的子进程还占着管道的，最多再等一秒就不等了。
enum ProgramRun {
    struct Output: Sendable, Equatable {
        /// 退出码；没跑起来、被停掉的是 nil
        var status: Int32?
        /// 标准输出（交给 lines 听的不攒，是空的）
        var out: String
        var err: String
        /// 是这边停掉的：卡住了（timeout）、lines 说够了（enough）、叫它的那件事被取消了（cancelled）
        var stopped: Stop? = nil
    }

    enum Stop: Sendable, Equatable {
        case timeout
        case enough
        case cancelled
    }

    /// lines 听到一行以后怎么办：没什么（nothing）、有进展（progress，「多久没新进展」重新算）、够了（enough，停掉它）
    enum LineVerdict: Sendable, Equatable {
        case nothing
        case progress
        case enough
    }

    /// 多久算卡住：first 起步以后多久没进展就停（没有 quiet 时就是一共多久）；quiet 有进展以后多久没新进展就停；
    /// grace 请它停以后最多等多久再强行停
    struct Patience: Sendable {
        var first: Duration
        var quiet: Duration? = nil
        var grace: Duration = .seconds(1)
    }

    static let maxOutput = 1 << 20
    /// 逐行听时一行最长多少字节，再长当成它说够了（防一直不换行把内存吃满）
    static let maxLine = 16 << 20

    static func run(_ executable: URL, _ arguments: [String], environment: [String: String], in folder: URL,
                    timeout: Duration) async -> Output {
        await run(executable, arguments, environment: environment, in: folder, patience: Patience(first: timeout))
    }

    static func run(_ executable: URL, _ arguments: [String], environment: [String: String], in folder: URL, patience: Patience,
                    feed: Feed? = nil, lines: (@Sendable (String) -> LineVerdict)? = nil) async -> Output {
        let child = RunningChild(patience)
        child.process.executableURL = executable
        child.process.arguments = arguments
        child.process.environment = environment
        child.process.currentDirectoryURL = folder
        let input = feed.map { _ in Pipe() }
        if let input { _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1) }
        child.process.standardInput = input ?? FileHandle.nullDevice
        let out = Pipe(), err = Pipe()
        child.process.standardOutput = out
        child.process.standardError = err
        let said = (Collected(), Collected())
        let drained = (lines.map { listen(out, child, $0) } ?? drain(out, into: said.0), drain(err, into: said.1))
        let status: Int32? = await withTaskCancellationHandler {
            await withCheckedContinuation { done in
                child.process.terminationHandler = { done.resume(returning: $0.terminationStatus) }
                do { try child.process.run() } catch {
                    child.process.terminationHandler = nil
                    try? out.fileHandleForWriting.close()
                    try? err.fileHandleForWriting.close()
                    feed?.close()
                    try? input?.fileHandleForWriting.close()
                    return done.resume(returning: nil)
                }
                if let feed, let input { feed.start(input.fileHandleForWriting) }
                child.watch()
                if Task.isCancelled { child.stop(.cancelled) }
            }
        } onCancel: {
            child.stop(.cancelled)
        }
        await child.finish()
        feed?.close()
        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                for await _ in drained.0 {}
                for await _ in drained.1 {}
            }
            group.addTask { try? await Task.sleep(for: .seconds(1)) }
            await group.next()
            group.cancelAll()
        }
        out.fileHandleForReading.readabilityHandler = nil
        err.fileHandleForReading.readabilityHandler = nil
        let stopped = child.stopped
        return Output(status: stopped == nil ? status : nil, out: said.0.text, err: said.1.text, stopped: stopped)
    }

    private static func drain(_ pipe: Pipe, into box: Collected) -> AsyncStream<Void> {
        AsyncStream { done in
            pipe.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                guard data.isEmpty else { return box.add(data) }
                handle.readabilityHandler = nil
                done.finish()
            }
        }
    }

    /// 一行一行交给 lines；最后没换行的那一截在管道关上时也交过去（退出后一秒还没关上的不等，那一截就不要了）
    private static func listen(_ pipe: Pipe, _ child: RunningChild, _ lines: @escaping @Sendable (String) -> LineVerdict) -> AsyncStream<Void> {
        let pending = Collected(limit: maxLine)
        let hear: @Sendable (Data) -> Void = { line in
            switch lines(String(decoding: line, as: UTF8.self)) {
            case .nothing: break
            case .progress: child.progressed()
            case .enough: child.stop(.enough)
            }
        }
        return AsyncStream { done in
            pipe.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                guard !data.isEmpty else {
                    handle.readabilityHandler = nil
                    let rest = pending.take()
                    if !rest.isEmpty { hear(rest) }
                    return done.finish()
                }
                pending.add(data)
                for line in pending.lines() { hear(line) }
                if pending.full { child.stop(.enough) }
            }
        }
    }
}

/// 跑着的那一个和它的时限（Process 不是 Sendable，经这里加锁用）
private final class RunningChild: @unchecked Sendable {
    let process = Process()
    private let patience: ProgramRun.Patience
    private let lock = NSLock()
    private let started = ContinuousClock.now
    private var lastProgress: ContinuousClock.Instant?
    private var watcher: Task<Void, Never>?
    private var stopping: Task<Void, Never>?
    private var reason: ProgramRun.Stop?

    init(_ patience: ProgramRun.Patience) {
        self.patience = patience
    }

    var stopped: ProgramRun.Stop? { lock.withLock { reason } }

    func progressed() {
        lock.withLock { lastProgress = .now }
    }

    func watch() {
        let task = Task { [self] in
            while !Task.isCancelled {
                let deadline = lock.withLock {
                    guard let quiet = patience.quiet, let lastProgress else { return started + patience.first }
                    return lastProgress + quiet
                }
                let now = ContinuousClock.now
                guard now < deadline else { return stop(.timeout) }
                // 至少一秒看一回：出了字以后要等的（quiet）可能比起步要等的（first）短，睡到原来的点就晚了
                try? await Task.sleep(until: min(deadline, now + .seconds(1)), clock: .continuous)
            }
        }
        lock.withLock { watcher = task }
    }

    /// 先请它和它起的进程停，grace 内都停了就好；还有不停的整棵强行停掉。停的这一段不随 finish 取消。
    /// 连它那一组一起停：Process 起的程序自成一组（组号就是它的进程号），它起的进程都在组里。只照停之前数的名单一个个停，
    /// 数完以后它才起的（正在起、或者收到停的信号才起的）不在名单上，它一退就没人管、一直留在后台（待定第 123 张）
    func stop(_ why: ProgramRun.Stop) {
        lock.withLock {
            guard reason == nil, process.isRunning else { return }
            reason = why
            let pid = process.processIdentifier, grace = patience.grace
            // 只在它真是自成一组时按组停，免得停到 himind 自己那一组
            let group = getpgid(pid) == pid && getpgrp() != pid
            stopping = Task.detached { [self] in
                let tree = Self.descendants(of: pid)
                if group { killpg(pid, SIGTERM) }
                kill(pid, SIGTERM)
                // 另立一组的子孙（组停不到）照名单停
                for one in tree { kill(one, SIGTERM) }
                let until = ContinuousClock.now + grace
                while ContinuousClock.now < until,
                      process.isRunning || (group && killpg(pid, 0) == 0) || tree.contains(where: { kill($0, 0) == 0 }) {
                    try? await Task.sleep(for: .milliseconds(50))
                }
                // 它自己已经退了的不再按它的进程号找：号可能已经给了别的程序。
                // 组号不一样：组里还有进程时，这个号不会给别的程序，按组强行停是安全的
                let running = process.isRunning
                for one in Set(tree + (running ? Self.descendants(of: pid) : [])) { kill(one, SIGKILL) }
                if group { killpg(pid, SIGKILL) }
                if running { kill(pid, SIGKILL) }
            }
        }
    }

    /// 不再盯着；正在停的等它停完
    func finish() async {
        let (watcher, stopping) = lock.withLock { (self.watcher, self.stopping) }
        watcher?.cancel()
        await stopping?.value
    }

    /// 它起的子进程、孙进程（还跑着的）
    private static func descendants(of root: pid_t) -> [pid_t] {
        var all: [pid_t] = [], parents = [root]
        while let parent = parents.popLast() {
            var children = [pid_t](repeating: 0, count: 256)
            let count = proc_listchildpids(parent, &children, Int32(children.count * MemoryLayout<pid_t>.size))
            let found = children.prefix(max(0, min(Int(count), children.count))).filter { $0 > 0 }
            all += found
            parents += found
        }
        return all
    }
}

/// 一路输出，最多留 limit 字节；逐行听时也拿它攒还没换行的那一截
private final class Collected: @unchecked Sendable {
    private let lock = NSLock()
    private let limit: Int
    private var data = Data()
    /// 前面这么多字节里已经找过、没有换行（逐行听时只找新来的，一行很长时不从头一遍遍找）
    private var scanned = 0

    init(limit: Int = ProgramRun.maxOutput) {
        self.limit = limit
    }

    func add(_ more: Data) {
        lock.withLock {
            let room = limit - data.count
            if room > 0 { data.append(more.prefix(room)) }
        }
    }

    /// 攒满了（一行太长）
    var full: Bool { lock.withLock { data.count >= limit } }

    /// 拿走攒着的整行（不带换行），剩下没换行的那一截留着
    func lines() -> [Data] {
        lock.withLock {
            var found: [Data] = []
            var from = 0
            while let end = newline(from: max(from, scanned)) {
                found.append(Data(data[(data.startIndex + from)..<(data.startIndex + end)]))
                from = end + 1
            }
            if from > 0 { data = Data(data[(data.startIndex + from)...]) }
            scanned = data.count
            return found
        }
    }

    /// 从第 offset 个字节起第一个换行在第几个字节
    private func newline(from offset: Int) -> Int? {
        data.withUnsafeBytes { raw -> Int? in
            guard offset < raw.count, let base = raw.baseAddress, let hit = memchr(base + offset, 0x0A, raw.count - offset) else { return nil }
            return base.distance(to: UnsafeRawPointer(hit))
        }
    }

    /// 拿走剩下的全部
    func take() -> Data {
        lock.withLock {
            defer {
                data = Data()
                scanned = 0
            }
            return data
        }
    }

    var text: String { lock.withLock { String(decoding: data, as: UTF8.self) } }
}
