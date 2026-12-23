import Foundation

// 本地模型的运行环境（搜索第 04 张起，照 实验/外壳验证 跑通过的那条流程；视频转文字第 03 张起几个本地模型共用）：都在资料库的「运行环境」里——
//   uv            装 Python 用的小工具（从 PyPI 下它的 wheel，解开拿出程序）    几个本地模型共用
//   python/       uv 装的 Python                                             几个本地模型共用
//   <venv>/       一个本地模型自己的 venv（它要的库装在这里，比如语义搜索的「向量服务」）
// 每样装完留一个记号文件，在了就跳过；中途断了重开，从没装完的那样接着装。共用的两样一次只让一个模型装（RuntimeTurns）。
// uv 只用资料库里自己的目录和这里给的下载源，不读、不写用户电脑上别处的 uv 配置和缓存。
// 库的版本照共用的版本单（PackageVersions），uv 下库的缓存几个本地模型共用、装完不删（docs/adr/0012）：两边都要的库只下一回；
// 装进各自 venv 用克隆（APFS），同一个文件在硬盘上只占一份。删掉一个模型时缓存整个清掉（另一个的库在它自己的 venv 里，不靠缓存）。
struct ModelRuntime: Sendable {
    struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    let root: URL
    let cache: URL
    /// 这个模型是什么：要下的、它的 venv 和 uv 缓存叫什么、没装成时怎么说
    let recipe: ModelRecipe
    let download: FileDownload
    /// 几个模型共用的：装 uv、Python 和删掉它们时排队
    let turns: RuntimeTurns

    private var sources: RuntimeSources { recipe.downloads.runtime }
    /// 日志和没装成时说是谁的（「语义搜索」）
    private var owner: String { recipe.name }

    var uv: URL { root.appending(path: "uv") }
    var pythonFolder: URL { root.appending(path: "python") }
    var venv: URL { root.appending(path: recipe.venv) }
    var python: URL { venv.appending(path: "bin/python") }
    /// uv 下库的缓存：几个本地模型共用、装完不删（设置页看它比开始装时多了多少，估装库下到哪了）
    var uvCache: URL { cache.appending(path: "uv") }
    /// 下 uv 时的中转（各模型各用各的：一个装好删它不碍着另一个正在下）
    private var staging: URL { cache.appending(path: "下载/\(recipe.staging)") }
    /// 装好以后不再要的：下载中转；还有 v0.4.156 以前它自己那份 uv 缓存（装到一半停下时留着的）
    var leftovers: [URL] { [staging] + (recipe.oldCache.map { [cache.appending(path: $0)] } ?? []) }
    /// 删掉这个模型时删的：它自己的 venv、缓存里它的那两样；别的模型没装、也没在下（others 是 false）时连共用的 uv、Python 和下库的缓存
    func owned(others: Bool) -> [URL] { (others ? [] : [uv, pythonFolder, uvCache]) + [venv] + leftovers }
    /// 算在这个模型头上占多少的：和删掉时一样，只是不算下库的缓存（缓存里的文件和 venv 里的是克隆，硬盘上是同一份）
    func counted(others: Bool) -> [URL] { owned(others: others).filter { $0 != uvCache } }

    /// 「运行环境」里有别的模型的 venv（除了共用的 uv、python 和自己的）
    var othersInstalled: Bool {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
        return names.contains { ![uv.lastPathComponent, pythonFolder.lastPathComponent, recipe.venv].contains($0) && !$0.hasPrefix(".") }
    }

    private var pythonDone: URL { pythonFolder.appending(path: ".装好了") }
    private var packagesDone: URL { venv.appending(path: ".装好了") }
    /// 装库时交给 uv 当约束的版本单（留在 venv 里：看得出这个环境是照哪一份装的）
    var constraintsFile: URL { venv.appending(path: "版本单.txt") }

    var hasUV: Bool { FileManager.default.isExecutableFile(atPath: uv.path) }
    var hasPython: Bool { FileManager.default.fileExists(atPath: pythonDone.path) }
    var hasPackages: Bool { FileManager.default.fileExists(atPath: packagesDone.path) }

    /// 印记：照哪一份装的——版本单，加上这个模型要的那几样；装好时写进 .装好了（本地模型统一管理第 02 张）
    private var stamp: String {
        get throws { sources.constraints + "要装：" + (try recipe.downloads.pinned).joined(separator: " ") + "\n" }
    }

