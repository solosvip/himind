import Foundation

// 一回操作里同一种失败可能成千上万条（比如开后台补「要搜的字」时，一批收藏文件夹丢了、还没恢复完或外置盘没接上，待定第 84 张）：
// 前几条照常一条一行，之后的只数个数，做完打一行「还有 N 条一样」，免得开一次后台日志就涨几十 MB。
struct AgentLogBatch {
    /// 一回里照常一条一行记的条数
    static let shown = 5
    private let summary: (Int) -> String
    private let log: (String) -> Void
    private var count = 0

    /// summary：超出的那几条最后合成一行怎么写（给的是超出几条）；log：写到哪（检查里换成收起来）
    init(summary: @escaping (Int) -> String, log: @escaping (String) -> Void = AgentLog.write) {
        self.summary = summary
        self.log = log
    }

    mutating func write(_ message: String) {
        count += 1
        if count <= Self.shown { log(message) }
    }

    /// 做完叫一次：超过前几条的，合成一行
    func finish() {
        if count > Self.shown { log(summary(count - Self.shown)) }
    }
}
