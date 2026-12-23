import Foundation

// 装 Python、装库、下模型、下 uv 时下载源太慢就换（待定第 137、158 张）：原来只有一阵子一点没涨（卡住，待定第 20 张）才换下一个源，
// 一直在涨、只是很慢就一直等着。2026-12-14 真下本地决策模型时，国内镜像只有 17～70 KB/秒、同一刻官方源 1.7 MB/秒，等了二十分钟。
// 现在每个源先看开头那一阵：太慢先放下、换下一个；哪个都没成而有太慢的，回头接着用其中最快的那个、这回不嫌慢——
// 官方源在国内常常更慢甚至连不上，只换不回头会落在更慢的那个上。
extension RuntimeSources {
    /// 开头 within 这么久平均每秒长不到 below 字节就算太慢。量的和设置页上写的速度是同一个：往里下的那几个文件夹长了多少
    struct Slow: Sendable {
        var below: Int64
        var within: Duration

        /// 200 KB/秒：Python 解开后约 80 MB，这么慢也就六七分钟；遇到过的慢镜像远低于它
        static let live = Slow(below: 200_000, within: .seconds(30))

        /// 开头 took 这么久长了 grown 字节：平均太慢说多慢，够快是 nil
        func judge(_ grown: Int64, over took: Duration) -> ModelRuntime.TooSlow? {
            let speed = Int64(Double(grown) / (Double(took.components.seconds) + Double(took.components.attoseconds) / 1e18))
            return speed < below ? ModelRuntime.TooSlow(speed: speed, slow: self) : nil
        }
    }
}

extension ModelRuntime.Stall {
    /// 这一回也看开头快不快
    func cutting(_ slow: RuntimeSources.Slow) -> Self {
        var copy = self
        copy.slow = slow
        return copy
    }
}

extension ModelRuntime {
    /// 开头太慢被停掉：不算没成，fastestThatWorks 先放下它、都不行时回头用最快的。speed 是每秒多少字节
    struct TooSlow: Error, CustomStringConvertible {
        let speed: Int64
        let slow: RuntimeSources.Slow

        var description: String {
            "开头 \(slow.within.components.seconds) 秒平均每秒 \(speed / 1000) KB，不到 \(slow.below / 1000) KB"
        }
    }

    /// 装 Python、装库：照下面那个换源，看快慢的那几回盯着的 stall 带上 slow，回头那一回只看卡没卡住
    static func fastestThatWorks(_ tries: [@Sendable (Stall) async throws -> Void], stall: Stall, slow: RuntimeSources.Slow,
                                 what: String, owner: String) async throws {
        try await fastestThatWorks(tries.map { attempt in { judging in try await attempt(judging.map(stall.cutting) ?? stall) } },
                                   slow: slow, what: what, owner: owner)
    }

    /// 一个一个试，开头太慢的先放下、换下一个；一个都没成而有太慢的，回头接着用最快的那个（一样快取前面的），这回不嫌慢。
    /// 每一回收到的 judging 是这一回看不看快慢：先试的那几回是 slow，回头那一回是 nil。都不行时说最后一回的原因
    static func fastestThatWorks(_ tries: [@Sendable (RuntimeSources.Slow?) async throws -> Void], slow: RuntimeSources.Slow,
                                 what: String, owner: String) async throws {
        var slowOnes: [(index: Int, speed: Int64)] = []
        var last: Error?
        for (index, attempt) in tries.enumerated() {
            do { return try await attempt(slow) } catch is CancellationError { throw CancellationError() } catch {
                if let tooSlow = error as? TooSlow { slowOnes.append((index, tooSlow.speed)) } else { last = error }
                AgentLog.write("\(owner)：没能\(what)，换下一个下载源：\(error)")
            }
        }
        if let fastest = slowOnes.max(by: { $0.speed < $1.speed }) {
            AgentLog.write("\(owner)：\(what)哪个下载源都慢，回头接着用第 \(fastest.index + 1) 个（最快，每秒约 \(fastest.speed / 1000) KB）")
            do { return try await tries[fastest.index](nil) } catch is CancellationError { throw CancellationError() } catch { last = error }
        }
        throw Failure(description: "未能\(what)（已尝试全部 \(tries.count) 个下载源）：\(last.map { "\($0)" } ?? "")")
    }

    /// 下文件（下模型、下 uv）的这一回：给了 slow 的，开头 within 这么久 folder 平均长得太慢就停掉、当太慢（待定第 158 张）。
    /// 停掉就是取消这件活：FileDownload 的 .part 留着，下一个源接着往下下（下完照 sha256 核对，不对的从头下）。
    /// 一点不给的（连上了、一直不回话）也这样，不再等满一分钟、重试六回才换
    static func watchingSpeed(of folder: URL, _ slow: RuntimeSources.Slow?, _ work: @escaping @Sendable () async throws -> Void) async throws {
        guard let slow else { return try await work() }
        let start = FileDownload.bytes(in: folder)
        try await withThrowingTaskGroup(of: Bool.self) { group in
            group.addTask {
                try await work()
                return true
            }
            group.addTask {
                try await Task.sleep(for: slow.within)
                if let tooSlow = slow.judge(FileDownload.bytes(in: folder) - start, over: slow.within) { throw tooSlow }
                return false
            }
            while let done = try await group.next(), !done {}
            group.cancelAll()
        }
    }
}
