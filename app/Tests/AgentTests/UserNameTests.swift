// 只在 Linux 上跑检查时有用，Mac 上这个文件是空的（见 Agent 的 OnLinux.swift 里的 NSUserName）
#if os(Linux)
import Foundation
import Testing
@testable import Agent

@Suite struct UserNameTests {
    @Test("十几条线程一起取用户名，取到的都是自己（防：Linux 上系统的取法偶尔取出别人的，问本机 AI 那条对不上）")
    func together() {
        // 系统的取法约几千次错一次：取够三万多次才几乎每回都撞得上
        let threads = 16, each = 2000
        let group = DispatchGroup(), seen = Seen()
        for _ in 0..<threads {
            group.enter()
            Thread.detachNewThread {
                seen.add(Set((0..<each).map { _ in NSUserName() }))
                group.leave()
            }
        }
        group.wait()
        #expect(seen.names.count == 1 && seen.names != [""], "取出了 \(seen.names.count) 种：\(seen.names.sorted().prefix(5))")
    }

    private final class Seen: @unchecked Sendable {
        private let lock = NSLock()
        private var all: Set<String> = []
        var names: Set<String> { lock.withLock { all } }
        func add(_ some: Set<String>) { lock.withLock { all.formUnion(some) } }
    }
}
#endif
