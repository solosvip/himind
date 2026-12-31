import Foundation
import Shared
import Testing
@testable import Agent

// 打开语义搜索（搜索第 04 张，规格 .scratch/搜索/spec.md 用户故事 1～3、7）：从本地接口点「下载」、暂停、接着、开关、删掉，看资料库里的文件和接口说的。
// 下载对着本机的假下载源（FakeModelServer：假 uv、假的小模型包），向量服务用假的（工具/全链路检查/假向量服务.py），绝不连真的 PyPI、魔搭。
@Suite struct LocalModelTests {
    typealias Model = LocalModelAPI.Model

    @Test("点「下载」：一步一步装好（每样第一个下载源下不动就换下一个），下好自动打开、试算过；装完的缓存删掉；向量服务要用时起来、闲了退出；关掉、再打开")
    func downloads() async throws {
        let fake = try FakeModelServer.start()
        defer { fake.stop() }
        let agent = try await TestAgent.start(semanticSources: fake.sources(), embeddingIdle: .seconds(1))
        defer { agent.stop() }
        #expect(try await agent.semantic() == Model(key: .semantic, state: .none, progress: 0, part: 0, on: false, error: nil, running: false, bytes: 0, memory: 6_000_000_000))

        _ = try await agent.act(.download)
        let ready = try await agent.semanticUntil { $0.state == .ready }
        #expect(ready.on && ready.progress == 100 && ready.part == 2 && ready.error == nil, "下好了自动打开：\(ready)")
        #expect(ready.bytes > Int64(fake.files["model.safetensors"]!.count), "说得出占多少（关掉时问删不删要写）：\(ready.bytes)")

        // 资料库里：运行环境、模型都在，模型文件和下载源上的一字不差；README 不下；装完不再要的缓存删了
        let runtime = agent.library.appending(path: "运行环境"), model = agent.library.appending(path: "模型/Tiny-Embedding")
        #expect(FileManager.default.isExecutableFile(atPath: runtime.appending(path: "uv").path))
        #expect(FileManager.default.isExecutableFile(atPath: runtime.appending(path: "向量服务/bin/python").path))
        for name in ["config.json", "model.safetensors", "1_Pooling/config.json"] {
            #expect(try Data(contentsOf: model.appending(path: name)) == fake.files[name], "\(name)")
        }
        #expect(!FileManager.default.fileExists(atPath: model.appending(path: "README.md").path))
        #expect(FileManager.default.fileExists(atPath: agent.library.appending(path: "缓存/uv").path), "下库的缓存几个模型共用、装完不删（克隆进 venv，硬盘上同一份）")
        #expect(!FileManager.default.fileExists(atPath: agent.library.appending(path: "缓存/下载/uv").path))

        // 换源：uv、装 Python、装库、模型，第一个下载源下不动都换了下一个；装的是写死的那几个库，先加载过一遍
        #expect(fake.requests(path: "/dead/uv.whl") >= 1 && fake.requests(path: "/pypi/uv.whl") >= 1)
        let calls = fake.calls
        #expect(calls.contains { $0.hasPrefix("python install 3.12") && $0.contains("mirror=\(fake.base)/dead/python") })
        #expect(calls.contains { $0.hasPrefix("python install 3.12") && $0.contains("mirror= |") }, "国内源装不上换官方源：\(calls)")
        #expect(calls.contains { $0.hasPrefix("pip install") && $0.contains("index=\(fake.base)/dead/simple") })
        #expect(calls.contains { $0.hasPrefix("pip install") && $0.contains(FakeModelServer.pinned(FakeModelServer.packages)) && $0.contains("index=\(fake.base)/pypi/simple") })
        #expect(fake.requests(path: "/dead/api/v1/models/\(FakeModelServer.modelID)/repo/files") >= 1)
        #expect(try embedCalls(model).first == Embedded(texts: ["你好"], instruction: nil), "下完试算一句")

        // 向量服务：试算以后闲了自己退出；要用时再起来，查询带检索指令
        #expect(try await agent.semanticUntil { !$0.running }.state == .ready, "防：闲着也一直占着 5 GB 内存")
        let vectors = try await agent.agent.semantic.vectors(["我记得存过一篇讲笔记的"], instruction: "找回收藏")
        #expect(vectors.count == 1 && vectors[0].count == FakeModelServer.dimensions)
        #expect(try embedCalls(model).last == Embedded(texts: ["我记得存过一篇讲笔记的"], instruction: "找回收藏"))
        #expect(try await agent.semantic().running)

        // 关掉：向量服务跟着退出，模型留着；关着不给算；再打开不用重下
        let off = try await agent.act(.off)
        #expect(off.state == .ready && !off.on && !off.running)
        await #expect(throws: Rejection.self) { try await agent.agent.semantic.vectors(["x"], instruction: nil) }
        let downloadsBefore = fake.requests("model.safetensors")
        #expect(try await agent.act(.on).on)
        #expect(fake.requests("model.safetensors") == downloadsBefore)
    }