    /// 装好了，可照的不是现在这一份（himind 升级改了版本单、改了要装的；第 02 张以前装的 .装好了 是空的）：下回用之前照新单补装
    var packagesStale: Bool {
        hasPackages && (try? String(contentsOf: packagesDone, encoding: .utf8)) != (try? stamp)
    }

    /// 下 uv：一个一个下载源试（开头太慢也换，SlowSources），下完核对 sha256，解开把程序放到 运行环境/uv
    func fetchUV(progress: @escaping @Sendable (Int64) -> Void) async throws {
        try await turns.run { try await fetchUVInTurn(progress: progress) }
    }

    private func fetchUVInTurn(progress: @escaping @Sendable (Int64) -> Void) async throws {
        if hasUV { return progress(sources.uv.size) }
        let folder = staging
        let wheel = folder.appending(path: "uv-\(sources.uv.version).whl")
        // 换了下载源接着下时，FileDownload 先把 .part 里已有的再报一回：每个源开头先把前面报过的扣回去，不算两遍（待定第 159 张）
        let reported = Bytes()
        try await Self.fastestThatWorks(sources.uv.urls.map { url in
            { judging in
                progress(-reported.take())
                try await Self.watchingSpeed(of: folder, judging) {
                    try await download.file(from: url, to: wheel, sha256: sources.uv.sha256, size: sources.uv.size) { bytes in
                        reported.add(bytes)
                        progress(bytes)
                    }
                }
            }
        }, slow: sources.slow, what: "下载 uv", owner: owner)
        let unpacked = folder.appending(path: "解开")
        try? FileManager.default.removeItem(at: unpacked)
        try await Self.run(URL(filePath: "/usr/bin/ditto"), ["-x", "-k", wheel.path, unpacked.path], owner: owner)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: uv)
        try FileManager.default.moveItem(at: unpacked.appending(path: "uv-\(sources.uv.version).data/scripts/uv"), to: uv)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: uv.path)
        try? FileManager.default.removeItem(at: unpacked)
    }

    /// uv 装 Python：国内源装不上换官方源
    func installPython() async throws {
        try await turns.run { try await installPythonInTurn() }
    }

    private func installPythonInTurn() async throws {
        if hasPython { return }
        // uv 边下边解开在 python/.temp 里（这台 Mac 上试过）；卡住、暂停被停掉的那一回它来不及收拾：换下一个源之前清掉，
        // 这一步不管成没成、停没停，最后也清掉（uv 下 Python 不会接着断点下，留着没用）
        let scratch = pythonFolder.appending(path: ".temp")
        defer { try? FileManager.default.removeItem(at: scratch) }
        let stall = Stall(folders: [pythonFolder, uvCache], after: sources.stall)
        try await Self.fastestThatWorks(sources.python.map { mirror in
            { watch in
                try? FileManager.default.removeItem(at: scratch)
                try await Self.run(uv, ["python", "install", sources.pythonVersion], environment: environment(pythonMirror: mirror), owner: owner, stall: watch)
            }
        }, stall: stall, slow: sources.slow, what: "安装 Python", owner: owner)
        FileManager.default.createFile(atPath: pythonDone.path, contents: nil)
    }

    /// 建 venv、装库（一个镜像装不上换下一个），再先加载一遍，最后写下印记。
    /// 装好了、版本单改过的（packagesStale）是补装：不重建 venv，照新单装进去（换了版本的换掉，多出来的留着），没装完 .装好了 里还是旧的印记、下回接着补
    func installPackages() async throws {
        if hasPackages, !packagesStale { return }
        let stamp = try stamp
        if !hasPackages {
            try await Self.run(uv, ["venv", venv.path, "--python", sources.pythonVersion, "--clear"], environment: environment(), owner: owner)
        }
        try Data(sources.constraints.utf8).write(to: constraintsFile, options: .atomic)
        let install = ["pip", "install", "--python", python.path, "--constraints", constraintsFile.path] + (try recipe.downloads.pinned)
        // 下的库先进缓存，再克隆进 venv：两处都不长才算卡住。缓存几个模型共用、装库不排队：另一个模型这时也在下库，
        // 它下的也算进展，这边卡住的要等那边下完再过时限才停（会多等一阵，不会一直卡着）
        let stall = Stall(folders: [uvCache, venv], after: sources.stall)
        try await Self.fastestThatWorks(sources.pypi.map { index in
            { watch in try await Self.run(uv, install, environment: environment(index: index), owner: owner, stall: watch) }
        }, stall: stall, slow: sources.slow, what: recipe.installPackages, owner: owner)
        try await Self.run(python, ["-I", "-c", "import " + recipe.downloads.warm.joined(separator: ", ")], environment: Self.bare, owner: owner)
        try Data(stamp.utf8).write(to: packagesDone, options: .atomic)
    }

    /// 补装完试不过（第 02 张）：印记清空，当成没对上新单，下回点「重试」再补
    func forgetPackages() {
        try? Data().write(to: packagesDone, options: .atomic)
    }

    /// 清掉下库的缓存（删掉一个模型、别的模型还装着时）：交给 uv 清，不加 --force——别的模型这时正用着缓存装库，uv 照它自己的「在用」检查办，不硬删
    func cleanCache() async throws {
        guard hasUV else { return }
        try await Self.run(uv, ["cache", "clean"], environment: environment(), owner: owner)
    }

    /// 跑 Python 时只给最少的环境变量（不让用户电脑上的 Python 设置混进来）
    static var bare: [String: String] { ["PATH": "/usr/bin:/bin", "HOME": NSHomeDirectory(), "PYTHONNOUSERSITE": "1"] }

    private func environment(pythonMirror: String? = nil, index: String? = nil) -> [String: String] {
        var env = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("UV_") && !["VIRTUAL_ENV", "PYTHONPATH", "PYTHONHOME", "CONDA_PREFIX"].contains($0.key) }
        env["UV_CACHE_DIR"] = uvCache.path
        // 从缓存放进 venv 用克隆（macOS 上 uv 本来就是这样，写明白）：缓存不删以后，同一个文件硬盘上只占一份
        env["UV_LINK_MODE"] = "clone"
        env["UV_PYTHON_INSTALL_DIR"] = pythonFolder.path
        if let pythonMirror { env["UV_PYTHON_INSTALL_MIRROR"] = pythonMirror }
        if let index { env["UV_DEFAULT_INDEX"] = index }
        env["UV_PYTHON_PREFERENCE"] = "only-managed"
        env["UV_NO_CONFIG"] = "1"
        return env
    }

    /// 下东西的那几步（装 Python、装库）盯着它往哪里下：这几个文件夹合起来 after 这么久一点没变大，就算卡住；
    /// 给了 slow 的，开头那一阵太慢也停掉（SlowSources）
    struct Stall: Sendable {
        let folders: [URL]
        let after: Duration
        var slow: RuntimeSources.Slow? = nil

        /// 时限说成人话：「2 分钟」「1 秒」
        var limitText: String {
            let seconds = Int(after.components.seconds)
            if seconds == 0 { return "\(after.components.attoseconds / 1_000_000_000_000_000) 毫秒" }
            return seconds >= 60 && seconds % 60 == 0 ? "\(seconds / 60) 分钟" : "\(seconds) 秒"
        }
    }

    /// 跑一个程序，等它跑完、说的话读完；没跑成说它最后几行输出。这件活被取消（暂停、关掉）时把它停掉。
    /// 给了 stall 的：一阵子没进展就把它停掉、当没成（fastestThatWorks 接着换下一个下载源）
    static func run(_ executable: URL, _ arguments: [String], environment: [String: String]? = nil, owner: String, stall: Stall? = nil) async throws {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        if let environment { process.environment = environment }
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        let tail = OutputTail()
        // 读到头（管道那头关了）才算读完：程序说完一句马上退出时，退出比最后那句先到（待定第 49 张：没成的原因只剩「没跑成（退出码 1）」）。
        // 和备份读 restic 一个读法（Restic.lines）
        let drained = AsyncStream<Void> { done in
            pipe.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                guard data.isEmpty else { return tail.add(data) }
                handle.readabilityHandler = nil
                done.finish()
            }
        }
        let launch = Launch(process)
        let watchdog = stall.map { stall in Task.detached(priority: .utility) { await Self.watch(stall, launch) } }
        defer { watchdog?.cancel() }  // 起不来、被停下抛出去时也收掉
        let status: Int32 = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { c in
                process.terminationHandler = { c.resume(returning: $0.terminationStatus) }
                do { try launch.start() } catch { c.resume(throwing: error) }
            }
        } onCancel: {
            launch.stop()
        }
        watchdog?.cancel()
        for await _ in drained {}  // 程序已经退出了：管道里剩下的读完就到头
        try Task.checkCancellation()
        // 自己做完了（退出码 0）就算成，哪怕同一刻正好到了时限
        let which = "\(owner)：\(executable.lastPathComponent) \(arguments.prefix(2).joined(separator: " "))"
        if let stall, status != 0, let halt = launch.halted {
            if case .slow(let tooSlow) = halt { throw tooSlow }
            AgentLog.write("\(which) \(stall.limitText)没有进展，停掉它：\(tail.lines.suffix(5).joined(separator: "\n"))")
            throw Failure(description: "\(stall.limitText)没有进展，网络可能已中断")
        }
        if status != 0 {
            let said = tail.lines.suffix(3).joined(separator: "；")
            AgentLog.write("\(which) 退出码 \(status)：\(tail.lines.suffix(20).joined(separator: "\n"))")
            throw Failure(description: said.isEmpty ? "\(executable.lastPathComponent) 运行失败（退出码 \(status)）" : said)
        }
    }
}

