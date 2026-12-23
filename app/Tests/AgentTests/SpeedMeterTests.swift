import Foundation
import Testing
@testable import Agent

// 下本地模型时这一步每秒下多少（待定第 25 张）：设置页照它写速度、估剩余多久，用户分得出是慢还是停了
@Suite struct SpeedMeterTests {
    private let start = ContinuousClock.now

    @Test("刚开始量不出（不足 8 秒）；之后照最近 30 秒算：每秒 60 KB 就是 60 KB（防：装 Python 那步看着像卡在 1%）") func speed() {
        var meter = SpeedMeter()
        #expect(meter.add(0, at: start) == nil)
        #expect(meter.add(300_000, at: start + .seconds(5)) == nil, "5 秒内文件夹大小是上回量的，这时不算")
        #expect(meter.add(600_000, at: start + .seconds(10)) == 60_000)
        // 40 秒以后：30 秒以前的那几回不算了，照最近这段算（后来每秒 10 KB）
        for second in stride(from: 15, through: 40, by: 5) { _ = meter.add(600_000 + Int64(second - 10) * 10_000, at: start + .seconds(second)) }
        // 第 45 秒照每秒 10 KB 是 950 KB；最近 30 秒最早那回是第 15 秒的 650 KB：(950 - 650) / 30 = 10 KB
        #expect(meter.add(950_000, at: start + .seconds(45)) == 10_000)
    }

    @Test("一点没涨照实说每秒 0；字节变少（换了下载源从头下）、reset 以后从头量") func stalledAndRestart() {
        var meter = SpeedMeter()
        _ = meter.add(1_000, at: start)
        #expect(meter.add(1_000, at: start + .seconds(10)) == 0)
        #expect(meter.add(10, at: start + .seconds(11)) == nil, "少了：从头记")
        meter.reset()
        #expect(meter.add(10, at: start + .seconds(12)) == nil)
    }
}
