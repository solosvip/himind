import Foundation
import Shared

// 打开语义搜索（搜索第 04 张，规格 .scratch/搜索/spec.md 用户故事 1～3、7）：设置「模型」那一行。
// 下载、暂停、接着下、打开关掉、删掉都是本地模型共用的那一套（LocalModels/ModelSetup）：运行环境（uv、Python）、PyTorch 和库、向量模型，
// 下完起向量服务试算一句，数对了才算能用。这里是语义搜索自己的：算向量（第 05 张起）、打开时叫排着的接着算、删掉时连同算好的语义索引一起删。
// 向量也可以找接口要（待定第 303 张，VectorSource）：搜索、知识库、队伍都只问这里，不用知道是谁算的。只有看画面的（配图、图片自动归类）和
// 共享给别的程序的一直用本机那个。接口的不占内存、不用等它起来，下面问内存、问装没装库的几样都当没这回事。
struct SemanticSetup: Sendable {
    private let library: Library
    private let models: AIModelBook
    private let setup: ModelSetup
    private let use: SemanticUse
    private let rest = VectorRest()

    init(library: Library, models: AIModelBook, sources: SemanticSources, download: FileDownload, turns: RuntimeTurns, service: EmbeddingService,
         script: URL?) {
        (self.library, self.models) = (library, models)
        use = SemanticUse(library: library, service: service, script: script, dimensions: sources.dimensions)
        let recipe = ModelRecipe(key: .semantic, name: "语义搜索", memory: Self.memory, downloads: sources.downloads, venv: "向量服务", staging: "uv",
                                 installPackages: "安装 PyTorch 和模型所需的库", fetchModel: "下载向量模型", log: "向量服务.log",
                                 awake: "himind: preparing semantic search")
        setup = ModelSetup(library: library, recipe: recipe, download: download, turns: turns, user: use)
    }

    // MARK: 设置页

    /// 设置「模型」里语义搜索那一行
    func model() async throws -> LocalModelAPI.Model {
        try await setup.model()
    }

    func act(_ action: LocalModelAPI.Action) async throws {
        try await setup.act(action)
    }

    /// 后台开起来时：点了「下载」还没下好、没暂停的接着下
    func resume() async {
        await setup.resume()
    }

    func stop() async {
        await setup.stop()
    }

    // MARK: 找谁算（待定第 303 张）

    /// 读不到设置的当没选
    func source() async -> VectorSource { (try? await library.vectorSource()) ?? .none }

    /// 「语义搜索」选了本机那个：没开着的打开，没下好的说清去哪下
    func turnOn() async throws {
        let model = try await setup.model()
        guard model.state == .ready else { throw AIModelBook.noLocalVectors }
        if !model.on { try await setup.act(.on) }
    }

    /// 本机那个下好了、开着：看画面的、给别的程序的照它，不管语义搜索选了谁
    func localUsable() async -> Bool { await setup.usable() }

    /// 按意思搜得了图片、视频画面：只有本机那个看得懂
    func seesPictures() async -> Bool { await source() == .local }

    /// 问接口没问通，歇到几点
    func resting() async -> VectorRest.State? { await source().online == nil ? nil : rest.current(library.now()) }
    /// 不歇了，马上再试
    func again() async { await rest.over() }

    /// 分数换算到本机那把尺子上：asked 是问话比内容，alike 是内容比内容
    func scales() async -> (asked: VectorScale, alike: VectorScale) { await source().online.map { ($0.asked, $0.alike) } ?? (.same, .same) }

    // MARK: 给搜索用（第 05 张起）

    /// 能算向量、能按意思搜：选了接口，或者本机那个下好了、开着（「开始使用」清单也照它打勾）
    func usable() async -> Bool {
        switch await source() {
        case .none: false
        case .local: await setup.usable()
        case .online: true
        }
    }

    /// 一段算出来几个数
    func dimensions() async -> Int { await source().online?.dimensions ?? use.dimensions }

    /// 向量服务这会儿起着（模型在内存里，搜一句马上出来）
    var loaded: Bool {
        get async { if await source().online != nil { true } else { await use.running } }
    }

    /// 本机那个这会儿在内存里（给别的程序看的）
    var localLoaded: Bool {
        get async { await use.running }
    }

    /// 向量模型的队里排着几回（检查看别的程序的请求排上了没有）
    var queued: Int {
        get async { await use.service.queued }
    }

    /// 干活时叫什么（内存统筹的提示和状态里：「建索引正在执行」）、约占多少内存（实验/向量模型测试：一条一条算时显卡最高 4.7 GB、进程自己 1.3 GB）
    static let work = "建立索引"
    /// 按意思搜时叫什么：内存不够时后台的转文字给它让路，详情里写「让搜索先用」（第 04 张）
    static let searchWork = "搜索"
    static let memory: Int64 = 6_000_000_000

    /// 建索引的一条收藏算一件活（ModelService.session）：算到一半不被内存统筹停掉
    func session<T: Sendable>(_ body: @Sendable () async throws -> T) async throws -> T {
        if await source().online != nil { return try await body() }
        return try await use.service.session(body)
    }

    /// 因为内存不够排着在等谁（设置「本地处理」里写）
    func waitingFor() async -> String? { await source().online == nil ? await use.service.waitingFor() : nil }
    /// 现在开始要不要等、等谁（点了「现在开始」「现在处理」以后的提示条）
    func wouldWait() async -> String? { await source().online == nil ? await localWait() : nil }
    /// 要用本机那个的话等不等（配图只用它）
    func localWait() async -> String? { await use.service.wouldWait() }