extension ModelRuntime {
    /// 隔一会儿量一回那几个文件夹，量到的和上回一样、而且已经这样 after 这么久了，就停掉它（量一回要走遍缓存里两三万个文件，所以不量得太勤）。
    /// 给了 slow 的，开头那一阵过完算一回平均，太慢也停掉（只算这一回）
    fileprivate static func watch(_ stall: Stall, _ launch: Launch) async {
        let every = min(stall.after / 8, stall.slow.map { $0.within / 3 } ?? .seconds(10), .seconds(10))
        func measure() -> Int64 { stall.folders.reduce(0) { $0 + FileDownload.bytes(in: $1) } }
        let first = measure(), began = ContinuousClock.now
        var last = first, since = began, judged = stall.slow == nil
        while !Task.isCancelled {
            try? await Task.sleep(for: every)
            if Task.isCancelled { return }
            let now = measure()
            let took = began.duration(to: .now)
            if !judged, let slow = stall.slow, took >= slow.within {
                judged = true
                if let tooSlow = slow.judge(now - first, over: took) { return launch.halt(.slow(tooSlow)) }
            }
            if now != last {
                (last, since) = (now, .now)
            } else if since.duration(to: .now) >= stall.after {
                return launch.halt(.stuck)
            }
        }
    }
}

