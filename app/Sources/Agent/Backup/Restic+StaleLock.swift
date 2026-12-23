import Foundation

// 上次没退干净（电脑断电、后台被强行关掉）留下的旧锁：restic 见了什么都不肯做，退出码 11。
// 备份头一步碰上它的地方都走这里，不各写各的：漏了一处，那一步就当没成，后面跟着跳过（漏过列旧版本那处：备份成了，这一回却不比差异、不删、不清旧版本）
extension Restic {
    /// 和 run 一样跑；被锁着时只放掉已经没人用的，再来一次。真有别的程序在用的放不掉，照旧回 Code.locked。
    /// onlyReading 给换新 Mac 还原的那几步（列旧版本、列文件、取回来）：放不掉就不上锁地读这一次。放不掉的多半是旧 Mac 死在半路留下的，
    /// 不满 30 分钟、又是别的电脑的，restic 不敢放；还原不写备份，不能让它挡着。平时照旧上锁：取回来可能要几个小时，上着锁，另一台的「清旧版本」才会让着它
    func runPastStaleLock(_ arguments: [String], target: Target, password: String, in folder: URL? = nil, keep: Bool = false, quick limit: Double? = nil,
                          onlyReading: Bool = false, input: String? = nil, progress: (@Sendable (Line) -> Void)? = nil,
                          each: (@Sendable (String) -> Void)? = nil) async throws -> Finished {
        func once(_ extra: [String] = []) async throws -> Finished {
            try await run(arguments + extra, target: target, password: password, in: folder, keep: keep, quick: limit, input: input,
                          progress: progress, each: each)
        }
        let first = try await once()
        guard first.code == Code.locked else { return first }
        _ = try await run(["unlock"], target: target, password: password, quick: limit)
        let second = try await once()
        guard onlyReading, second.code == Code.locked else { return second }
        return try await once(["--no-lock"])
    }

    /// 打开看一眼：那里有没有备份、密码对不对（退出码 0 打得开、noRepository、wrongPassword）。
    /// 只读 config 一个文件、什么都不写，所以不加锁（--no-lock）：加了反而会被旧锁挡住，好好的备份当成打不开
    func peek(_ target: Target, password: String, quick limit: Double? = nil) async throws -> Finished {
        try await run(["cat", "config", "--no-lock"], target: target, password: password, quick: limit)
    }
}
