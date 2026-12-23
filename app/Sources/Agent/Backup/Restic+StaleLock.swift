import Foundation

// 上次没退干净（电脑断电、后台被强行关掉）留下的旧锁：restic 见了什么都不肯做，退出码 11。
// 备份头一步碰上它的地方都走这里，不各写各的：漏了一处，那一步就当没成，后面跟着跳过（漏过列旧版本那处：备份成了，这一回却不比差异、不删、不清旧版本）
extension Restic {
    /// 和 run 一样跑；被锁着时只放掉已经没人用的，再来一次。真有别的程序在用的放不掉，照旧回 Code.locked
    func runPastStaleLock(_ arguments: [String], target: Target, password: String, in folder: URL? = nil, keep: Bool = false,
                          input: String? = nil, progress: (@Sendable (Line) -> Void)? = nil) async throws -> Finished {
        let first = try await run(arguments, target: target, password: password, in: folder, keep: keep, input: input, progress: progress)
        guard first.code == Code.locked else { return first }
        _ = try await run(["unlock"], target: target, password: password)
        return try await run(arguments, target: target, password: password, in: folder, keep: keep, input: input, progress: progress)
    }

    /// 打开看一眼：那里有没有备份、密码对不对（退出码 0 打得开、noRepository、wrongPassword）。
    /// 只读 config 一个文件、什么都不写，所以不加锁（--no-lock）：加了反而会被旧锁挡住，好好的备份当成打不开
    func peek(_ target: Target, password: String, quick limit: Double? = nil) async throws -> Finished {
        try await run(["cat", "config", "--no-lock"], target: target, password: password, quick: limit)
    }
}
