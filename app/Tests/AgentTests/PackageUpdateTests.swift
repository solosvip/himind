import Foundation
import Shared
import Testing
@testable import Agent

// 版本单改了，已经下好的本地模型下回用到时自己补装库（本地模型统一管理第 02 张，docs/adr/0012）：
// 照旧版本单下好一个模型、后台停掉，换一张版本单（numpy 升一版，两个假模型都要它）在同一个资料库上重开，看用到它时怎么补装。
// 下载对着本机的假下载源（FakeModelServer：假 uv 只记被叫了什么），向量服务、语音识别服务用假的，绝不连真的 PyPI、魔搭。
@Suite struct PackageUpdateTests {
    static let newer = FakeModelServer.versions.merging(["numpy": "10.0"]) { $1 }

    @Test("版本单改了：用到之前照旧是下好的；按意思搜之前先照新单补装库——那一行在下、写正在更新库，带 wait 的也最多等一个推送那么久（防：外框 30 秒超时）；补装完照新库试一回、接着搜；不重建环境、不重下模型；版本单没再改的不补装")
    func updatesBeforeUse() async throws {
        let fake = try FakeModelServer.start()
        defer { fake.stop() }
        let first = try await TestAgent.start(semanticSources: fake.sources())
        _ = try await first.act(.download)
        _ = try await first.modelUntil(.semantic) { $0.state == .ready }
        _ = try await first.post("/v1/collect", FakeTweets.collect(root: "100", [FakeTweets.tweet("100", text: "讲长记忆的一篇笔记")]))
        try await LocalMemoryTests.until { try await first.agent.library.semanticProgress().left == 0 }
        first.stop(keepLibrary: true)
        let venvs = fake.calls.filter { $0.hasPrefix("venv") }.count
        let weights = fake.requests("model.safetensors")

        let agent = try await TestAgent.start(library: first.library, semanticSources: fake.sources(versions: Self.newer))
        let before = try await agent.model(.semantic)
        #expect(before.state == .ready && before.on && !before.updating, "防：一升级就说没下、要重下：\(before)")

        let served = agent.library.appending(path: "模型/Tiny-Embedding/calls.txt")
        let trials = try Self.trials(served)
        fake.slowPackages = true
        let preparing = try await SemanticSearchTests().search(agent, "长记忆的笔记", wait: false)
        #expect(preparing == SemanticAPI.Results(preparing: true, updating: true, items: [], hits: []), "按意思搜：网页写正在更新语义搜索要用的库：\(preparing)")
        let updating = try await agent.modelUntil(.semantic) { $0.state == .downloading }
        #expect(updating.updating && updating.part == 1 && updating.progress < 100, "那一行写正在更新库、在装库那一步：\(updating)")
        let held = try await SemanticSearchTests().search(agent, "长记忆的笔记")
        #expect(held == SemanticAPI.Results(preparing: true, updating: true, items: [], hits: []), "带 wait 的等一会儿还没补完：照旧说在更新库，网页接着问：\(held)")
        fake.slowPackages = false
        var found = try await SemanticSearchTests().search(agent, "长记忆的笔记")
        while found.updating == true { found = try await SemanticSearchTests().search(agent, "长记忆的笔记") }
        #expect(!found.preparing && found.items.map(\.id) == [1], "补装完接着搜：\(found)")
        #expect(try Self.trials(served) == trials + 1, "补装完照新库试算了一回（防：新库和模型对不上，到用的时候才发现）")
        let after = try await agent.model(.semantic)
        #expect(after.state == .ready && after.on && !after.updating, "回到原来开着的样子：\(after)")

        let installs = fake.calls.filter { $0.hasPrefix("pip install") && $0.contains("/pypi/simple |") }
        #expect(installs.count == 2 && installs.last?.contains(FakeModelServer.pinned(FakeModelServer.packages, Self.newer)) == true, "照新单装：\(installs)")
        #expect(fake.calls.filter { $0.hasPrefix("venv") }.count == venvs, "补装不重建环境（防：几 GB 的 PyTorch 重下一遍）")
        #expect(fake.requests("model.safetensors") == weights, "模型不重下")
        let constraints = agent.library.appending(path: "运行环境/向量服务/版本单.txt")
        #expect(try String(contentsOf: constraints, encoding: .utf8) == fake.sources(versions: Self.newer).downloads.runtime.constraints)
        agent.stop(keepLibrary: true)

        // 后台再重开，版本单没再改：照旧是下好的，用到时不补装
        let again = try await TestAgent.start(library: first.library, semanticSources: fake.sources(versions: Self.newer))
        defer { again.stop() }
        let calls = fake.calls.count
        #expect(try await again.agent.semantic.vectors(["x"], instruction: nil).count == 1)
        #expect(fake.calls.count == calls, "防：每回起服务都重装一遍：\(fake.calls.suffix(fake.calls.count - calls))")
    }

