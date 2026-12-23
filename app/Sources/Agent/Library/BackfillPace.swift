import Foundation

/// 慢慢下的速度（媒体下载第 02 张）。2026-11-21 用户定：同一网站每个隔 1～3 秒（随机），每下 1000 个歇 500～800 秒（随机），按网站分开算。
/// 慢慢下的队伍（Images/SlowDownloads）照它等，资料库照它估「约多久补完」。网页设置里说明速度的那句（web/src/settings/lib/backfillState.ts 的 SPEED_RULE）照这几个数写。
/// 检查换成假的随机数和不真等的 sleep。
struct BackfillPace: Sendable {
    var gap: ClosedRange<Double> = 1...3
    var restEvery = 1000
    var rest: ClosedRange<Double> = 500...800
    /// 过一会儿可能就好的（网连不上、那边忙）这个网站先歇多久、最多歇多久（每回翻倍）
    var backoff: ClosedRange<Double> = 60...1800
    /// 同一件过一会儿再试几回还不行，就记成没下成、接着下别的（防：一张图永远回 500，整个网站的补下载停在那里）
    var attempts = 3
    var random: @Sendable (ClosedRange<Double>) -> Double = { Double.random(in: $0) }
    var sleep: @Sendable (_ host: String, _ seconds: Double) async throws -> Void = { _, seconds in try await Task.sleep(for: .seconds(seconds)) }

    static let live = BackfillPace()

    /// 下一件平均要多久（隔的平均，加上下载本身约 1 秒）
    var perItem: Double { (gap.lowerBound + gap.upperBound) / 2 + 1 }
    var averageRest: Double { (rest.lowerBound + rest.upperBound) / 2 }

    /// 这么多件按这个速度补完约要几秒：每个网站各算各的，取最慢的那个（网站之间是同时下的）
    func estimate(_ hosts: [String: Int]) -> Int {
        let slowest = hosts.values.map { count -> Double in
            guard count > 0 else { return 0 }
            return Double(count) * perItem + Double((count - 1) / restEvery) * averageRest
        }.max() ?? 0
        return Int(slowest.rounded(.up))
    }
}
