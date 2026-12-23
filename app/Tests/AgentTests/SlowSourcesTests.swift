import Foundation
import Testing
@testable import Agent

/// 装 Python、装库时下载源太慢就换（待定第 137 张）：原来只在一点不涨（卡住）时换，
/// 一直在涨、只是很慢的镜像（2026-12-14 遇到过每秒几十 KB）一等二十分钟
@Suite struct SlowSourcesTests {
    /// 开头 3 秒平均每秒不到 20 KB 算太慢（真的是 30 秒、200 KB）
    private static let slow = slow(1)
    private static func slow(_ times: Double) -> RuntimeSources.Slow { .init(below: 20_000, within: .seconds(3 * times)) }
    private static let sh = URL(filePath: "/bin/sh")

    @Test("一直在涨、只是太慢：开头那一阵过完就停掉，说多慢（防：慢的源一直等着）")
    func slowIsStopped() async throws {
        let folder = try ModelRuntimeRunTests.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        // 每 0.2 秒 100 字节，每秒约 500 字节，下 20 秒：没被停掉就照常下完、不报错，下面说没拦住（不一直卡着整套检查）
        let script = #"i=0; while [ $i -lt 100 ]; do printf %0100d 0 >> "$1/慢慢下"; sleep 0.2; i=$((i+1)); done"#
        await #expect {
            try await ModelRuntime.run(Self.sh, ["-c", script, "sh", folder.path], owner: "检查",
                                       stall: .init(folders: [folder], after: .seconds(20), slow: Self.slow))
        } throws: { error in
            guard let tooSlow = error as? ModelRuntime.TooSlow else { return false }
            return tooSlow.speed < 20_000 && "\(tooSlow)".hasPrefix("开头 3 秒平均每秒 0 KB，不到 20 KB")
        }
    }

    @Test("开头够快：不停，等它做完（防：好好的源被当成太慢换掉）")
    func fastIsKept() async throws {
        // 每 0.1 秒 50 KB、每秒约 500 KB，下 6 秒以上：开头那一阵过完时还在下。机器忙时 3 秒里可能还没起来，没过就一起放长再来
        let wrong = await Patience.stretching { times in
            do {
                let folder = try ModelRuntimeRunTests.folder()
                defer { try? FileManager.default.removeItem(at: folder) }
                let count = Int(60 * times)
                let script = #"i=0; while [ $i -lt $2 ]; do head -c 50000 /dev/zero >> "$1/下着"; sleep 0.1; i=$((i+1)); done"#
                try await ModelRuntime.run(Self.sh, ["-c", script, "sh", folder.path, "\(count)"], owner: "检查",
                                           stall: .init(folders: [folder], after: .seconds(20 * times), slow: Self.slow(times)))
                let bytes = FileDownload.bytes(in: folder)
                return bytes == Int64(50_000 * count) ? nil : "没做完就回来了：\(bytes) 字节"
            } catch { return "\(error)" }
        }
        #expect(wrong == nil)
    }

    @Test("不看快慢的那一回（都慢、回头接着用最快的）：再慢也等它做完")
    func noLimitWaits() async throws {
        let folder = try ModelRuntimeRunTests.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let script = #"i=0; while [ $i -lt 25 ]; do printf %0100d 0 >> "$1/慢慢下"; sleep 0.2; i=$((i+1)); done"#
        try await ModelRuntime.run(Self.sh, ["-c", script, "sh", folder.path], owner: "检查", stall: .init(folders: [folder], after: Patience.limit))
        #expect(FileDownload.bytes(in: folder) == 2500)
    }

    @Test("换源：太慢的先放下；哪个都没成而有太慢的，回头用最快的、这回不嫌慢；有一个成了就用它（防：只换不回头，落在更慢的那个上）")
    func fallsBackToFastest() async throws {
        let stall = ModelRuntime.Stall(folders: [], after: .seconds(1))
        // 每样：每秒多少字节（nil 是一试就没成），看快慢时不到 20 KB 算太慢、够快就成了；记下每回是看快慢还是不嫌慢
        func run(_ speeds: [Int64?], fallbackFails: Bool = false) async -> (tried: [String], error: String?) {
            let tried = Tried()
            let tries = speeds.enumerated().map { index, speed in
                { @Sendable (watch: ModelRuntime.Stall) async throws in
                    tried.add("\(index + 1)\(watch.slow == nil ? "不嫌慢" : "看快慢")")
                    guard let speed else { throw ModelRuntime.Failure(description: "第 \(index + 1) 个连不上") }
                    if watch.slow != nil, speed < Self.slow.below { throw ModelRuntime.TooSlow(speed: speed, slow: Self.slow) }
                    if fallbackFails { throw ModelRuntime.Failure(description: "第 \(index + 1) 个回头也没成") }
                }
            }
            do { try await ModelRuntime.fastestThatWorks(tries, stall: stall, slow: Self.slow, what: "装好", owner: "检查") } catch {
                return (tried.list, "\(error)")
            }
            return (tried.list, nil)
        }
        let fastest = await run([3_000, 8_000, nil])
        #expect(fastest.tried == ["1看快慢", "2看快慢", "3看快慢", "2不嫌慢"] && fastest.error == nil, "\(fastest)")
        let tie = await run([5_000, 5_000])
        #expect(tie.tried == ["1看快慢", "2看快慢", "1不嫌慢"], "一样快取前面的：\(tie)")
        let still = await run([3_000, nil, 0])
        #expect(still.tried == ["1看快慢", "2看快慢", "3看快慢", "1不嫌慢"], "一点不涨的不算快：\(still)")
        let worked = await run([3_000, 300_000, 8_000])
        #expect(worked.tried == ["1看快慢", "2看快慢"] && worked.error == nil, "够快的成了就用它，不回头：\(worked)")
        let none = await run([nil, nil])
        #expect(none.tried == ["1看快慢", "2看快慢"] && none.error == "未能装好（已尝试全部 2 个下载源）：第 2 个连不上", "\(none)")
        let fallback = await run([3_000, nil], fallbackFails: true)
        #expect(fallback.error == "未能装好（已尝试全部 2 个下载源）：第 1 个回头也没成", "说回头那一回的原因：\(fallback)")
    }

    @Test("真走一遍：装 Python、装库时排第一个的源一直在下、只是很慢：开头那一阵过完换下一个，照样装好（防：一等二十分钟）")
    func switchesSlowMirror() async throws {
        let fake = try FakeModelServer.start()
        defer { fake.stop() }
        fake.slowMirror = true
        let agent = try await TestAgent.start(semanticSources: fake.sources(slow: Self.slow))
        defer { agent.stop() }
        _ = try await agent.act(.download)
        let ready = try await agent.semanticUntil { $0.state == .ready }
        #expect(ready.error == nil && ready.on, "\(ready)")
        // 慢的那个没被换掉也能慢慢下完（要 12 秒）、装好：换没换看后来有没有叫下一个，不看用了多久
        let calls = fake.calls
        #expect(calls.contains { $0.hasPrefix("python install 3.12") && $0.contains("mirror= |") }, "装 Python 换了官方源：\(calls)")
        #expect(calls.contains { $0.hasPrefix("pip install") && $0.contains("index=\(fake.base)/pypi/simple") }, "装库换了下一个镜像：\(calls)")
    }

    @Test("下文件的这一回：开头够快就等它下完；太慢就停掉、说多慢，已经写下的留着（待定第 158 张；防：好好的源被换掉、换源时从头下）")
    func watchesFileSpeed() async throws {
        let folder = try ModelRuntimeRunTests.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "下着.part")
        FileManager.default.createFile(atPath: file.path, contents: nil)
        // 每隔 every 往 .part 后面接 chunk 个字节，接 times 回；被停掉时 sleep 跟着停
        func writing(_ chunk: Int, every: Duration, times: Int) -> @Sendable () async throws -> Void {
            {
                for _ in 0..<times {
                    try await Task.sleep(for: every)
                    let handle = try FileHandle(forWritingTo: file)
                    try handle.seekToEnd()
                    try handle.write(contentsOf: Data(count: chunk))
                    try handle.close()
                }
            }
        }
        // 每秒约 500 KB、下 4 秒：开头那一阵过完时还在下。机器忙时 3 秒里可能写不上几回，没过就一起放长再来
        let wrong = await Patience.stretching { times in
            let before = FileDownload.bytes(in: folder), count = Int(40 * times)
            do {
                try await ModelRuntime.watchingSpeed(of: folder, Self.slow(times), writing(50_000, every: .milliseconds(100), times: count))
            } catch { return "\(error)" }
            let grown = FileDownload.bytes(in: folder) - before
            return grown == Int64(50_000 * count) ? nil : "没下完就回来了：\(grown) 字节"
        }
        #expect(wrong == nil)
        let whole = FileDownload.bytes(in: folder)
        // 每秒约 500 字节、要下 20 秒
        await #expect {
            try await ModelRuntime.watchingSpeed(of: folder, Self.slow, writing(100, every: .milliseconds(200), times: 100))
        } throws: { error in
            "\(error)".hasPrefix("开头 3 秒平均每秒 0 KB，不到 20 KB")
        }
        let kept = FileDownload.bytes(in: folder)
        #expect(kept >= whole && kept < whole + 10_000, "停掉了不再写，写下的留着：\(whole) → \(kept)")
    }

    @Test("真走一遍：下 uv、下模型文件时排第一个的源连上了却一直不给：开头那一阵过完换下一个，接着下完（待定第 158 张；防：等满一分钟、重试六回才换）")
    func switchesSilentFileSource() async throws {
        let fake = try FakeModelServer.start()
        defer { fake.stop() }
        let id = FakeModelServer.modelID
        fake.hold(path: "/dead/uv.whl")
        fake.hold(path: "/scope/models/\(id)/resolve/master/model.safetensors")
        let models: [ModelSource] = [.modelScope(URL(string: "\(fake.base)/scope")!), .huggingFace(URL(string: "\(fake.base)/hub")!)]
        let agent = try await TestAgent.start(semanticSources: fake.sources(models: models, slow: Self.slow))
        defer { agent.stop() }
        let started = ContinuousClock.now
        _ = try await agent.act(.download)
        let ready = try await agent.semanticUntil { $0.state == .ready }
        #expect(ready.error == nil && ready.on, "\(ready)")
        #expect(fake.requests(path: "/pypi/uv.whl") >= 1, "uv 换了下一个源")
        #expect(fake.requests(path: "/hub/\(id)/resolve/main/model.safetensors") >= 1, "模型文件换了下一个源")
        // 平时六七秒。照原来那样，两回各要等满一分钟、重试六回
        #expect(started.duration(to: .now) < Patience.limit, "两回各等开头那 3 秒")
    }

    @Test("下 uv 时下到一半换了源：设置页这一步的进度不把前一个源下的那段算两遍（待定第 159 张；防：进度往前跳）")
    func uvProgressOnce() async throws {
        let fake = try FakeModelServer.start()
        defer { fake.stop() }
        // 排第一个的源给一半就不给了：接着要的那一回一直不回话，开头那 3 秒过完换下一个
        fake.halfThenSilent(path: "/dead/uv.whl")
        let folder = try ModelRuntimeRunTests.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let downloads = fake.sources(slow: Self.slow).downloads
        let recipe = ModelRecipe(key: .semantic, name: "检查", memory: 0, downloads: downloads, venv: "向量服务", staging: "uv",
                                 installPackages: "装库", fetchModel: "下模型", log: "检查.log", awake: "himind: check")
        let runtime = ModelRuntime(root: folder.appending(path: "运行环境"), cache: folder.appending(path: "缓存"), recipe: recipe,
                                   download: FileDownload(network: .ephemeral, retryAfter: .zero), turns: RuntimeTurns())
        let reported = Bytes()
        try await runtime.fetchUV(progress: reported.add)
        #expect(fake.requests(path: "/dead/uv.whl") == 2 && fake.requests(path: "/pypi/uv.whl") == 1, "下了一半、接着要没回话，换了下一个源")
        #expect(FileManager.default.fileExists(atPath: runtime.uv.path))
        #expect(reported.current == downloads.runtime.uv.size, "报的一共是 uv 那么大：\(reported.current)，uv \(downloads.runtime.uv.size)")
    }
}

/// 换源时试了哪几回
private final class Tried: @unchecked Sendable {
    private let lock = NSLock()
    private var kept: [String] = []
    func add(_ one: String) { lock.withLock { kept.append(one) } }
    var list: [String] { lock.withLock { kept } }
}
