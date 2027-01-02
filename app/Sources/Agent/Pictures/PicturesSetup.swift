import CoreGraphics
import Foundation
import Shared

// 本机下载的认图模型（图片文字第 01 张）：设置「模型」里的第三行。下载、暂停、接着下、打开关掉、删掉是本地模型共用的那一套（LocalModels/ModelSetup）。
// 模型是百度飞桨开源的 PP-OCRv6 小号（Apache 2.0，https://huggingface.co/PaddlePaddle/PP-OCRv6_small_rec_onnx ），
// 两个文件：一个找字在哪，一个认是什么字。2027-01-02 拿 26 张真图（一万三千字）考过，字对了 98.3%，Mac 自带的是 96.6%。
enum PictureSources {
    static let live = ModelDownloads(
        runtime: .live,
        packages: ["onnxruntime", "opencv-python-headless", "numpy", "pyyaml"],
        warm: ["onnxruntime", "cv2"],
        model: [.modelScope(URL(string: "https://modelscope.cn")!), .huggingFace(URL(string: "https://hf-mirror.com")!)],
        modelID: "PaddlePaddle/PP-OCRv6_small",
        parts: [.init(folder: "det", id: "PaddlePaddle/PP-OCRv6_small_det_onnx"), .init(folder: "rec", id: "PaddlePaddle/PP-OCRv6_small_rec_onnx")],
        // 库是装好以后量的，模型是两份清单的合计
        sizes: .init(python: 80_000_000, packages: 170_000_000, model: 31_600_000))
}

struct PicturesSetup: Sendable {
    private let setup: ModelSetup
    private let use: PictureUse

    /// 应用里带的那份脚本（打包时放进 Contents/Resources，工具/打包应用.sh）
    static var bundledScript: URL? { Bundle.main.url(forResource: "picture_service", withExtension: "py") }

    /// 干活时叫什么（内存统筹的提示里：「识别图片文字正在执行」）、约占多少内存（2027-01-02 认 26 张真图，最高 1.15 GB）
    static let work = "识别图片文字"
    static let memory: Int64 = 1_200_000_000

    /// 要下的从哪下、用哪个脚本（检查换成本机的假下载源、假脚本）
    struct Source: Sendable {
        var downloads: ModelDownloads
        var script: URL?
        static let live = Source(downloads: PictureSources.live, script: bundledScript)
    }

    init(library: Library, source: Source, download: FileDownload, turns: RuntimeTurns, memory: MemoryGate? = nil) {
        let service = ModelService(name: "认图服务", owner: "识别图片文字", idle: .seconds(300),
                                   memory: memory.map { .init(gate: $0, key: .pictures, work: Self.work, need: Self.memory) })
        use = PictureUse(library: library, service: service, script: source.script)
        let recipe = ModelRecipe(key: .pictures, name: "识别图片文字", memory: Self.memory, downloads: source.downloads, venv: "认图", staging: "uv-认图",
                                 installPackages: "安装识别图片文字所需的库", fetchModel: "下载识别图片文字的模型", log: "认图服务.log",
                                 awake: "himind: preparing text recognition")
        setup = ModelSetup(library: library, recipe: recipe, download: download, turns: turns, user: use)
    }

    /// 设置「模型」里那一行
    func model() async throws -> LocalModelAPI.Model { try await setup.model() }
    func act(_ action: LocalModelAPI.Action) async throws { try await setup.act(action) }
    /// 后台开起来时：点了「下载」还没下好、没暂停的接着下
    func resume() async { await setup.resume() }
    func stop() async { await setup.stop() }

    /// 下好了、开着才有；不然 nil，先用 Mac 自带的
    func engine() async -> LocalPictures? {
        guard await setup.usable(), (try? use.launch(setup.paths)) != nil else { return nil }
        let (setup, use) = (setup, use)
        return LocalPictures(service: use.service) {
            try await setup.updateIfNeeded()
            return try use.launch(setup.paths)
        }
    }
}

/// 用下好的小模型认
struct LocalPictures: Sendable {
    let service: ModelService
    /// 怎么起服务；库要照新的版本单补装的，先补完
    let launch: @Sendable () async throws -> ModelService.Launch

    func read(_ canvas: PictureCanvas) async throws -> String {
        let launch = try await launch()
        var said: [String] = []
        for piece in canvas.pieces(tallest: PictureText.tallest) {
            try Task.checkCancellation()
            said.append(try await read(piece, launch))
        }
        return said.filter { !$0.isEmpty }.joined(separator: "\n")
    }

    private func read(_ piece: CGImage, _ launch: ModelService.Launch) async throws -> String {
        guard let pixels = PictureCanvas.draw(piece, wide: piece.width, tall: piece.height) else { throw PictureCanvas.Unreadable() }
        let file = Scratch.path("认图", ending: ".rgb")
        defer { try? FileManager.default.removeItem(at: file) }
        try Data(pixels).write(to: file)
        let data = try await service.post("/read", Body(pixels: file.path, width: piece.width, height: piece.height), using: launch, failed: "识别图片文字失败")
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data) else {
            throw ModelService.Failure(description: "无法读取认图服务返回的内容：\(String(decoding: data.prefix(300), as: UTF8.self))")
        }
        return reply.text
    }

    // 服务那边（Python）照这几个名字读
    private struct Body: Encodable, Sendable { let pixels: String, width: Int, height: Int }
    private struct Reply: Decodable { let text: String }
}

private struct PictureUse: ModelUser {
    let library: Library
    let service: ModelService
    let script: URL?

    /// 起服务认一张写着几个数的小图：认得出来才算能用
    func check(_ paths: ModelSetup.Paths) async throws {
        let launch = try launch(paths)
        guard let card = AskedPictures.card(AskedPictures.secret) else { return }
        let said = try await LocalPictures(service: service) { launch }.read(PictureCanvas(image: card))
        guard said.filter(\.isNumber) == AskedPictures.secret.filter(\.isNumber) else {
            throw ModelService.Failure(description: "下载的模型未能认出试用图片中的文字")
        }
    }

    func launch(_ paths: ModelSetup.Paths) throws -> ModelService.Launch {
        guard let script else { throw ModelService.Failure(description: "himind 中缺少认图服务的脚本") }
        return .init(python: paths.runtime.python, script: script, model: paths.model, log: paths.log)
    }

    var running: Bool { get async { await service.running } }
    func stop() async { await service.stop() }
    func turnedOn() async {}
    func removed() async {}
    var extraBytes: Int64 { get async { 0 } }
}
