import Foundation
import Synchronization

// 和本机 AI 工具开着说（助手第 02 张）：程序一直跑着，说一句交一句，答完了等下一句。每句新起一个程序要多等两三秒，读过的又读一遍。
// 各家怎么交、怎么听是一个 LocalTalkWire（ClaudePrint.Wire、AgyAcp.Wire）；这里管一句答完没有、卡住了停、闲久了关、半路取消。
// 停、出错、它自己退了，这一段就关了，程序整棵停掉，这一回的文件夹删掉。

/// 各家怎么说：交一句、听一行
protocol LocalTalkWire: Sendable {
    /// 参数（不含程序本身；要套沙箱的由 LocalAsk 套）
    var arguments: [String] { get }
    var environment: [String: String] { get }
    var feed: ProgramRun.Feed { get }
    func ask(_ text: String, heard: @escaping AIClient.Heard)
    func hear(_ line: String) -> LocalTalkHeard
    /// 没答完它自己退了，怎么说
    func gone(_ output: ProgramRun.Output) -> AIClient.Failure
}

enum LocalTalkHeard: Sendable {
    case nothing
    case progress
    /// 这一句答完了；open 是还能接着说
    case answered(Result<String, AIClient.Failure>, open: Bool)
}

final class LocalTalk: AITalk {
    struct Limits: Sendable {
        /// 一句话多久没开始答、答着答着多久没新字就停（和问一句的一样，LocalAsk.Limits）
        var first: Duration = .seconds(20 * 60), quiet: Duration = .seconds(5 * 60)
        /// 闲多久就关：程序开着占两三百 MB
        var idle: Duration = .seconds(10 * 60)
        /// 隔多久看一回上面这几样
        var look: Duration = .seconds(1)
    }

    private struct State {
        var answer: CheckedContinuation<Result<String, AIClient.Failure>, Never>?
        /// 这一句问出去、上一回有新字、上一句答完，最近的那一刻
        var moved = ContinuousClock.now
        /// 这一句出过字
        var began = false
        var closed = false
        var running: Task<Void, Never>?
        var watching: Task<Void, Never>?
    }

    private let name: String
    private let wire: any LocalTalkWire
    private let limits: Limits
    private let state = Mutex(State())

    init(_ name: String, _ wire: any LocalTalkWire, limits: Limits) {
        (self.name, self.wire, self.limits) = (name, wire, limits)
    }

    /// 把程序跑起来。run 跑到它退了才回（听到一行叫一回），done 收拾这一回的文件夹
    func start(_ run: @escaping @Sendable (@escaping @Sendable (String) -> ProgramRun.LineVerdict) async -> ProgramRun.Output,
               done: @escaping @Sendable () -> Void) {
        let running = Task { [self] in
            let output = await run { [self] line in hear(line) }
            done()
            finish(.failure(wire.gone(output)), open: false)
        }
        let watching = Task { [weak self, limits] in
            while !Task.isCancelled, let self, self.isOpen {
                self.look()
                try? await Task.sleep(for: limits.look)
            }
        }
        state.withLock { ($0.running, $0.watching) = (running, watching) }
    }

    var isOpen: Bool { state.withLock { !$0.closed } }

    func say(_ text: String, heard: @escaping AIClient.Heard) async -> Result<String, AIClient.Failure> {
        await withTaskCancellationHandler {
            await withCheckedContinuation { answer in
                let taken = state.withLock { state in
                    guard !state.closed, state.answer == nil else { return false }
                    (state.answer, state.moved, state.began) = (answer, .now, false)
                    return true
                }
                guard taken else { return answer.resume(returning: .failure(.init(message: "\(name) 的会话已结束", reach: .unsure))) }
                // 说之前就取消了的，取消那头先跑了一趟、没找着这一句
                guard !Task.isCancelled else { return finish(.failure(Self.cancelled), open: false) }
                wire.ask(text, heard: heard)
            }
        } onCancel: {
            finish(.failure(Self.cancelled), open: false)
        }
    }

    func close() async {
        finish(.failure(Self.cancelled), open: false)
        await state.withLock(\.running)?.value
    }

    static let cancelled = AIClient.Failure(message: "已取消")

    private func hear(_ line: String) -> ProgramRun.LineVerdict {
        switch wire.hear(line) {
        case .nothing: return .nothing
        case .progress:
            state.withLock { ($0.moved, $0.began) = (.now, true) }
            return .progress
        case .answered(let result, let open):
            finish(result, open: open)
            return open ? .progress : .enough
        }
    }

    /// 这一句答完了（没有等着的就只记下关没关）；关了的把程序停掉
    private func finish(_ result: Result<String, AIClient.Failure>, open: Bool) {
        let (answer, stopping) = state.withLock { state in
            let stopping = open || state.closed ? nil : state
            defer { (state.answer, state.moved, state.closed) = (nil, .now, state.closed || !open) }
            return (state.answer, stopping)
        }
        if let stopping {
            wire.feed.close()
            stopping.running?.cancel()
            stopping.watching?.cancel()
        }
        answer?.resume(returning: result)
    }

    /// 卡住了、闲久了
    private func look() {
        let (waiting, began, still) = state.withLock { ($0.answer != nil, $0.began, ContinuousClock.now - $0.moved) }
        guard waiting else {
            if still >= limits.idle { finish(.failure(Self.cancelled), open: false) }
            return
        }
        let most = began ? limits.quiet : limits.first
        guard still >= most else { return }
        finish(.failure(.init(message: "\(name) 响应超时：\(LocalAsk.span(most))内\(began ? "没有新的回复" : "未开始回复")，已停止", reach: .unsure)), open: false)
    }
}