/// 起、停一个程序（停下可能落在它还没起来的时候：刚建好、正在换下一个下载源）：先停了就不再起；起来了才停它。
/// 系统对还没启动的程序 terminate 会抛异常、整个后台退出（2026-11-26 补装库时点暂停撞上过，ModelRuntimeRunTests）
private final class Launch: @unchecked Sendable {
    private let lock = NSLock()
    private let process: Process
    private var started = false
    private var stopped = false
    private var why: Halt?

    /// 盯着它的那边为什么停掉它：卡住了、开头太慢
    enum Halt {
        case stuck
        case slow(ModelRuntime.TooSlow)
    }

    init(_ process: Process) {
        self.process = process
    }

    func start() throws {
        try lock.withLock {
            if stopped { throw CancellationError() }
            try process.run()
            started = true
        }
    }

    func stop() {
        lock.withLock {
            stopped = true
            if started, process.isRunning { process.terminate() }
        }
    }

    /// 卡住了、太慢：照停下一样停掉，记下为什么。还没起来的不算（不然起的时候当成被停下，换源变成了暂停）
    func halt(_ reason: Halt) {
        lock.withLock {
            guard started else { return }
            why = reason
            stopped = true
            if process.isRunning { process.terminate() }
        }
    }

    var halted: Halt? { lock.withLock { why } }
}

/// 一个程序最后说的几十行（没跑成时拿来说原因、写进后台日志）
private final class OutputTail: @unchecked Sendable {
    private let lock = NSLock()
    private var buffer = Data()
    private var kept: [String] = []

    func add(_ data: Data) {
        lock.withLock {
            buffer.append(data)
            while let newline = buffer.firstIndex(of: 0x0A) {
                let line = String(decoding: buffer[buffer.startIndex..<newline], as: UTF8.self).trimmingCharacters(in: .whitespaces)
                buffer.removeSubrange(buffer.startIndex...newline)
                if !line.isEmpty { kept.append(line) }
                if kept.count > 40 { kept.removeFirst(kept.count - 40) }
            }
        }
    }

    var lines: [String] {
        lock.withLock {
            let rest = String(decoding: buffer, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            return rest.isEmpty ? kept : kept + [rest]
        }
    }
}
