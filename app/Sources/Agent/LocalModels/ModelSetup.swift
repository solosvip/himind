import Foundation
import Shared

// 一个本地模型的下载（搜索第 04 张的语义搜索起，视频转文字第 03 张起几个本地模型共用）：设置「模型」里那一行背后的活。
// 点「下载」以后一步一步来（照 实验/外壳验证 跑通过的那条流程）：
//   1 下 uv  2 装 Python（这两样是「运行环境」）  3 装模型要用的库  4 下模型  5 交给用它的那一层试一回（ModelUser.check），对了才算能用
// 每步做完留记号文件（ModelRuntime、模型文件夹里的 .下完了 .试过了），在了就跳过：暂停、断网、后台重开以后从没做完的那步接着做，下好的不重下。
// 模型照头一回拿到的那份清单下（模型文件夹里的 .清单.json）：下到一半换了下载源、后台重开，都照它核对，不会混着两个版本的文件。
// 下好了自动打开；关掉时服务跟着退出，模型留着（再打开不用重下）；删掉时它的运行环境、模型、下到一半的和用它算出来的（ModelUser.removed）都删，腾出地方。
// 准备期间电脑不睡（屏幕可以关，最多 12 小时），做完、停下就放开。点了「下载」还没下好、没暂停的，后台重开时接着下（AgentService 叫 resume）。
// 版本单改了（himind 升级；本地模型统一管理第 02 张）：已经下好的照旧算下好、开着；用它的那一层起服务前叫 updateIfNeeded，先照新单补装库（同一套步骤，
// 只有装库那步要做，模型不重下，装完照新库再试一回），那一行在下、写「正在更新库」；补装没成、暂停着那一行照下载没成、暂停那样，
// 也和它们一样算用不了（排着的活等着），没点「重试」「继续」前不自己重装。
actor ModelSetup {
    struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    struct Paths: Sendable {
        var runtime: ModelRuntime
        var model: URL
        var log: URL
    }

    private enum Step: Int, CaseIterable {
        case uv, python, packages, model, check

        /// 设置页上「正在下第几样」：0 运行环境（Python），1 库，2 模型
        var part: Int { [0, 0, 1, 2, 2][rawValue] }
    }

    let recipe: ModelRecipe
    let paths: Paths
    private let library: Library
    private let user: any ModelUser
    private let bytes = Bytes()
    private var job: Task<Void, Never>?
    private var step: Step?
    private var error: String?
    /// 下到这台电脑上的占多少：停下、下好、删掉时量一回（运行环境有两三万个文件，不每回都量）；别的模型装好、删掉了也重量（RuntimeTurns.changes）
    private var measured: Int64 = 0
    private var measuredAt = -1
    /// 装 Python、装库时上回量的那几个文件夹各多大（每个最多 5 秒量一回）
    private var walked: [URL: (at: ContinuousClock.Instant, bytes: Int64)] = [:]
    /// 装库这一步开始时下库的缓存有多大（缓存共用、不删：进度看它多了多少）
    private var cacheAtStart: Int64 = 0
    /// 正在做的这一步每秒下多少（待定第 25 张）；换了一步从头量
    private var meter = SpeedMeter()
    private var meterStep: Step?
    /// 这一回是补装（开始时已经下好、只是版本单改过）：那一行写「正在更新库」，进度只看装库那步，做完回到原来开没开
    private var updating = false

    init(library: Library, recipe: ModelRecipe, download: FileDownload, turns: RuntimeTurns, user: any ModelUser) {
        self.library = library
        self.recipe = recipe
        let runtime = ModelRuntime(root: library.folder(.runtimes), cache: library.folder(.cache), recipe: recipe, download: download, turns: turns)
        paths = Paths(runtime: runtime, model: library.folder(.models).appending(path: recipe.downloads.modelFolder),
                      log: library.folder(.cache).appending(path: "日志/\(recipe.log)"))
        self.user = user
    }

    private var key: LocalModelAPI.Key { recipe.key }
    private var name: String { recipe.name }
    private var modelDone: URL { paths.model.appending(path: ".下完了") }
    private var listingFile: URL { paths.model.appending(path: ".清单.json") }
    private var checked: URL { paths.model.appending(path: ".试过了") }
    /// 磁盘上都齐了（正在收尾时 job 还在，设置页照「在下」说，免得先说下好了、开关还没打开）
    private var ready: Bool { FileManager.default.fileExists(atPath: checked.path) && paths.runtime.hasPackages }
    /// 下好了，可版本单改过、还没照新单补装库（第 02 张）
    private var stale: Bool { ready && paths.runtime.packagesStale }
    /// 正在补装：库装完、印记写上以后还要照新库试一回，试完才算补完（用它的那一层等到这时）
    private var reinstalling: Bool { job != nil && updating }

    // MARK: 设置页

    /// 设置「模型」里这一行现在什么样
    func model() async throws -> LocalModelAPI.Model {
        if await paths.runtime.turns.changes != measuredAt { await remeasure() }
        let busy = job != nil
        var stored = try await library.storedModel(key)
        let running = await user.running
        // 问的这一会儿里正好收完尾：上面读的还是收尾以前的，再读一回，免得说成下好了、没打开（待定第 250 张）
        if busy, job == nil { stored = try await library.storedModel(key) }
        // 版本单改过、还没补装的：没补装过、没暂停的照旧算下好（下回用到时自己补）；补装暂停了、没成，照下载那样说，写着是在更新库
        if job == nil, ready, !stale || (!stored.paused && error == nil) {
            return .init(key: key, state: .ready, progress: 100, part: 2, on: stored.on, error: nil, running: running, bytes: measured, memory: recipe.memory)
        }
        let state: LocalModelAPI.Model.State = job != nil ? .downloading : !stored.wanted && !stale ? .none : stored.paused ? .paused : error != nil ? .failed : .downloading
        let (progress, part, current) = state == .none ? (0, 0, nil) : progress()
        return .init(key: key, state: state, progress: progress, part: part, on: false, error: state == .failed ? error : nil, running: running, bytes: measured, memory: recipe.memory,
                     updating: stale || reinstalling, current: current)
    }

    func act(_ action: LocalModelAPI.Action) async throws {
        var stored = try await library.storedModel(key)
        let now = try await model()
        switch (action, now.state) {
        case (.download, .none), (.download, .failed), (.resume, .paused), (.resume, .failed):
            stored.wanted = true
            stored.paused = false
            try await library.setStoredModel(key, stored)
            start()
        case (.pause, .downloading):
            stored.paused = true
            try await library.setStoredModel(key, stored)
            await quiet()
        case (.on, .ready), (.off, .ready):
            stored.on = action == .on
            try await library.setStoredModel(key, stored)
            if action == .off { await user.stop() } else { await user.turnedOn() }
        case (.delete, .ready), (.delete, .paused), (.delete, .failed):
            await quiet()
            try await library.setStoredModel(key, Library.StoredModel())
            await remove()
        default:
            throw Rejection(status: 409, message: refusal(action, now.state))
        }
    }

    /// 后台开起来时：点了「下载」还没下好、没暂停的接着下
    func resume() async {
        guard let stored = try? await library.storedModel(key), stored.wanted, !stored.paused, !ready else { return await remeasure() }
        start()
    }

    func stop() async {
        await quiet()
    }

    /// 下好了、开着：能用（读不到资料库的设置也当不能用）。照新的版本单补装库没成、暂停着的，和下载没成、暂停一样算用不了（第 02 张）：
    /// 排着的活等着、按意思搜只按关键词，点「重试」「继续」接着装；后台重开以后头一回用到再补一回
    func usable() async -> Bool {
        guard (try? await isOn()) == true else { return false }
        return await updateBlocked() == nil
    }

    /// 下好了、试过了没有（不管开没开；不量大小，比 model() 快）
    func downloaded() -> Bool {
        ready
    }

    /// 同上，读不到资料库的设置时照实说（要用它算东西的地方：不把读不到说成「没打开」）
    func isOn() async throws -> Bool {
        guard ready else { return false }
        return try await library.storedModel(key).on
    }

    // MARK: 一步一步来

    /// 合起来下了百分之几、在第几样：做完的步按大小算满，正在做的那步按下了多少字节算；
    /// 装 Python、装库不报字节，看它们往哪个文件夹里下、那里有多大。下库的缓存几个模型共用、装完不删，正在装时看它比这一步开始时多了多少
    /// （另一个模型同时在装库时它下的也算进来，进度会跑在前头，不过不超过这一步的份）；缓存里已经有的（别的模型下过）不再下，这时看克隆进 venv 的有多大。
    /// 没在装（暂停、没下成、后台重开）时只看 venv：缓存里那些可能是别的模型的。
    /// 正在做的那步（下 uv、装 Python、装库、下模型）另外说这一步自己下了多少、每秒多少（current，待定第 25 张）：Python 只占总量的一点点，
    /// 网慢时那一步下完也才 1%，光看总的百分之几分不出是慢还是停了
    private func progress() -> (percent: Int, part: Int, current: LocalModelAPI.Model.Current?) {
        let sizes = recipe.downloads.sizes
        // 补装（第 02 张）：只有装库那步要做，进度照它走、只看下库的缓存多了多少（venv 里旧的库本来就在）
        if stale {
            let grown = step == .packages ? max(0, size(walking: paths.runtime.uvCache) - cacheAtStart) : 0
            let current = step == .packages ? measure(.packages, done: min(grown, sizes.packages), total: sizes.packages) : nil
            if current == nil { meterStep = nil }
            return (min(99, Int(min(grown, sizes.packages) * 100 / max(sizes.packages, 1))), Step.packages.part, current)
        }
        let all = [recipe.downloads.runtime.uv.size, sizes.python, sizes.packages, sizes.model, 0]
        let finished: [Bool] = [paths.runtime.hasUV, paths.runtime.hasPython, paths.runtime.hasPackages,
                                FileManager.default.fileExists(atPath: modelDone.path), ready]
        let current = step ?? Step.allCases.first { !finished[$0.rawValue] } ?? .check
        var got: Int64 = 0
        for one in Step.allCases where finished[one.rawValue] { got += all[one.rawValue] }
        let partial = switch current {
        case .python: size(walking: paths.runtime.pythonFolder)
        case .packages where step == .packages: max(size(walking: paths.runtime.uvCache) - cacheAtStart, size(walking: paths.runtime.venv))
        case .packages: size(walking: paths.runtime.venv)
        // 模型那步看磁盘上已经有的（后台重开以后这一回还没报过字节）
        case .model: max(bytes.current, FileDownload.bytes(in: paths.model))
        default: bytes.current
        }
        if !finished[current.rawValue] { got += min(partial, all[current.rawValue]) }
        let total = all.reduce(0, +)
        // 正在做这一步、它有大小（最后试一回那步没有）才说这一步的；暂停、没下成时 step 是 nil
        let doing = step == current && all[current.rawValue] > 0 && !finished[current.rawValue]
            ? measure(current, done: min(partial, all[current.rawValue]), total: all[current.rawValue]) : nil
        if doing == nil { meterStep = nil }  // 停下以后再接着下，从头量（不把停着的那阵算进去）
        return (min(99, Int(got * 100 / max(total, 1))), current.part, doing)
    }

    /// 这一步下了多少、约多大、每秒多少；换了一步从头量
    private func measure(_ now: Step, done: Int64, total: Int64) -> LocalModelAPI.Model.Current {
        if meterStep != now {
            meter.reset()
            meterStep = now
        }
        return .init(done: done, total: total, speed: meter.add(done))
    }

    /// 一个文件夹多大，5 秒内再问回上回量的（装好的库有两三万个文件，设置页开着时每 0.6 秒问一回进度）
    private func size(walking folder: URL) -> Int64 {
        if let last = walked[folder], ContinuousClock.now - last.at < .seconds(5) { return last.bytes }
        let bytes = FileDownload.bytes(in: folder)
        walked[folder] = (.now, bytes)
        return bytes
    }

    private func start() {
        guard job == nil else { return }
        error = nil
        updating = stale
        job = Task {
            let failure = await prepare()
            await self.finish(failure)
        }
    }

    private func prepare() async -> String? {
        let awake = StayAwake(reason: recipe.awake)
        defer { awake.release() }
        let again = updating  // 补装：库换了，模型照新库再试一回
        do {
            try await run(.uv) { try await self.paths.runtime.fetchUV(progress: self.bytes.add) }
            try await run(.python) { try await self.paths.runtime.installPython() }
            try await run(.packages) { try await self.paths.runtime.installPackages() }
            try await run(.model) { try await self.fetchModel() }
            try await run(.check) { try await self.check(again: again) }
            return nil
        } catch is CancellationError {
            return nil
        } catch {
            AgentLog.write("\(name)：准备到「\(step.map { "\($0)" } ?? "")」停下：\(error)")
            return "\(error)"
        }
    }

    private func run(_ one: Step, _ body: @Sendable () async throws -> Void) async throws {
        try Task.checkCancellation()
        // 先量好再换到这一步：换过去时还没量好，设置页这一下会把缓存里原有的都算成这回下的
        if one == .packages {
            let cache = paths.runtime.uvCache
            cacheAtStart = await Task.detached(priority: .utility) { FileDownload.bytes(in: cache) }.value
        }
        step = one
        bytes.reset()
        try await body()
    }

    /// 做完了（或停下了）：下好了就自动打开、删掉装好以后不再要的缓存；最后才放开 job，设置页这时看到的已经是收好尾的
    private func finish(_ failure: String?) async {
        if failure == nil, ready, !stale {
            // 补装完回到原来开没开（读不到当开着：补装是用到它时才做的）
            let on = updating ? (try? await library.storedModel(key).on) ?? true : true
            try? await library.setStoredModel(key, Library.StoredModel(wanted: false, paused: false, on: on))
            for leftover in paths.runtime.leftovers { try? FileManager.default.removeItem(at: leftover) }
            await paths.runtime.turns.changed()
            if on { await user.turnedOn() }
        }
        await remeasure()
        step = nil
        error = failure
        updating = false
        job = nil
    }

    // MARK: 照新的版本单补装库（第 02 张）
    // 版本单上哪一样改了都补一回（只是别的模型用的那几样改了，uv 看都装好了，几秒就完）

    /// 要用它之前（用它的那一层起服务前叫）：版本单改过的先照新单补装库，正在补装的等它装完。
    /// 补装没成、暂停着：直接说，不自己重装（等用户在设置里点「重试」「继续」；后台重开以后头一回用到再试一回）
    func updateIfNeeded() async throws {
        guard stale || reinstalling else { return }
        if job == nil {
            if let blocked = await updateBlocked() { throw Failure(description: blocked) }
            start()
        }
        await job?.value
        if let blocked = await updateBlocked() { throw Failure(description: blocked) }
        if stale { throw Failure(description: "\(name)的组件更新已停止，请在设置的「模型」中点「继续」") }
    }

    /// 同上，可最多等 limit（按意思搜：外框一个请求最多等 30 秒，补装要几分钟）：补完了、不用补、补不了（没成、暂停着）回 true，还在补回 false
    func updated(within limit: Duration) async -> Bool {
        guard stale || reinstalling, await updateBlocked() == nil else { return true }
        if job == nil { start() }
        let deadline = ContinuousClock.now + limit
        while job != nil, ContinuousClock.now < deadline { try? await Task.sleep(for: .milliseconds(200)) }
        return job == nil
    }

    /// 用到时要先补装库、或者正在补（按意思搜、转文字照它说「在更新库」）；补不了的不算（用不了，照没成说）
    func needsUpdate() async -> Bool {
        if reinstalling { return true }
        guard stale else { return false }
        if job != nil { return true }
        return await updateBlocked() == nil
    }

    /// 补装没成、暂停着：怎么说（转文字差什么、在等的活没成照它说）；不是这样是 nil
    func updateBlocked() async -> String? {
        guard stale, job == nil else { return nil }
        if let error { return "\(name)的组件更新失败：\(error)。请在设置的「模型」中点「重试」" }
        if (try? await library.storedModel(key).paused) == true { return "\(name)的组件更新已暂停，请在设置的「模型」中点「继续」" }
        return nil
    }

    /// 停下正在做的、服务也停掉（暂停、删掉、后台退出）：先停服务，停在「试一回」那步等它加载的马上就停，
    /// 不用等模型加载完；停活的时候它要是刚又起来了，再停一回
    private func quiet() async {
        await user.stop()
        await halt()
        await user.stop()
    }

    /// 停下正在做的，等它真停了（下到一半的 .part 写好、装东西的程序退了）
    private func halt() async {
        guard let running = job else { return }
        running.cancel()
        await running.value
        await remeasure()
    }

    /// 下模型：一个一个下载源试，清单拿不到、某个文件几回都下不动、开头太慢（SlowSources）就换下一个（已经下好、核对过的不重下，
    /// 下到一半的接着下）
    private func fetchModel() async throws {
        if FileManager.default.fileExists(atPath: modelDone.path) { return }
        try await ModelRuntime.fastestThatWorks(recipe.downloads.model.map { source in
            { judging in try await ModelRuntime.watchingSpeed(of: self.paths.model, judging) { try await self.fetchModel(from: source) } }
        }, slow: recipe.downloads.runtime.slow, what: recipe.fetchModel, owner: name)
        FileManager.default.createFile(atPath: modelDone.path, contents: nil)
    }

    private func fetchModel(from source: ModelSource) async throws {
        let files = try await listing(from: source)
        bytes.reset()
        for file in files {
            let place = recipe.downloads.place(of: file.path)
            try await paths.runtime.download.file(from: source.file(place.id, place.file), to: paths.model.appending(path: file.path),
                                                  sha256: file.sha256, size: file.size, progress: bytes.add)
        }
    }

    /// 照哪份清单下：存着的优先（上回从哪个下载源拿的都照它），没有才问这个下载源要，要到了先存下来
    private func listing(from source: ModelSource) async throws -> [ModelSource.File] {
        if let data = try? Data(contentsOf: listingFile), let saved = try? JSONDecoder().decode([ModelSource.File].self, from: data) { return saved }
        var files: [ModelSource.File] = []
        for part in recipe.downloads.places {
            let request = URLRequest(url: source.listing(part.id), timeoutInterval: 30)
            let (data, response) = try await URLSession(configuration: paths.runtime.download.network).data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard status == 200 else { throw Failure(description: "获取模型清单时，下载源返回错误（\(status)）") }
            let some = try source.files(data)
            guard !some.isEmpty else { throw Failure(description: "模型清单为空") }
            files += some.map { .init(path: part.path($0.path), size: $0.size, sha256: $0.sha256) }
        }
        try FileManager.default.createDirectory(at: paths.model, withIntermediateDirectories: true)
        try JSONEncoder().encode(files).write(to: listingFile, options: .atomic)
        return files
    }

    /// 交给用它的那一层试一回：对了才算能用。补装完（again）库换了，再试一回；试不过把装库的印记改回没对上，那一行照没成说、点「重试」再补
    private func check(again: Bool) async throws {
        if !again, FileManager.default.fileExists(atPath: checked.path) { return }
        do {
            try await user.check(paths)
        } catch {
            if again { paths.runtime.forgetPackages() }
            throw error
        }
        FileManager.default.createFile(atPath: checked.path, contents: nil)
    }

    /// 删掉：它的运行环境、模型，连同用它算出来的；共用的 uv、Python 别的模型还要（装着，或者点了下载还没下好）就留着。
    /// 排在共用那两样的队里删：不会删到别的模型正在装的
    private func remove() async {
        let (runtime, model, library, key) = (paths.runtime, paths.model, library, key)
        _ = try? await runtime.turns.run {
            // 排上队以后再看别的模型要不要共用的：排队这会儿别的模型可能刚点了下载
            var others = runtime.othersInstalled
            for other in LocalModelAPI.Key.allCases where other != key {
                if (try? await library.storedModel(other).wanted) == true { others = true }
            }
            for one in runtime.owned(others: others) + [model] { try? FileManager.default.removeItem(at: one) }
            // 别的模型还要：下库的缓存不整个删（它可能正在用），交给 uv 清；它正在装库时 uv 等它装完，不让删掉这一下跟着等
            if others {
                Task.detached {
                    do { try await runtime.cleanCache() } catch { AgentLog.write("\(runtime.recipe.name)：删掉以后下库的缓存没清成：\(error)") }
                }
            }
        }
        await runtime.turns.changed()
        await user.removed()
        error = nil
        await remeasure()
    }

    /// 占多少：它的运行环境、模型，加上用它算出来的（共用的 uv、Python 别的模型也装着时不算它的：删它腾不出那些）
    private func remeasure() async {
        measuredAt = await paths.runtime.turns.changes
        let urls = paths.runtime.counted(others: paths.runtime.othersInstalled) + [paths.model]
        let files = await Task.detached(priority: .utility) { urls.reduce(0) { $0 + FileDownload.bytes(in: $1) } }.value
        measured = files + (await user.extraBytes)
    }

    private func refusal(_ action: LocalModelAPI.Action, _ state: LocalModelAPI.Model.State) -> String {
        switch state {
        case .downloading: "\(name)正在下载，请先暂停\(action == .delete ? "再删除" : "")"
        case .ready: "\(name)已下载"
        case .none: "\(name)尚未下载"
        case .paused: "\(name)的下载已暂停，请先继续下载"
        case .failed: "\(name)下载失败，请先重试"
        }
    }
}

/// 用这个模型的那一层（语义搜索的向量服务，SemanticUse）：ModelSetup 管下载，它管下好以后怎么试、服务起停、连带的东西
protocol ModelUser: Sendable {
    /// 下好以后试一回（起服务算一句），不对就抛：说清哪里不对
    func check(_ paths: ModelSetup.Paths) async throws
    /// 服务这会儿起着没有（模型在内存里）
    var running: Bool { get async }
    /// 服务停掉（暂停、关掉、删掉、后台退出）
    func stop() async
    /// 打开了（下好自动打开、点了「打开」）
    func turnedOn() async
    /// 删掉模型时连带删的（语义搜索：算好的语义索引）
    func removed() async
    /// 用它算出来、存在资料库里的占多少（算进设置页那一行的「占用」）
    var extraBytes: Int64 { get async }
}
