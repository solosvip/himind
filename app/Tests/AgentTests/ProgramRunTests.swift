import Foundation
import Testing
@testable import Agent

// 跑一个本机程序（ProgramRun）：停它的时候，它和它起的进程都停干净
@Suite struct ProgramRunTests {
    @Test("停的时候它正好又起了个进程（停之前数的名单上没有）：也一起停掉，不留在后台（待定第 123 张）")
    func stopsChildStartedWhileStopping() async throws {
        let marker = "sleep 5\(Int.random(in: 10000...99999)).5"
        // 收到停的信号先起一个进程再退：这个进程是数完名单才有的。原来只照名单一个个停，它一退，这个就没人管、一直跑下去
        let script = "trap '(exec /bin/\(marker)) & exit 0' TERM; while :; do /bin/sleep 0.05; done"
        let run = Task { await ProgramRun.run(URL(filePath: "/bin/sh"), ["-c", script], environment: [:], in: URL(filePath: "/"), timeout: .seconds(30)) }
        try await Task.sleep(for: .milliseconds(500))
        run.cancel()
        #expect(await run.value.stopped == .cancelled)
        // 强行停掉的进程退干净要一小会儿：两秒里没了就算停干净了；漏掉的会一直在
        var left = ""
        for _ in 0..<20 {
            left = await Self.find(marker)
            if left.isEmpty { break }
            try await Task.sleep(for: .milliseconds(100))
        }
        _ = await ProgramRun.run(URL(filePath: "/usr/bin/pkill"), ["-9", "-f", marker], environment: [:], in: URL(filePath: "/"), timeout: .seconds(5))
        #expect(left.isEmpty, "防：取消以后它起的进程留在后台：\(left)")
    }

    static func find(_ marker: String) async -> String {
        await ProgramRun.run(URL(filePath: "/usr/bin/pgrep"), ["-f", marker], environment: [:], in: URL(filePath: "/"), timeout: .seconds(5)).out
    }
}
