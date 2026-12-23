import Foundation
import Shared
import Testing
@testable import Agent

// 本地模型统一管理第 01 张（docs/adr/0012）：所有本地模型的库照同一张版本单装，下库的缓存共用、装完不删，删掉一个模型时清掉缓存。
// 下载对着本机的假下载源（FakeModelServer），假 uv 不真装库，只假装缓存：要装的每样缓存里没有就记「下」，有了记「缓存里有」。
@Suite struct PackageVersionsTests {
    @Test("版本单：两个本地模型要的每样库都在版本单上，两边用的是同一张（防：写错一个名字，到用户点下载才装不上；两个模型各写各的版本）")
    func livePins() throws {
        let recipes = [SemanticSources.live.downloads, SpeechSources.live]
        for recipe in recipes {
            let missing = recipe.packages.filter { recipe.runtime.versions[$0] == nil }
            #expect(missing.isEmpty, "版本单上没有：\(missing)")
        }
        #expect(recipes.allSatisfy { $0.runtime.versions == PackageVersions.live })
        let semantic = try SemanticSources.live.downloads.pinned, speech = try SpeechSources.live.pinned
        #expect(semantic.contains("transformers==5.24.1") && speech.contains("transformers==5.24.1") && speech.contains("mlx-audio==0.6.8"))
        #expect(Set(SemanticSources.live.downloads.packages).isSuperset(of: ["transformers", "numpy"]))
        #expect(Set(SpeechSources.live.packages).isSuperset(of: ["transformers", "numpy"]))
    }

    @Test("交给 uv 的约束：版本单上每样一行「名字==版本」，按名字排（防：漏了哪样，它带进来的版本跟着网上走）")
    func constraints() {
        var sources = RuntimeSources.live
        sources.versions = ["numpy": "2.5.5", "mlx": "0.32.5", "Pillow": "13.0.0"]
        #expect(sources.constraints == "Pillow==13.0.0\nmlx==0.32.5\nnumpy==2.5.5\n")
        #expect(RuntimeSources.live.constraints.split(separator: "\n").count == PackageVersions.live.count)
    }

    @Test("两个模型先后下：库照版本单装、两边都要的第二回从缓存拿；缓存不删；删掉一个清缓存、另一个照常能用；都删了缓存也没了")
    func sharedCache() async throws {
        let (semantic, speech) = (try FakeModelServer.start(), try FakeModelServer.startSpeech())
        defer { semantic.stop(); speech.stop() }
        let agent = try await TestAgent.start(semanticSources: semantic.sources(), speechSources: speech.speechSources())
        defer { agent.stop() }
        let runtime = agent.library.appending(path: "运行环境"), cache = agent.library.appending(path: "缓存/uv")

        _ = try await agent.act(.download)
        _ = try await agent.modelUntil(.semantic) { $0.state == .ready }
        _ = try await agent.act(.download, .asr)
        _ = try await agent.modelUntil(.asr) { $0.state == .ready }
        // 第一个下的那个装的 uv，两个模型都是它在装库：调用都记在它那边
        let calls = semantic.calls + speech.calls
        let installs = calls.filter { $0.hasPrefix("pip install") && $0.contains("/pypi/simple |") }
        #expect(installs.count == 2, "\(calls)")
        for (venv, names) in [("向量服务", FakeModelServer.packages), ("语音识别", FakeModelServer.speechPackages)] {
            let file = runtime.appending(path: "\(venv)/版本单.txt")
            #expect(installs.contains { $0.contains("--constraints \(file.path) \(FakeModelServer.pinned(names))") }, "\(venv)：照版本单装、整张当约束")
            #expect(try String(contentsOf: file, encoding: .utf8) == semantic.sources().downloads.runtime.constraints, "防：约束那份不是版本单")
        }
        #expect(installs.allSatisfy { $0.contains("cache=\(cache.path) ") && $0.hasSuffix("link=clone") }, "两个模型共用一个缓存、克隆进 venv：\(installs)")
        #expect(calls.filter { $0 == "下 numpy" }.count == 1 && calls.contains("缓存里有 numpy"), "防：两边都要的库下两回：\(calls)")
        #expect(FileManager.default.fileExists(atPath: cache.appending(path: "numpy").path), "装好以后缓存不删")

        // 删掉语义搜索：语音识别还装着，缓存交给 uv 清（不在删掉这一下等它）；语音识别照常能用
        _ = try await agent.act(.delete)
        try await until("缓存清掉了") { !FileManager.default.fileExists(atPath: cache.path) }
        #expect((semantic.calls + speech.calls).contains { $0.hasPrefix("cache clean") })
        #expect(try await agent.model(.asr).state == .ready)
        _ = try await agent.saveTranscribe(url: "", model: "", key: nil, engine: .local)
        #expect(try await agent.transcribeSettings().ready)

        // 只剩一个模型时删掉它：缓存跟着共用的 uv、Python 当场一起删，不用 uv 清
        _ = try await agent.act(.delete, .asr)
        _ = try await agent.act(.download)
        _ = try await agent.modelUntil(.semantic) { $0.state == .ready }
        #expect(FileManager.default.fileExists(atPath: cache.path))
        let cleans = (semantic.calls + speech.calls).filter { $0.hasPrefix("cache clean") }.count
        _ = try await agent.act(.delete)
        #expect(!FileManager.default.fileExists(atPath: cache.path), "都删了：下库的缓存也删")
        #expect(!FileManager.default.fileExists(atPath: runtime.appending(path: "python").path))
        #expect((semantic.calls + speech.calls).filter { $0.hasPrefix("cache clean") }.count == cleans)
    }

