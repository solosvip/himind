import Foundation

/// 后台问接口要向量，一时没问通歇到几点（待定第 303 张；多久再来照待定第 300 张定的）。收藏和知识库算的是同一个接口，一起歇。
/// 一时不通的（断了、嫌快了、服务出错）照接口说的、30 秒起一回比一回久；密钥、余额这种要用户改的停住写清原因，隔一会儿也自己再试。
/// 有人在搜的不看它：照问，问不通那一回按字找。
actor VectorRest {
    struct State: Sendable, Equatable {
        /// 一时不通，写着在等什么
        var held: String?
        /// 停住了，写着为什么
        var stopped: String?
        var until: Date
    }

    private static let delays: [TimeInterval] = [30, 60, 120, 300, 600]
    private var state: State?
    private var turn = 0

    /// 歇着的，到点了的是 nil
    func current(_ now: Date) -> State? { state.flatMap { $0.until > now ? $0 : nil } }

    func failed(_ failure: AIClient.Failure, _ now: Date) {
        turn += 1
        let refused = ComebackPace().refused, stuck = failure.temporary == nil
        let wait = stuck ? refused[min(turn, refused.count) - 1] : failure.rests(turn, Self.delays)
        state = State(held: failure.waits, stopped: stuck ? failure.plain : nil, until: now.addingTimeInterval(wait))
        AgentLog.write("问接口要向量没成，\(Int(wait)) 秒后再来：\(failure.message)")
    }

    /// 问通了、换了模型、改了密钥、点了「立即开始」
    func over() { (state, turn) = (nil, 0) }
}

/// 还在歇着，这一回不问
struct VectorResting: Error, CustomStringConvertible {
    let description = "向量模型的接口还没恢复，到点再来"
}