    @Test("暂停：停在半路，下到一半的留着、说停在百分之几；后台重开还是暂停着；接着下从断的地方往下要，不从头来")
    func pauses() async throws {
        let fake = try FakeModelServer.start()
        defer { fake.stop() }
        fake.cut("model.safetensors")
        fake.hold("model.safetensors")
        let agent = try await TestAgent.start(semanticSources: fake.sources())
        _ = try await agent.act(.download)
        // 头一回被 hold 住：放它下一半，第二回（带 Range）再停住
        try await until { fake.waiting("model.safetensors") }
        fake.release("model.safetensors")
        fake.hold("model.safetensors")
        try await until { fake.requests("model.safetensors") == 2 }
        let half = Int64(fake.files["model.safetensors"]!.count / 2)
        #expect(fake.starts("model.safetensors") == [0, half])
        let midway = try await agent.semantic()
        #expect(midway.state == .downloading && midway.part == 2 && midway.progress > 0 && midway.progress < 100, "\(midway)")

        let paused = try await agent.act(.pause)
        #expect(paused.state == .paused && paused.progress >= midway.progress && !paused.on, "\(paused)")
        let part = agent.library.appending(path: "模型/Tiny-Embedding/model.safetensors.part")
        #expect(FileDownload.size(part) == half, "下到一半的留着")
        fake.release("model.safetensors")

        // 后台重开：还是暂停着（用户点的暂停不自己接着下）
        agent.stop(keepLibrary: true)
        let again = try await TestAgent.start(library: agent.library, semanticSources: fake.sources())
        defer { again.stop() }
        let reopened = try await again.semantic()
        #expect(reopened.state == .paused && reopened.progress == paused.progress, "防：重开以后说的百分之几变少了：\(reopened)")

        _ = try await again.act(.resume)
        #expect(try await again.semanticUntil { $0.state == .ready }.on)
        #expect(fake.starts("model.safetensors").last == half, "接着下从一半往下要：\(fake.starts("model.safetensors"))")
        #expect(try Data(contentsOf: again.library.appending(path: "模型/Tiny-Embedding/model.safetensors")) == fake.files["model.safetensors"])
    }

    @Test("后台在下的时候退了：重开自己接着下；模型下载源换成 Hugging Face 那一路也下得好")
    func resumesAfterRestart() async throws {
        let fake = try FakeModelServer.start()
        defer { fake.stop() }
        let hub = fake.sources(models: [.huggingFace(URL(string: "\(fake.base)/hub")!)])
        let held = "/hub/\(FakeModelServer.modelID)/resolve/main/config.json"
        fake.hold(path: held)
        let first = try await TestAgent.start(semanticSources: hub)
        _ = try await first.act(.download)
        try await until { fake.requests(path: held) == 1 }
        first.stop(keepLibrary: true)
        fake.release(held)

        let again = try await TestAgent.start(library: first.library, semanticSources: hub)
        defer { again.stop() }
        let ready = try await again.semanticUntil { $0.state == .ready }
        #expect(ready.on)
        #expect(try Data(contentsOf: again.library.appending(path: "模型/Tiny-Embedding/model.safetensors")) == fake.files["model.safetensors"])
    }

    @Test("装 Python、装库时第一个下载源下一点就卡住（连着、不再给数据、不报错）：一阵子没进展就停掉、换下一个，照样装好；卡住那回下的一点清掉（待定第 20 张）")
    func stuck() async throws {
        // 3 秒没进展算卡住。机器忙时起一个假 uv 进程就要几秒，好好的源还没开始下也被当成卡住（1 秒的 2026-12-01 CI 遇到过），那就放宽再来
        let problem = try await Patience.stretching { times in try await stuckOnce(stall: Int(3 * times)) }
        #expect(problem == nil, "放宽到多久都不行：\(problem ?? "")")
    }

