import Foundation

// 下本地模型时这一步每秒下多少（待定第 25 张）：设置页开着时每 0.6 秒问一回进度，每回记下这一步下了多少，照最近 30 秒里最早和最晚那两回算。
// 装 Python、装库量的是文件夹多大，5 秒内再问回上回量的（ModelSetup.size），所以至少隔 8 秒才算得出，免得刚量完一回就说每秒 0。
// 换了一步从头记（reset）。一点没涨也照实说每秒 0：用户分得出是慢还是停了。
struct SpeedMeter {
    static let window: Duration = .seconds(30)
    static let shortest: Duration = .seconds(8)

    private var samples: [(at: ContinuousClock.Instant, bytes: Int64)] = []

    /// 记下这一回下了多少，回每秒多少字节；记得还不够久是 nil
    mutating func add(_ bytes: Int64, at now: ContinuousClock.Instant = .now) -> Int64? {
        // 字节比上回少（换了下载源、清掉了半截）：从头记
        if let last = samples.last, bytes < last.bytes { samples.removeAll() }
        samples.append((now, bytes))
        samples.removeAll { now - $0.at > Self.window }
        guard let first = samples.first, now - first.at >= Self.shortest else { return nil }
        let seconds = Double((now - first.at).components.seconds) + Double((now - first.at).components.attoseconds) / 1e18
        return Int64(Double(bytes - first.bytes) / seconds)
    }

    mutating func reset() {
        samples.removeAll()
    }
}
