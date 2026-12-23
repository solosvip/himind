import Foundation

/// 几个本地模型共用的 uv、Python 一次只让一个装（视频转文字第 03 张）：两个模型一起点了「下载」，后到的等前一个把这两样装完，
/// 再看一眼（已经装好就跳过）接着装自己的库、下自己的模型。等着的时候点了暂停，马上不等了。
/// 删掉一个模型时也在这里排队：删共用的那两样之前，不会有别的模型正装到一半。
/// 共用的那两样算在谁头上会变（一个删了，另一个就算上它们）：changes 每回装好、删掉加一，各模型看它变了就重量一回占多少。
actor RuntimeTurns {
    private(set) var changes = 0
    private let turns = Turns()

    /// 轮到了才做 body；做完（或出错、被取消）让给下一个
    func run<T: Sendable>(_ body: @Sendable () async throws -> T) async throws -> T {
        try await turns.run(body)
    }

    /// 有模型装好了、删掉了
    func changed() {
        changes += 1
    }
}