    /// 回 nil 是好的；好好的源也被当成卡住、装不成，回当时的样子。
    /// 不核对用了多久：没停掉卡住的，假 uv 睡满 60 秒算装好了，下面「换了下一个源」那两句就过不了
    private func stuckOnce(stall: Int) async throws -> String? {
        let fake = try FakeModelServer.start()
        defer { fake.stop() }
        fake.stuck = true
        let agent = try await TestAgent.start(semanticSources: fake.sources(stall: .seconds(stall)))
        defer { agent.stop() }
        _ = try await agent.act(.download)
        let ready = try await agent.semanticUntil { $0.state == .ready || $0.state == .failed }
        guard ready.state == .ready else { return "\(stall) 秒：\(ready)" }
        #expect(ready.error == nil && ready.on, "\(ready)")
        let calls = fake.calls
        #expect(calls.contains { $0.hasPrefix("python install 3.12") && $0.contains("mirror=\(fake.base)/dead/python") })
        #expect(calls.contains { $0.hasPrefix("python install 3.12") && $0.contains("mirror= |") }, "装 Python 换了官方源：\(calls)")
        #expect(calls.contains { $0.hasPrefix("pip install") && $0.contains("index=\(fake.base)/dead/simple") })
        #expect(calls.contains { $0.hasPrefix("pip install") && $0.contains("index=\(fake.base)/pypi/simple") }, "装库换了下一个镜像：\(calls)")
        #expect(!calls.contains("装 Python 时 .temp 在"), "换下一个源之前清掉了卡住那回下的半截：\(calls)")
        #expect(!FileManager.default.fileExists(atPath: agent.library.appending(path: "运行环境/python/.temp").path), "装好以后也没留下")

        // 哪个源都卡住：停着、说为什么，半截不留在资料库里
        _ = try await agent.act(.delete)
        fake.stuckPython = true
        _ = try await agent.act(.download)
        let failed = try await agent.semanticUntil { $0.state == .failed }
        #expect(failed.error == "未能安装 Python（已尝试全部 2 个下载源）：\(stall) 秒没有进展，网络可能已中断", "\(failed)")
        #expect(!FileManager.default.fileExists(atPath: agent.library.appending(path: "运行环境/python/.temp").path), "没装成也不留半截")
        return nil
    }

    @Test("校验不对：删掉重下一回；装不上 Python、装不上库：说为什么、停着，点重试接着；试算的数不对不算能用；删掉：运行环境和模型都删、腾出地方")
    func failures() async throws {
        let fake = try FakeModelServer.start()
        defer { fake.stop() }
        fake.corrupt("config.json")
        fake.failPython = true
        let agent = try await TestAgent.start(semanticSources: fake.sources())
        defer { agent.stop() }
        _ = try await agent.act(.download)
        let failed = try await agent.semanticUntil { $0.state == .failed }
        #expect(failed.part == 0 && failed.error?.hasPrefix("未能安装 Python（已尝试全部 2 个下载源）：error: Failed to install cpython-3.12") == true, "\(failed)")
        #expect(failed.progress > 0, "下好的 uv 算上了")

        fake.failPython = false
        fake.failPackages = true
        _ = try await agent.act(.resume)
        let noPackages = try await agent.semanticUntil { $0.state == .failed }
        #expect(noPackages.part == 1 && noPackages.error?.hasPrefix("未能安装 PyTorch 和模型所需的库（已尝试全部 2 个下载源）：error: No solution found") == true,
                "防：说成「未能安装PyTorch…」（拆成公用的那回丢过空格）：\(noPackages)")

        fake.failPackages = false
        _ = try await agent.act(.resume)
        let ready = try await agent.semanticUntil { $0.state == .ready }
        #expect(ready.on)
        #expect(fake.requests("config.json") == 2, "校验不对删掉重下了一回")
        #expect(try Data(contentsOf: agent.library.appending(path: "模型/Tiny-Embedding/config.json")) == fake.files["config.json"])

        // 设置「资料库」的「已用空间」先数一回：本地模型那两块有东西（第 1 段第 46 张）
        func local() async throws -> Int64 {
            let parts = try WindowAPI.decoder.decode(SettingsAPI.Storage.self, from: try await agent.get(SettingsAPI.storage).data).parts
            return parts.filter { ["models", "runtimes"].contains($0.name) }.reduce(0) { $0 + $1.bytes }
        }
        #expect(try await local() > 0)

        // 删掉：都删了，回到没下；向量服务也退了
        let removed = try await agent.act(.delete)
        #expect(try await local() == 0, "删掉以后「已用空间」马上重数，不再写着模型的大小（防：30 秒里还给上回数的）")
        #expect(removed == Model(key: .semantic, state: .none, progress: 0, part: 0, on: false, error: nil, running: false, bytes: 0, memory: 6_000_000_000))
        for gone in ["运行环境/uv", "运行环境/python", "运行环境/向量服务", "模型/Tiny-Embedding"] {
            #expect(!FileManager.default.fileExists(atPath: agent.library.appending(path: gone).path), "\(gone)")
        }
        #expect(FileManager.default.fileExists(atPath: agent.library.appending(path: "运行环境").path), "资料库的「运行环境」那一块还在")

