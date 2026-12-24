import Foundation
import Testing
@testable import Agent

// 叫停 restic（待定第 247 张）：正好卡在程序刚起来、系统还没标成「在跑」的那一下叫停，也要停得下。
// 顺的（跑到一半叫停）在 TidyEraseTroubleTests、BackupRemoteTests。
@Suite struct ResticStopTests {
    @Test("起来之前就叫停了的也停得下（防：那一下落空，程序照样跑到底，等它的一直等不完）")
    func beforeStart() async throws {
        let tool = try TidyTool()
        try tool.set(tool.waiting, "snapshots")  // 没人叫停，它就一直等
        let restic = Restic(program: tool.program, cache: try BackupTests.temporary("缓存"))
        let job = Task {
            while !Task.isCancelled { await Task.yield() }
            return try await restic.run(["snapshots"], repository: "没有这一份", password: "编的")
        }
        // 停不下来的话 20 秒后放它走（它会说没有这份备份，退出的号不一样），免得这条检查自己卡死
        let release = Task {
            try await Task.sleep(for: .seconds(20))
            try tool.set(tool.waiting, nil)
        }
        defer { release.cancel() }
        job.cancel()
        let code = try await job.value.code
        #expect([2, 130].contains(code), "退出的号是 \(code)：不是被叫停的")
    }
}
