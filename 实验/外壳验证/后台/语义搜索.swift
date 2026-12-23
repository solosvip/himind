import Accelerate
import Darwin
import Foundation
import Synchronization

// 「开启语义搜索」：把 uv、Python、PyTorch、向量模型一步步装进资料库，再起向量服务、给内容算向量。
// 每步的结果在了就跳过：下载的东西核对过才改成正式文件名，装 Python 和依赖装完留一个记号文件；中途断了重开，从没做完的那步接着做。
// 下载都走国内源：uv 和 PyTorch 用清华的 PyPI 镜像，Python 用 npmmirror 上的 python-build-standalone，模型用魔搭。
// 资料库里的位置：运行环境/（uv、Python、venv）、模型/、缓存/（uv 的缓存、下载中转，可删）、日志/。

final class ByteCounter: Sendable {
    let value = Atomic<Int64>(0)
    func add(_ n: Int64) { value.add(n, ordering: .relaxed) }
    func reset() { value.store(0, ordering: .relaxed) }
    var current: Int64 { value.load(ordering: .relaxed) }
}

actor SemanticSearch {
    struct Progress: Codable, Sendable {
        var state = "off"                     // off 没开 / preparing 正在准备 / ready 能搜了 / failed 出错停了
        var step = ""                         // 正在做哪一步（给人看）
        var stepIndex = 0
        var stepCount = 6
        var bytesDone: Int64 = 0              // 这一步下载了多少（只有下载模型那步有总数）
        var bytesTotal: Int64 = 0
        var error: String?
        var seconds: [String: Double] = [:]   // 每步用了几秒
        var log: [String] = []                // 最近的几十行
    }
    struct Hit: Codable, Sendable { let title: String; let score: Float }
    struct SearchResult: Codable, Sendable {
        let hits: [Hit]
        let milliseconds: Int
        let serviceLoadSeconds: Double?       // 这次搜索前向量服务没在跑、现起的：模型加载用了几秒
        let serviceMemoryMB: Int?
    }

    // 装进软件的东西版本和校验值都写死：换版本是一次有意的改动，不是跟着网上走
    static let uvVersion = "0.13.4"
    static let uvWheel = URL(string: "https://pypi.tuna.tsinghua.edu.cn/packages/26/44/5a8733dd1b2e8d6f9cffd1ff6428a3e11dcc7e146a7657e32cfb8d9fb4a4/uv-0.13.4-py3-none-macosx_11_0_arm64.whl")!
    static let uvWheelSHA256 = "95f4eb2b991b53b50ec2b18ab612fca8ba1e7a75a47af0331fb8bcd21da3eb03"
    static let pythonSources: [String?] = ["https://registry.npmmirror.com/-/binary/python-build-standalone", nil]   // nil 是官方源（GitHub）
    static let pypiMirror = "https://pypi.tuna.tsinghua.edu.cn/simple"
    static let packages = ["torch==2.14.1", "torchvision==0.29.1", "transformers==5.20.1", "sentence-transformers==6.1.0",
                           "qwen-vl-utils==0.0.14", "pillow==13.0.0", "numpy==2.5.4"]
    static let modelID = "Qwen/Qwen3-VL-Embedding-2B"
    static let instruction = "Given a vague recollection from the user, retrieve the saved article or tweet they are looking for."
    static let servicePort = 17862

    private let library: URL, serviceScript: URL, testContent: URL
    private var progress = Progress()
    private let bytes = ByteCounter()
    private var job: Task<Void, Never>?
    private var service: Process?
    private var items: [(title: String, vector: [Float])] = []

    init(library: URL, serviceScript: URL, testContent: URL) {
        self.library = library; self.serviceScript = serviceScript; self.testContent = testContent
    }

    private var runtime: URL { library.appending(path: "运行环境") }
    private var uv: URL { runtime.appending(path: "bin/uv") }
    private var venvPython: URL { runtime.appending(path: "venv/bin/python") }
    private var modelDir: URL { library.appending(path: "模型/Qwen3-VL-Embedding-2B") }

    func snapshot() -> Progress {
        var p = progress
        p.bytesDone = bytes.current
        return p
    }

    func enable() -> Progress {
        if job == nil && progress.state != "ready" {
            progress = Progress()
            progress.state = "preparing"
            job = Task { await self.runSteps() }
        }
        return snapshot()
    }

    private func runSteps() async {
        // 准备期间（下载、安装、算向量）电脑不闲着睡过去，屏幕照样可以关；跑完、出错就放开，最多 3 小时（不睡.swift）
        let awake = StayAwake(reason: "HiMind: preparing semantic search", limit: .seconds(3 * 3600))
        defer { awake.release() }
        do {
            try await step(1, "下载 uv（装 Python 用的小工具）") { try await self.fetchUV() }
            try await step(2, "装 Python 3.12") { try await self.installPython() }
            try await step(3, "装 PyTorch 和模型要用的库") { try await self.installPackages() }
            try await step(4, "下载向量模型 Qwen3-VL-Embedding-2B") { try await self.fetchModel() }
            try await step(5, "启动向量服务") { _ = try await self.ensureService() }
            try await step(6, "给测试内容算向量") { try await self.indexTestContent() }
            progress.state = "ready"
            progress.step = "能搜了"
            log("语义搜索准备好了")
        } catch {
            progress.state = "failed"
            progress.error = "\(error)"
            log("出错停下：\(error)")
        }
        job = nil
    }

    private func step(_ index: Int, _ name: String, _ body: () async throws -> Void) async throws {
        progress.stepIndex = index
        progress.step = name
        progress.bytesTotal = 0
        bytes.reset()
        log("第 \(index) 步：\(name)")
        let start = ContinuousClock.now
        try await body()
        let d = ContinuousClock.now - start
        progress.seconds["\(index) \(name)"] = (Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18).rounded(toPlaces: 1)
    }

    // MARK: 六步

    private func fetchUV() async throws {
        if FileManager.default.isExecutableFile(atPath: uv.path) { return log("uv 已经有了，跳过") }
        let wheel = library.appending(path: "缓存/下载/uv-\(Self.uvVersion).whl")
        try await Download.file(from: Self.uvWheel, to: wheel, sha256: Self.uvWheelSHA256, size: nil) { [bytes] in bytes.add($0) }
        let unpacked = library.appending(path: "缓存/下载/uv-解开")
        try? FileManager.default.removeItem(at: unpacked)
        try await run(URL(fileURLWithPath: "/usr/bin/ditto"), ["-x", "-k", wheel.path, unpacked.path])   // wheel 就是 zip
        try FileManager.default.createDirectory(at: uv.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: unpacked.appending(path: "uv-\(Self.uvVersion).data/scripts/uv"), to: uv)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: uv.path)
        try? FileManager.default.removeItem(at: unpacked)
    }

    private func installPython() async throws {
        let done = runtime.appending(path: "python/.装好了")
        if FileManager.default.fileExists(atPath: done.path) { return log("Python 已经装好，跳过") }
        for (i, mirror) in Self.pythonSources.enumerated() {   // 国内源连不上就换官方源
            do {
                try await run(uv, ["python", "install", "3.12"], environment: uvEnvironment(pythonMirror: mirror))
                break
            } catch where i < Self.pythonSources.count - 1 {
                log("从 \(mirror ?? "官方源") 装 Python 没成功，换下一个源")
            }
        }
        FileManager.default.createFile(atPath: done.path, contents: nil)
    }

    private func installPackages() async throws {
        let done = runtime.appending(path: "venv/.装好了")
        if FileManager.default.fileExists(atPath: done.path) { return log("依赖已经装好，跳过") }
        try await run(uv, ["venv", runtime.appending(path: "venv").path, "--python", "3.12", "--clear"], environment: uvEnvironment())
        try await run(uv, ["pip", "install", "--python", venvPython.path] + Self.packages, environment: uvEnvironment())
        // 刚装好的库头一回加载特别慢（实测第一次 import 85 秒、第二次 4 秒，慢在 torch、PIL、scipy 这些带原生代码的模块；
        // 预先编译 .py 没用）。在装的这一步先加载一遍，这段等待算进「安装」，开启后起向量服务就快了
        log("第一次加载刚装好的库，要一两分钟")
        try await run(venvPython, ["-I", "-c", "import torch, transformers, sentence_transformers"],
                      environment: ["PATH": "/usr/bin:/bin", "HOME": NSHomeDirectory()])
        FileManager.default.createFile(atPath: done.path, contents: nil)
    }

    private func fetchModel() async throws {
        let done = modelDir.appending(path: ".下完了")
        if FileManager.default.fileExists(atPath: done.path) { return log("模型已经下完，跳过") }
        let listing = URL(string: "https://modelscope.cn/api/v1/models/\(Self.modelID)/repo/files?Revision=master&Recursive=true")!
        let (data, _) = try await URLSession.shared.data(from: listing)
        let files = try JSONDecoder().decode(ModelListing.self, from: data).data.files
            .filter { $0.type == "blob" && !["README.md", ".gitattributes"].contains($0.path) }
        progress.bytesTotal = files.reduce(0) { $0 + ($1.size ?? 0) }
        log("模型共 \(files.count) 个文件，\(progress.bytesTotal / 1_000_000) MB")
        for file in files {
            let dest = modelDir.appending(path: file.path)
            if FileManager.default.fileExists(atPath: dest.path) { bytes.add(file.size ?? 0); continue }
            let url = URL(string: "https://modelscope.cn/models/\(Self.modelID)/resolve/master/\(file.path)")!
            try await Download.file(from: url, to: dest, sha256: file.sha256, size: file.size) { [bytes] in bytes.add($0) }
            log("下完并核对：\(file.path)")
        }
        FileManager.default.createFile(atPath: done.path, contents: nil)
    }

    private func indexTestContent() async throws {
        let content = try JSONDecoder().decode(TestContent.self, from: Data(contentsOf: testContent))
        let vectors = try await embed(content.items.map { "\($0.title)\n\($0.text)" }, instruction: nil)
        items = zip(content.items, vectors).map { ($0.title, $1) }
        log("算好 \(items.count) 条测试内容的向量，每条 \(vectors.first?.count ?? 0) 维")
    }

    // MARK: 搜索

    func search(_ text: String) async throws -> SearchResult {
        guard progress.state == "ready" else { throw DownloadFailure("语义搜索还没准备好") }
        let start = ContinuousClock.now
        let loadSeconds = try await ensureService()
        let query = try await embed([text], instruction: Self.instruction)[0]
        let hits = items.map { item in Hit(title: item.title, score: vDSP.dot(item.vector, query)) }
            .sorted { $0.score > $1.score }.prefix(5)
        let ms = (ContinuousClock.now - start).components
        return SearchResult(hits: Array(hits), milliseconds: Int(ms.seconds * 1000 + ms.attoseconds / 1_000_000_000_000_000),
                            serviceLoadSeconds: loadSeconds, serviceMemoryMB: await serviceMemoryMB())
    }

    /// 测试题：每句模糊回忆应该搜到的那一条排第几
    func check() async throws -> [[String: String]] {
        let content = try JSONDecoder().decode(TestContent.self, from: Data(contentsOf: testContent))
        var rows: [[String: String]] = []
        for q in content.queries {
            let result = try await search(q.q)
            let ranked = result.hits.map(\.title)
            rows.append(["问": q.q, "应该是": q.expect, "排第几": ranked.firstIndex(of: q.expect).map { "\($0 + 1)" } ?? "前 5 里没有",
                         "第一条": ranked.first ?? "", "毫秒": "\(result.milliseconds)"])
        }
        return rows
    }

    func stopService() {
        service?.terminate()
        service = nil
    }

    // MARK: 向量服务

    /// 向量服务没在跑就起一个，等它能回话；返回这次起服务时模型加载用了几秒（本来就在跑返回 nil）
    private func ensureService() async throws -> Double? {
        if await health() != nil { return nil }
        let logFile = library.appending(path: "日志/向量服务.log")
        try FileManager.default.createDirectory(at: logFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: logFile.path) { FileManager.default.createFile(atPath: logFile.path, contents: nil) }
        let out = try FileHandle(forWritingTo: logFile)
        try out.seekToEnd()
        let p = Process()
        p.executableURL = venvPython
        p.arguments = [serviceScript.path, "--model", modelDir.path, "--port", "\(Self.servicePort)", "--idle", "300"]
        p.environment = ["PATH": "/usr/bin:/bin", "HOME": NSHomeDirectory(), "PYTHONNOUSERSITE": "1",
                         "HF_HUB_OFFLINE": "1", "TRANSFORMERS_OFFLINE": "1"]   // 模型已在本地，不让它去网上找
        p.standardOutput = out
        p.standardError = out
        try p.run()
        service = p
        log("向量服务起来了，进程 \(p.processIdentifier)，等它加载模型")
        for _ in 0..<600 {
            try await Task.sleep(for: .milliseconds(300))
            if let h = await health() { log("向量服务能用了：\(h.dim) 维，加载 \(h.load_seconds) 秒"); return h.load_seconds }
            if !p.isRunning { throw DownloadFailure("向量服务没起来，看 资料库/日志/向量服务.log") }
        }
        throw DownloadFailure("向量服务 3 分钟还没准备好")
    }

    private struct Health: Decodable { let ok: Bool; let dim: Int; let load_seconds: Double; let pid: Int32 }

    private func health() async -> Health? {
        var request = URLRequest(url: URL(string: "http://127.0.0.1:\(Self.servicePort)/health")!, timeoutInterval: 2)
        request.httpMethod = "GET"
        guard let (data, _) = try? await URLSession.shared.data(for: request) else { return nil }
        return try? JSONDecoder().decode(Health.self, from: data)
    }

    private func embed(_ texts: [String], instruction: String?) async throws -> [[Float]] {
        var request = URLRequest(url: URL(string: "http://127.0.0.1:\(Self.servicePort)/embed")!, timeoutInterval: 600)
        request.httpMethod = "POST"
        var body: [String: Any] = ["texts": texts]
        if let instruction { body["instruction"] = instruction }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, _) = try await URLSession.shared.data(for: request)
        struct Vectors: Decodable { let vectors: [[Float]] }
        return try JSONDecoder().decode(Vectors.self, from: data).vectors
    }

    /// 向量服务占了多少内存（活动监视器「内存」那一栏的算法）
    private func serviceMemoryMB() async -> Int? {
        guard let pid = await health()?.pid else { return nil }
        var info = rusage_info_v4()
        let ok = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
        }
        return ok == 0 ? Int(info.ri_phys_footprint / 1_048_576) : nil
    }

    // MARK: 杂项

    /// uv 只用资料库里自己的目录和国内源，不读、不写用户电脑上别处的 uv 配置和缓存
    private func uvEnvironment(pythonMirror: String? = nil) -> [String: String] {
        var env = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("UV_") && !["VIRTUAL_ENV", "PYTHONPATH", "CONDA_PREFIX"].contains($0.key) }
        env["UV_CACHE_DIR"] = library.appending(path: "缓存/uv").path
        env["UV_PYTHON_INSTALL_DIR"] = runtime.appending(path: "python").path
        if let pythonMirror { env["UV_PYTHON_INSTALL_MIRROR"] = pythonMirror }
        env["UV_DEFAULT_INDEX"] = Self.pypiMirror
        env["UV_PYTHON_PREFERENCE"] = "only-managed"
        env["UV_NO_CONFIG"] = "1"
        return env
    }

    private func run(_ executable: URL, _ arguments: [String], environment: [String: String]? = nil) async throws {
        let p = Process()
        p.executableURL = executable
        p.arguments = arguments
        if let environment { p.environment = environment }
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        // 一个读者按顺序一整行一整行地记（按到达的数据块记会把一行拆成几截，各块分头记还会乱序）
        let reader = Task {
            for try await line in pipe.fileHandleForReading.bytes.lines where !line.isEmpty { self.log("  " + line) }
        }
        let name = "\(executable.lastPathComponent) \(arguments.prefix(2).joined(separator: " "))"
        let status: Int32 = try await withCheckedThrowingContinuation { c in
            p.terminationHandler = { c.resume(returning: $0.terminationStatus) }
            do { try p.run() } catch { c.resume(throwing: error) }
        }
        _ = await reader.result   // 最后几行记完再往下走
        if status != 0 { throw DownloadFailure("\(name) 失败，退出码 \(status)") }
    }

    private func log(_ line: String) {
        let stamped = "\(Date().formatted(.dateTime.hour().minute().second())) \(line)"
        progress.log.append(stamped)
        if progress.log.count > 80 { progress.log.removeFirst(progress.log.count - 80) }
        let file = library.appending(path: "日志/语义搜索.log")
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let h = try? FileHandle(forWritingTo: file) { _ = try? h.seekToEnd(); try? h.write(contentsOf: Data((stamped + "\n").utf8)); try? h.close() }
        else { FileManager.default.createFile(atPath: file.path, contents: Data((stamped + "\n").utf8)) }
    }
}

private struct ModelListing: Decodable {
    struct Payload: Decodable {
        let files: [File]
        enum CodingKeys: String, CodingKey { case files = "Files" }
    }
    struct File: Decodable {
        let path: String, type: String, size: Int64?, sha256: String?
        enum CodingKeys: String, CodingKey { case path = "Path", type = "Type", size = "Size", sha256 = "Sha256" }
    }
    let data: Payload
    enum CodingKeys: String, CodingKey { case data = "Data" }
}

private struct TestContent: Decodable {
    struct Item: Decodable { let title: String; let text: String }
    struct Query: Decodable { let q: String; let expect: String }
    let items: [Item]
    let queries: [Query]
}

private extension Double {
    func rounded(toPlaces n: Int) -> Double { (self * pow(10, Double(n))).rounded() / pow(10, Double(n)) }
}
