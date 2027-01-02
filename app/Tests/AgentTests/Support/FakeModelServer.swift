import CryptoKit
import Foundation
@testable import Agent

// 本机的假下载源（搜索第 04 张的检查）：照 SemanticSources（ModelDownloads）那一套摆出一个小小的「语义搜索」，绝不连真的 PyPI、魔搭。
//   /pypi/uv.whl                                   一个 zip，里面 uv-9.9.9.data/scripts/uv 是假 uv（sh 脚本，见下）
//   /scope/api/v1/models/<id>/repo/files           魔搭那样的模型清单（每个文件带 sha256）
//   /scope/models/<id>/resolve/master/<文件>        模型文件（认 Range，断了能接着要）
//   /hub/api/models/<id>/tree/main、/hub/<id>/resolve/main/<文件>   Hugging Face 那样的（只有大文件带 sha256）
//   /dead/…                                        一律 500（看换源）
// 假 uv：python install 建个文件夹；venv 建 bin/python（转给系统的 python3）；pip install 不真装，只假装下库的缓存：要装的每样（名字==版本）
//   缓存里没有就建一个它的文件夹（里面放 200 KB，看进度算没算别人的）、记「下 名字」，有了记「缓存里有 名字」（看两个模型共用缓存）；cache clean 删掉整个缓存。装 Python、装库时下载源的名字里带 dead
//   就当下不动；failPython、failPackages 打开时装 Python、装库一律不成（看没下成、重试），slowPackages 打开时装库一直等着、关掉才接着装；
//   slowMirror 打开时装 Python、装库排第一个的源很慢；stuck 打开时带 dead 的源不是马上不成，而是下一点就卡住（连着、不再给数据、不报错，待定第 20 张），要靠 sources(stall:) 给的时限停掉；
//   stuckPython 打开时装 Python 不管哪个源都这样。装 Python 时 python/.temp 已经在（上一回卡住留下的半截没清），记一行「装 Python 时 .temp 在」。每回被叫都往 calls 记一行，检查看换没换源、装了哪些库、缓存在哪。
// 假模型：config.json、model.safetensors（64 KB）、1_Pooling/config.json，还有 dims.txt（假向量服务照它回几个数，见 工具/全链路检查/假向量服务.py）。
// 一个文件头一回只给前一半（看断了能不能接着下）用 cut；先不给用 hold、release；给一回坏的（看校验不对重下）用 corrupt；
// 一直回空的（回话成了、一个字节都不给）用 empty；uv 头一回只给前一半、之后一直不给（看下到一半换源）用 halfThenSilent。slowStart 是假向量服务起来要等几秒（模型里多一个「起慢点.txt」）。
final class FakeModelServer: @unchecked Sendable {
    static let modelID = "test/Tiny-Embedding"
    static let dimensions = 4
    static let packages = ["torch", "tiny-embedding", "numpy"]
    /// 本地语音识别那一套（视频转文字第 03 张，startSpeech）：假模型是 config.json、model.safetensors（64 KB）
    static let speechID = "test/Tiny-ASR"
    static let speechPackages = ["mlx", "mlx-audio", "numpy"]
    /// 识别图片文字那一套（图片文字第 01 张，startPictures）：模型分在两处放着，找字的、认字的各是 config.json、inference.onnx（64 KB）
    static let picturesID = "test/Tiny-OCR"
    static let picturePackages = ["onnxruntime", "numpy"]
    static let pictureParts = ["det", "rec"].map { ModelDownloads.Part(folder: $0, id: "\(picturesID)_\($0)") }
    /// 几个假模型共用的版本单（numpy 都要：看共用缓存）
    static let versions = ["torch": "9.9", "tiny-embedding": "1.0", "mlx": "9.9", "mlx-audio": "1.0", "onnxruntime": "9.9", "numpy": "9.9"]
    /// 照版本单拼出交给 uv 的那一串（检查对假 uv 记的调用用）
    static func pinned(_ names: [String], _ versions: [String: String] = versions) -> String { names.map { "\($0)==\(versions[$0]!)" }.joined(separator: " ") }