        // 试算回来的数不对：不算能用，说清楚
        let wrong = try FakeModelServer.start(dims: 3)
        defer { wrong.stop() }
        let other = try await TestAgent.start(semanticSources: wrong.sources())
        defer { other.stop() }
        _ = try await other.act(.download)
        let bad = try await other.semanticUntil { $0.state == .failed }
        #expect(bad.error == "向量的维度不正确：3，应为 4" && bad.part == 2, "\(bad)")
        #expect(try await other.act(.delete).state == .none, "没下成的也能删")
    }

    @Test("这时候做不了的回 409（在下时删、没下时开）；只给窗口用；写错的拒收；应用里带的向量服务脚本写法没错")
    func edges() async throws {
        let fake = try FakeModelServer.start()
        defer { fake.stop() }
        fake.hold("config.json")
        let agent = try await TestAgent.start(semanticSources: fake.sources())
        defer { agent.stop() }
        let refused = try await agent.send("POST", LocalModelAPI.model, body: TestAgent.localBody(.on), origin: nil)
        #expect(refused.status == 409 && refused.body["error"].string == "语义搜索尚未下载")
        _ = try await agent.act(.download)
        let deleting = try await agent.send("POST", LocalModelAPI.model, body: TestAgent.localBody(.delete), origin: nil)
        #expect(deleting.status == 409 && deleting.body["error"].string == "语义搜索正在下载，请先暂停再删除", "防：正在下的时候删，删完又被写回来")
        fake.release("config.json")

        #expect(try await agent.send("GET", LocalModelAPI.state, origin: "https://x.com").status == 403)
        #expect(try await agent.send("POST", LocalModelAPI.model, body: TestAgent.localBody(.on), origin: "https://x.com").status == 403)
        #expect(try await agent.send("GET", LocalModelAPI.model, origin: nil).status == 405)
        for bad in [#"{"key": "speech", "action": "download"}"#, #"{"key": "semantic", "action": "later"}"#, "不是 JSON"] {
            #expect(try await agent.send("POST", LocalModelAPI.model, body: Data(bad.utf8), origin: nil).status == 400, "\(bad)")
        }

        // 应用里带的那份脚本：Python 读得懂（防：打包进去、真下好了模型才发现跑不起来）
        let script = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Sources/Agent/Semantic/embedding_service.py").standardizedFileURL
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/env")
        process.arguments = ["python3", "-I", "-c", "import ast, sys; ast.parse(open(sys.argv[1], encoding='utf-8').read())", script.path]
        try process.run()
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
    }

    @Test("三边消息样例：几种样子后台写出来的和样例一样；网页发的三条请求后台读得懂")
    func samples() async throws {
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Samples/WindowMessages.json")
        let samples = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any] ?? [:]
        let written = try #require(samples["localModelStates"] as? [Any])
        let states = try written.map { try WindowAPI.decoder.decode(Model.self, from: JSONSerialization.data(withJSONObject: $0)) }
        #expect(states.map(\.state) == [.none, .downloading, .paused, .failed, .ready, .downloading] && states.last?.updating == true, "最后一种是正在更新库")
        // 防：后台改了字段名、没有的写不写，网页读不出下到哪了
        #expect(try JSONSerialization.jsonObject(with: WindowAPI.encoder.encode(states)) as? NSArray == written as NSArray)
        // 后一份是语义搜索用着接口的向量模型（待定第 303 张）：排着的写停在哪、几点再试
        for name in ["localModels", "onlineVectors"] {
            let all = try #require(samples[name])
            let decoded = try WindowAPI.decoder.decode(LocalModelAPI.State.self, from: JSONSerialization.data(withJSONObject: all))
            #expect(try JSONSerialization.jsonObject(with: WindowAPI.encoder.encode(decoded)) as? NSDictionary == all as? NSDictionary, "\(name)")
        }

        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let web = try #require(samples["webToShell"] as? [String: [String: Any]])
        // 关掉：后台读得懂（这时还没下好，后台回 409，只看读不读得懂）
        let off = try #require(web["turnSemanticOff"])
        #expect(try JSONDecoder().decode(LocalModelAPI.Request.self, from: Data((off["body"] as! String).utf8)) == LocalModelAPI.Request(key: .semantic, action: .off))
        for name in ["requestLocalModels", "downloadSemantic"] {
            let sample = try #require(web[name])
            let reply = try await agent.send(sample["method"] as! String, sample["path"] as! String,
                                             body: Data(((sample["body"] as? String) ?? "").utf8), origin: nil)
            #expect(reply.status == 200, "\(name)：\(reply.body)")
        }
    }

    @Test("模型照头一回拿到的清单下：下到一半后台重开、换了下载源，不再要清单，照存着的核对；下载源回话成了却不给字节，也算没成，不在那里空转")
    func listing() async throws {
        let fake = try FakeModelServer.start()
        defer { fake.stop() }
        fake.hold("model.safetensors")
        let first = try await TestAgent.start(semanticSources: fake.sources(models: [.modelScope(URL(string: "\(fake.base)/scope")!)]))
        _ = try await first.act(.download)
        try await until { fake.waiting("model.safetensors") }
        first.stop(keepLibrary: true)
        fake.release("model.safetensors")
        #expect(FileManager.default.fileExists(atPath: first.library.appending(path: "模型/Tiny-Embedding/.清单.json").path))

        let again = try await TestAgent.start(library: first.library, semanticSources: fake.sources(models: [.huggingFace(URL(string: "\(fake.base)/hub")!)]))
        defer { again.stop() }
        #expect(try await again.semanticUntil { $0.state == .ready }.on)
        #expect(fake.requests(path: "/hub/api/models/\(FakeModelServer.modelID)/tree/main") == 0, "防：换了下载源又照那边的清单下，两边的版本混着")
        #expect(try Data(contentsOf: again.library.appending(path: "模型/Tiny-Embedding/model.safetensors")) == fake.files["model.safetensors"])

        let empty = try FakeModelServer.start()
        defer { empty.stop() }
        empty.empty("model.safetensors")
        let other = try await TestAgent.start(semanticSources: empty.sources())
        defer { other.stop() }
        _ = try await other.act(.download)
        let failed = try await other.semanticUntil { $0.state == .failed }
        #expect(failed.error?.hasSuffix("下载 model.safetensors 失败（已尝试 6 次）：下载源返回的内容为空") == true, "\(failed)")
    }

    @Test("向量服务还在加载时又来一件：等同一个起好，两件都算成、只起了一个；准备到「试算一句」那步时暂停，马上停、向量服务跟着退出")
    func overlapping() async throws {
        let folder = TestTemp.root.appending(path: "himind-embed-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("4".utf8).write(to: folder.appending(path: "dims.txt"))
        try Data("1".utf8).write(to: folder.appending(path: "起慢点.txt"))
        let service = EmbeddingService(idle: .seconds(60))
        let launch = EmbeddingService.Launch(python: URL(filePath: "/usr/bin/python3"), script: TestAgent.fakeEmbedding, model: folder,
                                             log: folder.appending(path: "日志/向量服务.log"))
        async let one = service.embed(["一"], instruction: nil, using: launch)
        async let two = service.embed(["二"], instruction: nil, using: launch)
        let both = try await [one, two]
        #expect(both.map(\.count) == [1, 1])
        let starts = try String(contentsOf: folder.appending(path: "starts.txt"), encoding: .utf8).split(separator: "\n")
        #expect(starts.count == 1, "防：两件一起来，起了两个、互相停掉，两件都没算成")
        await service.stop()

        let fake = try FakeModelServer.start(slowStart: Patience.stuck)
        defer { fake.stop() }
        let agent = try await TestAgent.start(semanticSources: fake.sources())
        defer { agent.stop() }
        _ = try await agent.act(.download)
        _ = try await agent.semanticUntil { $0.running }
        let clock = ContinuousClock()
        var paused: Model?
        let took = try await clock.measure { paused = try await agent.act(.pause) }
        #expect(paused?.state == .paused && paused?.running == false, "防：暂停了还在加载模型、白占内存：\(String(describing: paused))")
        #expect(took < Patience.limit, "防：暂停要等模型加载完才回：\(took)")
    }

    struct Embedded: Decodable, Equatable {
        var texts: [String]
        var instruction: String?
    }

    /// 假向量服务记下的每一回算了什么
    func embedCalls(_ model: URL) throws -> [Embedded] {
        try String(contentsOf: model.appending(path: "calls.txt"), encoding: .utf8).split(separator: "\n")
            .map { try JSONDecoder().decode(Embedded.self, from: Data($0.utf8)) }
    }

    /// 等到条件成立
    func until(_ condition: @Sendable () async throws -> Bool) async throws {
        for _ in Patience() {
            if try await condition() { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        Issue.record("\(Patience.ranOut)")
        throw CancellationError()
    }
}
