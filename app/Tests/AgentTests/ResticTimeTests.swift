import Foundation
import Testing
@testable import Agent

// 一份备份是什么时候的（Restic.time）：要读得对，还要读得快。
@Suite struct ResticTimeTests {
    @Test("restic 写的几种样子都读得对：九位小数、一位小数、没有小数，各个时区", arguments: [
        ("2026-11-19T22:12:00.123456789+08:00", 1_795_097_520.123), ("2026-11-19T22:12:00.999999999Z", 1_795_126_320.999),
        ("2026-11-19T22:12:00.1-03:30", 1_795_138_920.1), ("2026-11-19T22:12:00Z", 1_795_126_320), ("2024-02-29T23:59:59.000000001+08:00", 1_709_222_399),
    ])
    func reads(text: String, seconds: Double) {
        #expect(Restic.time(text) == Date(timeIntervalSince1970: seconds))
    }

    @Test("读不出来的是空的", arguments: ["", "乱写", "2026-11-19", "2026-11-19T22:12:00", "2026-13-19T22:12:00Z"])
    func refuses(text: String) { #expect(Restic.time(text) == nil) }

    // 防：每读一回新造一个读时间的工具（0.3 毫秒），一回删掉几万个文件时，比差异、从备份删除光读时间就要十几秒
    @Test("读一万回不到一秒") func fast() {
        let start = Self.used()
        for _ in 0..<10_000 { _ = Restic.time("2026-11-19T22:12:00.123456789+08:00") }
        #expect(Self.used() - start < 1)
    }

    /// 这条线程自己用了多少秒处理器：旁边再挤，数也不变
    private static func used() -> Double {
        var now = timespec()
        clock_gettime(CLOCK_THREAD_CPUTIME_ID, &now)
        return Double(now.tv_sec) + Double(now.tv_nsec) / 1e9
    }
}