    @Test("补装没成：在转的视频先写在更新库，没成照没成说（带原因）；那一行没下成、写着是更新库、说清原因；这时和下载没成一样用不了——再点转文字直接说更新库没成、不自己重装；点「重试」装好、接着能转")
    func updateFails() async throws {
        let (speech, images) = (try FakeModelServer.startSpeech(), try FakeImageServer.start())
        defer { speech.stop(); images.stop() }
        let first = try await TestAgent.start(speechSources: speech.speechSources())
        _ = try await first.act(.download, .asr)
        _ = try await first.modelUntil(.asr) { $0.state == .ready }
        _ = try await first.saveTranscribe(url: "", model: "", key: nil, engine: .local)
        _ = try await first.post("/v1/collect", FakeTweets.collect(root: "100", [TranscribeTests.tweet(images)]))
        await first.downloaded()
        first.stop(keepLibrary: true)

        let agent = try await TestAgent.start(library: first.library, speechSources: speech.speechSources(versions: Self.newer))
        defer { agent.stop() }
        speech.slowPackages = true
        speech.failPackages = true
        #expect(try await agent.startTranscribe().status == 200)
        try await LocalMemoryTests.until { try await agent.transcript()?.updating == true }  // 视频下面写在更新库
        #expect(try await agent.model(.asr).updating)
        speech.slowPackages = false
        await agent.agent.transcriber.idle()
        let failed = try await agent.transcript()
        #expect(failed?.state == .failed && failed?.updating == nil && failed?.error?.hasPrefix("本地语音识别的组件更新失败") == true
                && failed?.error?.contains("重试") == true, "\(String(describing: failed))")
        let row = try await agent.model(.asr)
        #expect(row.state == .failed && row.error?.contains("No solution found") == true && row.updating, "\(row)")

        let tries = speech.calls.filter { $0.hasPrefix("pip install") }.count
        let again = try await agent.startTranscribe()
        #expect(again.status == TranscribeAPI.noEngineStatus && again.body["error"].string?.hasPrefix("本地语音识别的组件更新失败") == true, "\(again.body)")
        let settings = try await agent.transcribeSettings()
        #expect(!settings.ready && settings.missing?.hasPrefix("本地语音识别的组件更新失败") == true, "设置里说差什么：\(settings)")
        #expect(speech.calls.filter { $0.hasPrefix("pip install") }.count == tries, "防：没成以后每回用到都自己重装、一直打镜像")

        speech.failPackages = false
        _ = try await agent.act(.resume, .asr)
        let ready = try await agent.modelUntil(.asr) { $0.state == .ready }
        #expect(ready.on && !ready.updating, "\(ready)")
        #expect(try await agent.startTranscribe().status == 200)
        await agent.agent.transcriber.idle()
        let done = try await agent.transcript()
        #expect(done?.state == .done && done?.segments.isEmpty == false, "\(String(describing: done))")
    }

    @Test("补装暂停了：那一行暂停、写着是更新库，按意思搜只按关键词（不说在更新）；点「继续」装好库可试算不过：那一行没成、说清原因，印记改回没对上，搜索照旧只按关键词；好了以后点「重试」再补、搜得到")
    func pausedThenTrialFails() async throws {
        let fake = try FakeModelServer.start()
        defer { fake.stop() }
        let first = try await TestAgent.start(semanticSources: fake.sources())
        _ = try await first.act(.download)
        _ = try await first.modelUntil(.semantic) { $0.state == .ready }
        _ = try await first.post("/v1/collect", FakeTweets.collect(root: "100", [FakeTweets.tweet("100", text: "讲长记忆的一篇笔记")]))
        try await LocalMemoryTests.until { try await first.agent.library.semanticProgress().left == 0 }
        first.stop(keepLibrary: true)

        let agent = try await TestAgent.start(library: first.library, semanticSources: fake.sources(versions: Self.newer))
        defer { agent.stop() }
        fake.slowPackages = true
        _ = try await SemanticSearchTests().search(agent, "长记忆", wait: false)
        _ = try await agent.modelUntil(.semantic) { $0.state == .downloading && $0.updating }
        _ = try await agent.act(.pause)
        let paused = try await agent.modelUntil(.semantic) { $0.state == .paused }
        #expect(paused.updating && !paused.on, "\(paused)")
        let keyword = try await SemanticSearchTests().search(agent, "长记忆", wait: false)
        #expect(!keyword.preparing && keyword.updating == nil && keyword.items.map(\.id) == [1] && keyword.hits.allSatisfy { $0.part == nil }, "暂停着只按关键词：\(keyword)")

        fake.slowPackages = false
        let broken = agent.library.appending(path: "模型/Tiny-Embedding/算不成.txt")
        FileManager.default.createFile(atPath: broken.path, contents: nil)
        _ = try await agent.act(.resume)
        let failed = try await agent.modelUntil(.semantic) { $0.state == .failed }
        #expect(failed.updating && failed.error?.isEmpty == false, "试算不过：那一行没成、写着是更新库：\(failed)")
        let stamp = agent.library.appending(path: "运行环境/向量服务/.装好了")
        #expect(try String(contentsOf: stamp, encoding: .utf8).isEmpty, "印记改回没对上（下回重试再补）")
        let still = try await SemanticSearchTests().search(agent, "长记忆")
        #expect(!still.preparing && still.items.map(\.id) == [1] && still.hits.allSatisfy { $0.part == nil }, "没成时搜索不转圈、只按关键词：\(still)")

        try FileManager.default.removeItem(at: broken)
        _ = try await agent.act(.resume)
        let ready = try await agent.modelUntil(.semantic) { $0.state == .ready }
        #expect(ready.on && !ready.updating, "\(ready)")
        let found = try await SemanticSearchTests().search(agent, "长记忆")
        #expect(!found.preparing && found.items.map(\.id) == [1] && found.hits.first?.part == .body, "按意思搜到了：\(found)")
    }

    /// 假向量服务记下的「你好」（ModelSetup 试一回算的那句）有几回
    static func trials(_ calls: URL) throws -> Int {
        guard FileManager.default.fileExists(atPath: calls.path) else { return 0 }
        return try String(contentsOf: calls, encoding: .utf8).split(separator: "\n").filter { $0.contains("你好") }.count
    }
}