    /// 版本单改过、下回用之前要先补装库、或者正在补（按意思搜这时说「正在更新语义搜索要用的库」）
    func needsUpdate() async -> Bool { await source().online == nil ? await localNeedsUpdate() : false }
    func localNeedsUpdate() async -> Bool { await setup.needsUpdate() }

    /// 要补装的先开始补，最多等 limit：补完了（或者不用补、补不了）回 true
    func updated(within limit: Duration) async -> Bool { await source().online == nil ? await setup.updated(within: limit) : true }

    /// 每条一段向量。urgent：按意思搜的那一句（本机的算完内存统筹再留一分钟，让路的接着等；接口的最多等 patience）
    func vectors(_ texts: [String], instruction: String?, urgent: Bool = false) async throws -> [[Float]] {
        guard let model = await source().online else { return try await localVectors(texts, instruction: instruction, urgent: urgent) }
        guard !texts.isEmpty else { return [] }
        let asker = try await models.vectors(model, hurry: urgent)
        if urgent {
            guard let found = try await Deadline.within(Self.patience, { try await asker.vectors(texts, asking: instruction) }) else {
                throw AIClient.Failure(message: "向量模型的接口 \(Self.patience) 没有响应")
            }
            return found
        }
        guard await resting() == nil else { throw VectorResting() }
        do {
            let found = try await AskAgain.$queued.withValue(true) { try await asker.vectors(texts, asking: instruction) }
            await rest.over()
            return found
        } catch let failure as AIClient.Failure {
            if !Task.isCancelled { await rest.failed(failure, library.now()) }
            throw failure
        }
    }

    /// 有人在搜：接口这么久没回，这一回按字找
    static let patience: Duration = .seconds(8)

    /// 本机那个算的：开着、下好了才算
    func localVectors(_ texts: [String], instruction: String?, urgent: Bool = false) async throws -> [[Float]] {
        try await use.service.embed(texts, instruction: instruction, using: try await launchIfOn(), who: urgent ? .search : .himind)
    }

    /// 配图时一篇算一件活（只用本机那个）
    func localSession<T: Sendable>(_ body: @Sendable () async throws -> T) async throws -> T { try await use.service.session(body) }

    /// 按意思搜要用向量模型：内存不够时叫后台在做的别的本地模型马上让路，回让路的那几个干活时叫什么（「转写」）
    func makeRoom() async -> [String] { await source().online == nil ? await use.service.makeRoom() : [] }

    /// 外来的算一段（共享给本机其他程序，docs/adr/0018）：开着、下好了才算，排在 himind 的活后面；太长的不截断（见 EmbeddingService.embedOutside）
    func outsideVector(_ text: String, instruction: String?) async throws -> (vector: [Float], tokens: Int) {
        try await use.service.embedOutside(text, instruction: instruction, limit: SemanticSources.maxTokens, using: try await launchIfOn())
    }

    /// 向量模型下在哪（共享时照它里面的清单算版本）
    var modelFolder: URL { setup.paths.model }

    /// 同上，算的是几张图（照路径读）；读不出来的那张是 nil
    func vectors(images: [URL]) async throws -> [[Float]?] {
        try await use.service.embed(images: images, using: try await launchIfOn())
    }

    /// 开着、下好了才算：向量服务照什么起
    private func launchIfOn() async throws -> EmbeddingService.Launch {
        guard try await setup.isOn() else { throw Rejection(status: 409, message: "语义搜索未开启") }
        try await setup.updateIfNeeded()  // 版本单改过的先补装库（本地模型统一管理第 02 张）
        return try use.launch(setup.paths)
    }
}

/// 语义搜索怎么用下好的模型：起向量服务试算一句、打开时叫排着的接着算、删掉时连同算好的语义索引（第 05 张起）
private struct SemanticUse: ModelUser {
    let library: Library
    let service: EmbeddingService
    let script: URL?
    let dimensions: Int

    /// 起向量服务试算一句：回来的数对了才算能用
    func check(_ paths: ModelSetup.Paths) async throws {
        let vector = try await service.embed(["你好"], instruction: nil, using: try launch(paths))
        guard vector.first?.count == dimensions else {
            throw ModelSetup.Failure(description: "向量的维度不正确：\(vector.first?.count ?? 0)，应为 \(dimensions)")
        }
    }

    func launch(_ paths: ModelSetup.Paths) throws -> EmbeddingService.Launch {
        guard let script else { throw EmbeddingService.Failure(description: "himind 中缺少向量服务的脚本") }
        return .init(python: paths.runtime.python, script: script, model: paths.model, log: paths.log)
    }

    var running: Bool {
        get async { await service.running }
    }

    func stop() async {
        await service.stop()
    }

    /// 打开了：排着的接着算（第 05 张），等着看图的提示词配图（提示词第 12 张）
    func turnedOn() async {
        library.semanticBell.ring()
        library.knowledgeBell.ring()
        library.promptBell.ring()
    }

    func removed() async {
        do { try await library.localModelRemoved() } catch { AgentLog.write("语义搜索：算好的向量没删成：\(error)") }
    }

    var extraBytes: Int64 {
        get async { await library.semanticIndexBytes }
    }
}
