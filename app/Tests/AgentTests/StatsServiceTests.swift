import Foundation
import Shared
import Testing
@testable import Agent

// 设置「统计」的「后台与备份」（统计页第 05 张）：后台这次开了多久、最近 30 天卡住了自己重启过几次。
// 插件、备份那两行照设置里「浏览器插件」「备份」两页要的，网页那边测。
@Suite struct StatsServiceTests {
    @Test("后台什么时候开起来的：照打开资料库的那一刻，后来再要统计也不变（防：每回要统计都当成刚开）")
    func startedAt() async throws {
        let clock = TestClock()
        let opened = clock.date
        let library = try Library(root: try StatsTests.root(), now: { clock.date }, timeZone: StatsTests.zone)
        clock.advance(hours: 76)
        #expect(try await library.stats().service.startedAt == opened)
    }

    @Test("最近 30 天自动重启几次：和柱子同一段，从 29 天前零点数起，压线的算、再早的不算；一次都没有是 0")
    func restarts() async throws {
        let root = try StatsTests.root()
        let library = try Library(root: root, now: { StatsTests.at("2026-12-02 10:00:00") }, timeZone: StatsTests.zone)
        #expect(try await library.stats().service.restarts == 0)
        let log = RestartLog(root: root)
        for time in ["2026-11-02 23:59:59", "2026-11-03 00:00:00", "2026-12-02 09:00:00"] {
            log.write(StallWatch.Stall(part: "资料库", seconds: 60), at: StatsTests.at(time)) { _ in false }
        }
        #expect(try await library.stats().service.restarts == 2)
    }
}