    @Test("第二个模型装库时暂停、后台重开：进度不把第一个模型留在缓存里的库算成自己的（防：缓存共用以后，装库那一步一开始就显示满了）")
    func progressOwnsNotTheCache() async throws {
        let (semantic, speech) = (try FakeModelServer.start(), try FakeModelServer.startSpeech())
        defer { semantic.stop(); speech.stop() }
        var speechSources = speech.speechSources()
        speechSources.sizes.packages = 1_000_000
        let first = try await TestAgent.start(semanticSources: semantic.sources(), speechSources: speechSources)
        _ = try await first.act(.download)
        _ = try await first.modelUntil(.semantic) { $0.state == .ready }
        // 装 uv 的是语义搜索那边：它的假 uv 装库先等几秒，好在装库这一步暂停
        semantic.slowPackages = true
        _ = try await first.act(.download, .asr)
        _ = try await first.modelUntil(.asr) { $0.state == .downloading && $0.part == 1 }
        _ = try await first.act(.pause, .asr)
        first.stop(keepLibrary: true)
        let agent = try await TestAgent.start(library: first.library, semanticSources: semantic.sources(), speechSources: speechSources)
        defer { agent.stop() }
        let paused = try await agent.model(.asr)
        #expect(paused.state == .paused && paused.part == 1)
        #expect(paused.progress < 10, "缓存里有 600 KB 是语义搜索的，装库这一步占 1 MB：\(paused.progress)%")
    }

    @Test("版本单上没有的名字：那一行没下成、说清缺哪个（防：整个后台停掉）")
    func missingPin() async throws {
        let speech = try FakeModelServer.startSpeech()
        defer { speech.stop() }
        var sources = speech.speechSources()
        sources.packages.append("not-pinned")
        let agent = try await TestAgent.start(speechSources: sources)
        defer { agent.stop() }
        _ = try await agent.act(.download, .asr)
        let failed = try await agent.modelUntil(.asr) { $0.state == .failed }
        #expect(failed.error?.contains("版本单中没有 not-pinned") == true, "\(failed.error ?? "")")
    }

    private func until(_ what: String, _ done: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(10)
        while !done() {
            guard ContinuousClock.now < deadline else { Issue.record("10 秒还没：\(what)"); return }
            try await Task.sleep(for: .milliseconds(50))
        }
    }
}
