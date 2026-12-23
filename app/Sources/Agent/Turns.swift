import Foundation

/// 一次只让一个做，后来的照先后排队；排着的时候被取消就不排了（马上抛 CancellationError）。
/// 本地模型共用的 uv、Python（RuntimeTurns）、同一个本机 AI 工具同时只跑一件事（LocalAsk）、交给本地模型服务的每一回（ModelService）都用它。
/// 排队可以分档（docs/adr/0018）：rank 小的先轮，同一档先来先轮；不分档的都在 0 档，就是先来先轮。
actor Turns {
    private struct Waiting {
        let id: UUID
        let rank: Int
        /// 第几个来排的
        let number: Int
        let turn: CheckedContinuation<Void, Error>
    }

    private var busy = false
    private var waiting: [Waiting] = []
    private var arrivals = 0

    /// 排着的有几个（检查看排上了没有）
    var queued: Int { waiting.count }

    /// 轮到了才做 body；做完（或出错、被取消）让给下一个
    func run<T: Sendable>(rank: Int = 0, _ body: @Sendable () async throws -> T) async throws -> T {
        try await take(rank: rank)
        defer { give() }
        return try await body()
    }

    /// 排到了才回，回了以后一定要 give（中途要先让出来、过会儿再排的用它，不然用 run）；
    /// 排着时被取消抛 CancellationError，被 drop 抛 drop 给的错，都不占这一轮
    func take(rank: Int = 0) async throws {
        guard busy else {
            busy = true
            return
        }
        let id = UUID()
        arrivals += 1
        let number = arrivals
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (turn: CheckedContinuation<Void, Error>) in
                // 排上之前就被取消了（取消那头先跑了一趟、没找着它）：不排了
                if Task.isCancelled { return turn.resume(throwing: CancellationError()) }
                waiting.append(Waiting(id: id, rank: rank, number: number, turn: turn))
            }
        } onCancel: {
            Task { await self.leave(id) }
        }
    }

    /// 做完了：轮到排着的里头最先的那个（档小的先，同一档先来的先）
    func give() {
        guard let next = waiting.indices.min(by: { (waiting[$0].rank, waiting[$0].number) < (waiting[$1].rank, waiting[$1].number) }) else {
            return busy = false
        }
        waiting.remove(at: next).turn.resume()
    }

    /// 排着的一起作罢，各自抛 error（正在做的那个不管，它做完照常 give）
    func drop(_ error: Error) {
        let all = waiting
        waiting = []
        for one in all { one.turn.resume(throwing: error) }
    }

    private func leave(_ id: UUID) {
        guard let index = waiting.firstIndex(where: { $0.id == id }) else { return }
        waiting.remove(at: index).turn.resume(throwing: CancellationError())
    }
}
