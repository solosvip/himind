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
        let left = await Self.left(marker)
        #expect(left.isEmpty, "防：取消以后它起的进程留在后台：\(left)")
    }

    /// 停掉以后还在的那几个的进程号，都没了是空的；看完把漏掉的收拾掉。marker 是它的命令行里独有的一段（睡好几天的 sleep，秒数是随机的）。
    /// 强行停掉的进程退干净要一小会儿：等到没了就算停干净了，漏掉的会一直在
    static func left(_ marker: String) async -> String {
        var left = await find(marker)
        for _ in Patience() {
            if left.isEmpty { return "" }
            try? await Task.sleep(for: .milliseconds(100))
            left = await find(marker)
        }
        _ = await ProgramRun.run(URL(filePath: "/usr/bin/pkill"), ["-9", "-f", marker], environment: [:], in: URL(filePath: "/"), timeout: .seconds(30))
        return left
    }

    /// 查的这一下没跑完不算没有了：机器忙时 pgrep 自己也会超时，那样漏掉的就蒙混过去了
    private static func find(_ marker: String) async -> String {
        let found = await ProgramRun.run(URL(filePath: "/usr/bin/pgrep"), ["-f", marker], environment: [:], in: URL(filePath: "/"), timeout: .seconds(30))
        return found.stopped == nil ? found.out : "pgrep 没跑完"
    }
}