    /// 这个假下载源摆的是哪个模型
    let id: String
    /// 模型在哪几处：各放进哪个文件夹、编号是什么（不分的是 id 那一处）
    private let places: [ModelDownloads.Part]

    private let lock = NSLock()
    private var counts: [String: Int] = [:]
    private var ranges: [String: [Int64]] = [:]
    private var cuts: Set<String> = []
    private var corrupts: Set<String> = []
    private var held: Set<String> = []
    private var empties: Set<String> = []
    private var halves: Set<String> = []
    private var waiting: [String: [CheckedContinuation<Void, Never>]] = [:]
    private var server: HTTPServer?
    private(set) var files: [String: Data]
    /// 假 uv 被叫的记录、造 wheel 用的临时文件夹
    let folder: URL
    private(set) var wheel = Data()

    private init(dims: Int, slowStart: Int) {
        (id, places) = (Self.modelID, [.init(folder: "", id: Self.modelID)])
        folder = TestTemp.root.appending(path: "himind-fake-models-\(UUID().uuidString)")
        files = ["config.json": Data(#"{"hidden_size": 4}"#.utf8), "model.safetensors": Self.weights,
                 "1_Pooling/config.json": Data(#"{"pooling_mode_lasttoken": true}"#.utf8), "dims.txt": Data("\(dims)".utf8),
                 "README.md": Data("说明，不用下".utf8)]
        if slowStart > 0 { files["起慢点.txt"] = Data("\(slowStart)".utf8) }
    }

    private init(speech: Void) {
        (id, places) = (Self.speechID, [.init(folder: "", id: Self.speechID)])
        folder = TestTemp.root.appending(path: "himind-fake-asr-\(UUID().uuidString)")
        files = ["config.json": Data(#"{"model_type": "qwen3_asr"}"#.utf8), "model.safetensors": Self.weights, "README.md": Data("说明，不用下".utf8)]
    }

    private init(pictures: Void) {
        (id, places) = (Self.picturesID, Self.pictureParts)
        folder = TestTemp.root.appending(path: "himind-fake-ocr-\(UUID().uuidString)")
        files = Dictionary(uniqueKeysWithValues: Self.pictureParts.flatMap { part in
            [(part.path("config.json"), Data(#"{"part": "\#(part.folder)"}"#.utf8)), (part.path("inference.onnx"), Self.weights),
             (part.path("README.md"), Data("说明，不用下".utf8))]
        })
    }

    private static var weights: Data {
        var weights = Data(count: 64 * 1024)
        for i in weights.indices { weights[i] = UInt8(truncatingIfNeeded: i &* 31 &+ 7) }
        return weights
    }

    /// dims 是假向量服务回几个数（不等于 SemanticSources 要的时，「试算一句」那步不成）
    static func start(dims: Int = dimensions, slowStart: Int = 0) throws -> FakeModelServer {
        try serve(FakeModelServer(dims: dims, slowStart: slowStart))
    }

    /// 摆本地语音识别那一套（uv、Python 和语义搜索的一样是假的）
    static func startSpeech() throws -> FakeModelServer {
        try serve(FakeModelServer(speech: ()))
    }

    /// 摆识别图片文字那一套
    static func startPictures() throws -> FakeModelServer {
        try serve(FakeModelServer(pictures: ()))
    }

    private static func serve(_ fake: FakeModelServer) throws -> FakeModelServer {
        try fake.buildWheel()
        let server = try HTTPServer(port: 0, maxBodyBytes: 1024) { [fake] request in await fake.answer(request) }
        server.start()
        fake.server = server
        return fake
    }

    func stop() {
        for path in lock.withLock({ Array(held) }) { release(path) }
        server?.stop()
        try? FileManager.default.removeItem(at: folder)
    }

    var base: String { "http://127.0.0.1:\(server?.port ?? 0)" }

    /// 对着这个假下载源的一套；每样排第一个的是下不动的（看换源）。models 不写是 魔搭（下不动）→ 魔搭
    /// versions 是另一张版本单（看 himind 升级改了版本单以后补装；本地模型统一管理第 02 张）
    /// slow：开头多慢算太慢（待定第 137 张，检查里调短）
    func sources(models: [ModelSource]? = nil, dimensions: Int = dimensions, versions: [String: String] = versions,
                 stall: Duration = RuntimeSources.stallLimit, slow: RuntimeSources.Slow = .live) -> SemanticSources {
        SemanticSources(downloads: downloads(packages: Self.packages, models: models, versions: versions, stall: stall, slow: slow), dimensions: dimensions)
    }

    /// 本地语音识别从这里下（startSpeech 起的那个）
    func speechSources(models: [ModelSource]? = nil, versions: [String: String] = versions) -> ModelDownloads {
        downloads(packages: Self.speechPackages, models: models, versions: versions, stall: RuntimeSources.stallLimit, slow: .live)
    }

    /// 识别图片文字从这里下（startPictures 起的那个），服务用假的（工具/全链路检查/假认图服务.py）
    func pictureSource() -> PicturesSetup.Source {
        var all = downloads(packages: Self.picturePackages, models: nil, versions: Self.versions, stall: RuntimeSources.stallLimit, slow: .live)
        all.parts = places
        return .init(downloads: all, script: TestAgent.fakePictures)
    }

    private func downloads(packages: [String], models: [ModelSource]?, versions: [String: String], stall: Duration,
                           slow: RuntimeSources.Slow) -> ModelDownloads {
        ModelDownloads(
            runtime: .init(uv: .init(version: "9.9.9", urls: [URL(string: "\(base)/dead/uv.whl")!, URL(string: "\(base)/pypi/uv.whl")!],
                                    sha256: Self.sha(wheel), size: Int64(wheel.count)),
                          pythonVersion: "3.12",
                          python: ["\(base)/dead/python", nil],
                          pypi: ["\(base)/dead/simple", "\(base)/pypi/simple"],
                          versions: versions,
                          stall: stall, slow: slow),
            packages: packages,
            warm: ["json"],
            model: models ?? [.modelScope(URL(string: "\(base)/dead")!), .modelScope(URL(string: "\(base)/scope")!)],
            modelID: id,
            sizes: .init(python: 1000, packages: 1000, model: Int64(files.values.reduce(0) { $0 + $1.count })))
    }

    /// 假 uv 每回被叫记的那一行：参数 | index=用的 PyPI 镜像 | mirror=装 Python 用的源 | cache=下库的缓存 | link=怎么放进 venv；装库时每样再记一行「下 名字」或「缓存里有 名字」
    var calls: [String] {
        ((try? String(contentsOf: folder.appending(path: "calls.txt"), encoding: .utf8)) ?? "").split(separator: "\n").map(String.init)
    }

    /// 打开时假 uv 装 Python 一律不成
    var failPython: Bool {
        get { flag("装不上Python") }
        set { flag("装不上Python", newValue) }
    }

    /// 打开时假 uv 装库停在这一步，关掉才往下装（看装到这一步时暂停、补装时那一行的样子；下不动的源照样马上不成）
    var slowPackages: Bool {
        get { flag("装库慢") }
        set { flag("装库慢", newValue) }
    }

    /// 打开时假 uv 装 Python、装库遇到带 dead 的源，下一点就卡住（不报错、不退出）
    var stuck: Bool {
        get { flag("下一点就卡住") }
        set { flag("下一点就卡住", newValue) }
    }

    /// 打开时假 uv 装 Python 哪个源都下一点就卡住
    var stuckPython: Bool {
        get { flag("Python都卡住") }
        set { flag("Python都卡住", newValue) }
    }

    /// 打开时假 uv 装 Python、装库，排第一个的源一直在下、只是很慢（每秒约 500 字节）；没被换掉的话慢慢下完照样装好（待定第 137 张）
    var slowMirror: Bool {
        get { flag("下载源慢") }
        set { flag("下载源慢", newValue) }
    }

    /// 打开时假 uv 装库一律不成
    var failPackages: Bool {
        get { flag("装不上库") }
        set { flag("装不上库", newValue) }
    }

    private func flag(_ name: String) -> Bool { FileManager.default.fileExists(atPath: folder.appending(path: name).path) }

    private func flag(_ name: String, _ on: Bool) {
        let file = folder.appending(path: name)
        if on { FileManager.default.createFile(atPath: file.path, contents: nil) } else { try? FileManager.default.removeItem(at: file) }
    }

    /// 多摆一个文件（下的那几样开始以前）
    func add(_ file: String, _ text: String) { files[file] = Data(text.utf8) }
    func cut(_ file: String) { lock.withLock { _ = cuts.insert(scope(file)) } }
    func corrupt(_ file: String) { lock.withLock { _ = corrupts.insert(scope(file)) } }
    func empty(_ file: String) { lock.withLock { _ = empties.insert(scope(file)) } }
    func hold(_ file: String) { hold(path: scope(file)) }
    /// 照完整的地址先不给（Hugging Face 那一路的文件用）
    func hold(path: String) { lock.withLock { _ = held.insert(path) } }
    /// 这个地址头一回只给 uv 的前一半（回话照常结束）、之后一直不给：看下到一半换源（待定第 159 张）
    func halfThenSilent(path: String) { lock.withLock { _ = halves.insert(path) } }

    func release(_ file: String) {
        let path = file.hasPrefix("/") ? file : scope(file)
        let continuations = lock.withLock { () -> [CheckedContinuation<Void, Never>] in
            held.remove(path)
            return waiting.removeValue(forKey: path) ?? []
        }
        for continuation in continuations { continuation.resume() }
    }

    /// 魔搭那一路上一个模型文件被要过几次、每回从第几个字节要起（没带 Range 记 0）
    func requests(_ file: String) -> Int { lock.withLock { counts[scope(file)] ?? 0 } }
    func starts(_ file: String) -> [Int64] { lock.withLock { ranges[scope(file)] ?? [] } }
    func requests(path: String) -> Int { lock.withLock { counts[path] ?? 0 } }
    /// 有请求正等着 hold 放行
    func waiting(_ file: String) -> Bool { lock.withLock { !(waiting[scope(file)] ?? []).isEmpty } }

    private func scope(_ file: String) -> String {
        let place = places.first { file.hasPrefix($0.folder + "/") } ?? places[0]
        return "/scope/models/\(place.id)/resolve/master/\(place.folder.isEmpty ? file : String(file.dropFirst(place.folder.count + 1)))"
    }

    /// 放在这一处的文件，照在那里叫的名字
    private func files(of place: ModelDownloads.Part) -> [(name: String, data: Data)] {
        files.keys.sorted().filter { place.folder.isEmpty || $0.hasPrefix(place.folder + "/") }
            .map { (place.folder.isEmpty ? $0 : String($0.dropFirst(place.folder.count + 1)), files[$0]!) }
    }

    static func sha(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }

    private func answer(_ request: Request) async -> Response {
        let path = request.path
        let start = Self.rangeStart(request.head.headers["range"])
        lock.withLock {
            counts[path, default: 0] += 1
            ranges[path, default: []].append(start)
        }
        // halfThenSilent：头一回只给 uv 的前一半，之后一直不给
        if lock.withLock({ halves.remove(path) != nil }) {
            hold(path: path)
            return Response(status: 200, body: wheel.prefix(wheel.count / 2))
        }
        await withCheckedContinuation { continuation in
            let wait = lock.withLock { () -> Bool in
                guard held.contains(path) else { return false }
                waiting[path, default: []].append(continuation)
                return true
            }
            if !wait { continuation.resume() }
        }
        if path.hasPrefix("/dead/") { return Response(status: 500) }
        if path == "/pypi/uv.whl" { return Response(status: 200, body: wheel) }
        if let place = places.first(where: { path == "/scope/api/v1/models/\($0.id)/repo/files" }) {
            let entries = files(of: place).map { name, data in
                #"{"Path": "\#(name)", "Type": "blob", "Size": \#(data.count), "Sha256": "\#(Self.sha(data))"}"#
            }
            let dirs = #"{"Path": "1_Pooling", "Type": "tree", "Size": 0}"#
            return Response(status: 200, body: Data(#"{"Data": {"Files": [\#(([dirs] + entries).joined(separator: ","))]}}"#.utf8))
        }
        if let place = places.first(where: { path == "/hub/api/models/\($0.id)/tree/main" }) {
            let entries = files(of: place).map { name, data in
                let lfs = name.hasSuffix(".safetensors") ? #", "lfs": {"oid": "\#(Self.sha(data))"}"# : ""
                return #"{"type": "file", "path": "\#(name)", "size": \#(data.count)\#(lfs)}"#
            }
            return Response(status: 200, body: Data("[\(entries.joined(separator: ","))]".utf8))
        }
        let prefixes = places.flatMap { place in ["/scope/models/\(place.id)/resolve/master/", "/hub/\(place.id)/resolve/main/"].map { ($0, place) } }
        for (prefix, place) in prefixes where path.hasPrefix(prefix) {
            guard var data = files[place.path(String(path.dropFirst(prefix.count)))] else { return Response(status: 404) }
            if lock.withLock({ empties.contains(path) }) { return Response(status: 200, body: Data()) }
            let (cut, corrupt) = lock.withLock { (cuts.remove(path) != nil, corrupts.remove(path) != nil) }
            if corrupt { data[data.startIndex] ^= 0xFF }
            let from = Int(min(start, Int64(data.count)))
            let to = cut ? data.count / 2 : data.count
            let piece = data.subdata(in: from..<max(from, to))
            guard start > 0 || cut else { return Response(status: 200, body: piece) }
            return Response(status: 206, headers: [("Content-Range", "bytes \(from)-\(from + piece.count - 1)/\(data.count)")], body: piece)
        }
        return Response(status: 404)
    }

    private static func rangeStart(_ header: String?) -> Int64 {
        guard let header, header.hasPrefix("bytes="), let dash = header.firstIndex(of: "-") else { return 0 }
        return Int64(header[header.index(header.startIndex, offsetBy: 6)..<dash]) ?? 0
    }

    /// 造假 uv 的 wheel：uv-9.9.9.data/scripts/uv，打成 zip
    private func buildWheel() throws {
        let staging = folder.appending(path: "wheel")
        let scripts = staging.appending(path: "uv-9.9.9.data/scripts")
        try FileManager.default.createDirectory(at: scripts, withIntermediateDirectories: true)
        let calls = folder.appending(path: "calls.txt").path
        let flag = folder.appending(path: "装不上Python").path
        let noPackages = folder.appending(path: "装不上库").path
        let slowPackages = folder.appending(path: "装库慢").path
        let stuck = folder.appending(path: "下一点就卡住").path
        let stuckPython = folder.appending(path: "Python都卡住").path
        let slow = folder.appending(path: "下载源慢").path
        // 慢慢下：每 0.2 秒 100 字节，下 12 秒。写成函数、不另起一个 sh：叫停时另起的那个不跟着停，还占着输出，后台要等满 12 秒才换源
        let trickle = #"trickle() { i=0; while [ $i -lt 60 ]; do printf %0100d 0 >> "$1/慢慢下"; sleep 0.2; i=$((i+1)); done; }"#
        let uv = """
        #!/bin/sh
        \(trickle)
        echo "$* | index=${UV_DEFAULT_INDEX:-} | mirror=${UV_PYTHON_INSTALL_MIRROR:-} | cache=${UV_CACHE_DIR:-} | link=${UV_LINK_MODE:-}" >> '\(calls)'
        case "$1" in
          python)
            if [ -f '\(flag)' ]; then echo "error: Failed to install cpython-3.12" >&2; exit 1; fi
            if [ -d "$UV_PYTHON_INSTALL_DIR/.temp" ]; then echo "装 Python 时 .temp 在" >> '\(calls)'; fi
            case "${UV_PYTHON_INSTALL_MIRROR:-}" in *dead*) if [ -f '\(slow)' ]; then mkdir -p "$UV_PYTHON_INSTALL_DIR/.temp"
              trickle "$UV_PYTHON_INSTALL_DIR/.temp"; mkdir -p "$UV_PYTHON_INSTALL_DIR/cpython-3.12-fake"; exit 0; fi;; esac
            case "${UV_PYTHON_INSTALL_MIRROR:-}" in *dead*) [ -f '\(stuck)' ] && touch '\(stuckPython)-这回';; esac
            if [ -f '\(stuckPython)' ] || [ -f '\(stuckPython)-这回' ]; then rm -f '\(stuckPython)-这回'
              mkdir -p "$UV_PYTHON_INSTALL_DIR/.temp"; head -c 3000 /dev/zero > "$UV_PYTHON_INSTALL_DIR/.temp/下了一点"; exec sleep 60; fi
            case "${UV_PYTHON_INSTALL_MIRROR:-}" in *dead*) echo "error: Failed to download from $UV_PYTHON_INSTALL_MIRROR" >&2; exit 1;; esac
            mkdir -p "$UV_PYTHON_INSTALL_DIR/cpython-3.12-fake"; exit 0;;
          venv)
            mkdir -p "$2/bin"
            printf '#!/bin/sh\\nexec /usr/bin/env python3 "$@"\\n' > "$2/bin/python"
            chmod +x "$2/bin/python"; exit 0;;
          pip)
            case "${UV_DEFAULT_INDEX:-}" in *dead*) if [ -f '\(stuck)' ]; then
              mkdir -p "$UV_CACHE_DIR"; head -c 3000 /dev/zero > "$UV_CACHE_DIR/下了一点"; exec sleep 60; fi;; esac
            case "${UV_DEFAULT_INDEX:-}" in *dead*) if [ -f '\(slow)' ]; then mkdir -p "$UV_CACHE_DIR"; trickle "$UV_CACHE_DIR"
              else echo "error: Failed to fetch $UV_DEFAULT_INDEX" >&2; exit 1; fi;; esac
            while [ -f '\(slowPackages)' ]; do sleep 0.05; done
            if [ -f '\(noPackages)' ]; then echo "error: No solution found when resolving dependencies" >&2; exit 1; fi
            for one in "$@"; do
              case "$one" in *==*)
                name="${one%%==*}"
                if [ -d "$UV_CACHE_DIR/$name" ]; then echo "缓存里有 $name" >> '\(calls)'; else mkdir -p "$UV_CACHE_DIR/$name"; head -c 200000 /dev/zero > "$UV_CACHE_DIR/$name/wheel"; echo "下 $name" >> '\(calls)'; fi;;
              esac
            done
            exit 0;;
          cache)
            rm -rf "$UV_CACHE_DIR"; exit 0;;
        esac
        exit 2

        """
        try Data(uv.utf8).write(to: scripts.appending(path: "uv"))
        let zip = folder.appending(path: "uv.whl")
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/ditto")
        process.arguments = ["-c", "-k", staging.path, zip.path]
        try process.run()
        process.waitUntilExit()
        wheel = try Data(contentsOf: zip)
    }
}
