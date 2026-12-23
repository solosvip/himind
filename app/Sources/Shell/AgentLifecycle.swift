import Foundation
import Shared

/// 外框只在版本匹配后接推送。系统管理、网络是两个可替换的边界；检查不注册真的登录项。
@MainActor
final class AgentLifecycle {
    enum State: Equatable { case offline, legacy, build(String) }
    struct NotReady: Error, CustomStringConvertible {
        let description = "后台尚未就绪，请稍候或重新打开 himind"
    }

    private let expected: String
    private let attempts: Int
    private let retry: Duration
    private let probe: () async throws -> State
    private let start: () async throws -> Void
    private let restart: () async throws -> Void
    private var repaired = false

    init(expected: String = AppBuild.current, attempts: Int = 50, retry: Duration = .milliseconds(100),
         probe: @escaping () async throws -> State, start: @escaping () async throws -> Void,
         restart: @escaping () async throws -> Void) {
        self.expected = expected
        self.attempts = attempts
        self.retry = retry
        self.probe = probe
        self.start = start
        self.restart = restart
    }

    func ensureReady() async throws {
        let state = try await probe()
        if state == .build(expected) { repaired = false; return }
        if state == .offline {
            // 后台用户关不掉（待定 33）：连不上就登记一回。登记过、开着的 start 什么都不做（崩了系统几秒内自己拉起来，这里接着等）；
            // 被系统设置关了又打开、登记丢了的，这一下补回来
            try await start()
        } else if !repaired {
            try await restart()
            repaired = true  // 成功重启后仍不匹配才停止修复；尚未授权时允许下次重试。
        }
        for _ in 0..<attempts {
            try Task.checkCancellation()
            if try await probe() == .build(expected) { repaired = false; return }
            try await Task.sleep(for: retry)
        }
        throw NotReady()
    }
}
