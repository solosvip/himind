import Foundation
import Testing
@testable import Agent

// 装 uv、Python、库时起的外部程序（ModelRuntime.run）被停下（暂停、删掉、后台退出）：
// 停的时候它可能还没起来——正在换下一个下载源、刚建好还没启动。这时停它不能把后台弄崩（系统对还没启动的程序 terminate 会抛异常，整个后台退出；
// 2026-11-26 本地模型统一管理第 02 张的 CI 里撞上过：补装库时点暂停，正落在下不动的源刚失败、换下一个源的那一下）。
@Suite struct ModelRuntimeRunTests {
    @Test("还没起来就被停下：不起它、照停下说（防：对还没启动的程序 terminate，系统抛异常，后台整个崩掉）")
    func cancelledBeforeLaunch() async throws {
        let marker = TestTemp.root.appending(path: "himind-run-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: marker) }
        let run = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await ModelRuntime.run(URL(filePath: "/usr/bin/touch"), [marker.path], owner: "检查")
        }
        await #expect(throws: CancellationError.self) { try await run.value }
        #expect(!FileManager.default.fileExists(atPath: marker.path), "停下了就不该再起")
    }

    @Test("起来以后被停下：程序停掉、照停下说，不等它自己做完")
    func cancelledWhileRunning() async throws {
        let started = ContinuousClock.now
        let run = Task { try await ModelRuntime.run(URL(filePath: "/bin/sleep"), ["\(Patience.stuck)"], owner: "检查") }
        try await Task.sleep(for: .milliseconds(300))
        run.cancel()
        await #expect(throws: CancellationError.self) { try await run.value }
        #expect(started.duration(to: .now) < Patience.limit)
    }

    // 下东西的那几步给了 stall（待定第 20 张：网络半断时 uv 连着却不给数据、也不超时，原来一直停在 0%）
    @Test("一直往里下的不算卡住：比时限长也照常等它做完（防：慢的网被当成卡住、好好的源被换掉）")
    func slowIsNotStuck() async throws {
        // 一共下 4 秒、比时限 2 秒长；每两回之间隔 0.5 秒。机器忙时起一个进程就可能超过 2 秒，没过就一起放长再来
        let wrong = await Patience.stretching { times in
            do {
                let folder = try Self.folder()
                defer { try? FileManager.default.removeItem(at: folder) }
                let script = #"for i in 1 2 3 4 5 6 7 8; do echo x >> "$1/下着"; sleep "$2"; done"#
                try await ModelRuntime.run(URL(filePath: "/bin/sh"), ["-c", script, "sh", folder.path, "\(0.5 * times)"], owner: "检查",
                                           stall: .init(folders: [folder], after: .seconds(2 * times)))
                let bytes = FileDownload.bytes(in: folder)
                return bytes == 16 ? nil : "没做完就回来了：\(bytes) 字节"
            } catch { return "\(error)" }
        }
        #expect(wrong == nil)
    }

    @Test("下一点就不动了：过了时限停掉它、说卡住了（防：一直等着，停在 0%）")
    func stuckIsStopped() async throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let started = ContinuousClock.now
        let script = #"echo x > "$1/下了一点"; exec sleep "$2""#
        await #expect {
            try await ModelRuntime.run(URL(filePath: "/bin/sh"), ["-c", script, "sh", folder.path, "\(Patience.stuck)"], owner: "检查",
                                       stall: .init(folders: [folder], after: .seconds(1)))
        } throws: { error in
            "\(error)" == "1 秒没有进展，网络可能已中断"
        }
        #expect(started.duration(to: .now) < Patience.limit)
    }

    @Test("说完一句马上退出的：没成的原因照样是它最后说的那句（防：程序先退出、话还没从管道读完，原因只剩「没跑成（退出码 1）」，待定第 49 张）")
    func lastWordsKept() async throws {
        let script = #"echo "  × No solution found when resolving dependencies"; exit 1"#
        // 一起跑许多回：读管道和程序退出谁先到看运气，一回撞不上
        let said = await withTaskGroup(of: String.self) { group in
            for _ in 0..<200 {
                group.addTask {
                    do { try await ModelRuntime.run(URL(filePath: "/bin/sh"), ["-c", script], owner: "检查") } catch { return "\(error)" }
                    return "成了"
                }
            }
            return await group.reduce(into: [String]()) { $0.append($1) }
        }
        let lost = said.filter { $0 != "× No solution found when resolving dependencies" }
        #expect(lost.isEmpty, "200 回里 \(lost.count) 回没说对：\(Set(lost))")
    }

    @Test("时限说成人话：设置页上没装成时那一句里用")
    func limitText() {
        #expect(ModelRuntime.Stall(folders: [], after: RuntimeSources.stallLimit).limitText == "2 分钟")
        #expect(ModelRuntime.Stall(folders: [], after: .seconds(90)).limitText == "90 秒")
    }

    static func folder() throws -> URL {
        let folder = TestTemp.root.appending(path: "himind-stall-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }
}
