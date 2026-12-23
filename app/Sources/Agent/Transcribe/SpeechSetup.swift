import Foundation
import Shared

// 本地语音识别（视频转文字第 03 张）：设置「模型」里的第二行。下载、暂停、接着下、打开关掉、删掉是本地模型共用的那一套（LocalModels/ModelSetup）：
// 运行环境（uv、Python，和语义搜索共用一份）、MLX 和库、Qwen3-ASR 1.7B，下完起语音识别服务试转一秒钟的静音，回得了话才算能用。
// 这里是它自己的：转文字时给 Transcriber 一个本机的引擎（LocalSpeech）；打开时叫排着的接着转。
struct SpeechSetup: Sendable {
    private let setup: ModelSetup
    private let use: SpeechUse

    /// 应用里带的那份脚本（打包时放进 Contents/Resources，工具/打包应用.sh）
    static var bundledScript: URL? { Bundle.main.url(forResource: "speech_service", withExtension: "py") }

    /// 干活时叫什么（内存统筹的提示和状态里：「转写正在执行」）、约占多少内存（实验/转文字测评：1.7B 显卡最高 4.1 GB）
    static let work = "转写"
    static let memory: Int64 = 4_500_000_000

    /// memory：内存统筹（检查里不写的，不看内存）
    init(library: Library, downloads: ModelDownloads, download: FileDownload, turns: RuntimeTurns, idle: Duration, script: URL?, memory: MemoryGate? = nil) {
        let service = ModelService(name: "语音识别服务", owner: "本地语音识别", idle: idle,
                                   memory: memory.map { .init(gate: $0, key: .asr, work: Self.work, need: Self.memory) })
        use = SpeechUse(library: library, service: service, script: script)
        let recipe = ModelRecipe(key: .asr, name: "本地语音识别", memory: Self.memory, downloads: downloads, venv: "语音识别", staging: "uv-语音识别", oldCache: "uv-语音识别",
                                 installPackages: "安装 MLX 和语音识别所需的库", fetchModel: "下载语音识别模型", log: "语音识别服务.log",
                                 awake: "himind: preparing speech recognition")
        setup = ModelSetup(library: library, recipe: recipe, download: download, turns: turns, user: use)
    }

    /// 设置「模型」里本地语音识别那一行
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

    /// 下好了、开着：「视频转写」选了本机模型时能转
    func usable() async -> Bool {
        await setup.usable()
    }

    /// 照新的版本单补装库没成、暂停着（这时用不了）：怎么说；不是这样是 nil（本地模型统一管理第 02 张）
    func updateBlocked() async -> String? {
        await setup.updateBlocked()
    }

    /// 下好了没有（不管开没开）
    func downloaded() async -> Bool {
        await setup.downloaded()
    }

    /// 语音识别模型下在哪（共享时照它里面的清单算版本）、这会儿在不在内存里、队里排着几回（检查看别的程序的请求排上了没有）
    var modelFolder: URL { setup.paths.model }
    var loaded: Bool {
        get async { await use.running }
    }
    var queued: Int {
        get async { await use.service.queued }
    }

    /// 下好了、开着：转文字用的引擎；不然 nil（排着的等它下好、打开）。转着的时候每段都再看一眼还开着没有
    func engine() async -> LocalSpeech? {
        guard await setup.usable(), (try? use.launch(setup.paths)) != nil else { return nil }
        let (setup, use) = (setup, use)
        return LocalSpeech(service: use.service, launch: { await setup.usable() ? try? use.launch(setup.paths) : nil },
                           update: { try await setup.updateIfNeeded() }, updateNeeded: { await setup.needsUpdate() })
    }
}

/// 本地语音识别怎么用下好的模型：起语音识别服务试转一回、打开时叫排着的接着转
private struct SpeechUse: ModelUser {
    let library: Library
    let service: ModelService
    let script: URL?

    /// 起语音识别服务，交一秒钟的静音转一回：回得了话（模型加载得了、转得动）才算能用
    func check(_ paths: ModelSetup.Paths) async throws {
        let pcm = Scratch.path("静音", ending: ".f32")
        defer { try? FileManager.default.removeItem(at: pcm) }
        try Data(count: Int(SpeechAudio.sampleRate) * MemoryLayout<Float>.size).write(to: pcm)
        let launch = try launch(paths)
        _ = try await LocalSpeech(service: service, launch: { launch }, update: {}, updateNeeded: { false }).heard(pcm, piece: 0, language: "Chinese")
    }

    func launch(_ paths: ModelSetup.Paths) throws -> ModelService.Launch {
        guard let script else { throw ModelService.Failure(description: "himind 中缺少语音识别服务的脚本") }
        return .init(python: paths.runtime.python, script: script, model: paths.model, log: paths.log)
    }

    var running: Bool {
        get async { await service.running }
    }

    func stop() async {
        await service.stop()
    }

    /// 打开了：选了本机模型、排着的接着转
    func turnedOn() async {
        library.transcriptionBell.ring()
    }

    func removed() async {}

    var extraBytes: Int64 {
        get async { 0 }
    }
}
