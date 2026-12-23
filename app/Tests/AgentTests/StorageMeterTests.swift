import Foundation
import Shared
import Testing
@testable import Agent

// 设置「资料库」的「已用空间」（第 1 段第 46 张）：大的资料库数一遍要几分钟，打开设置不用等——先给上回数的、后台重数，数完再要就是新的。
// 数的那一步换成先停住、放行才数完的（Gate），当成一个大的资料库；真的数法（和 du 一样）在 SettingsRoutesTests 的 storage 里。
@Suite struct StorageMeterTests {
    /// 数的时候停住，放行才数完；记下数了几回
    actor Gate {
        private(set) var calls = 0
        private var open = false
        private var waiting: [CheckedContinuation<Void, Never>] = []
        var bytes: Int64 = 100

        func count() async -> SettingsAPI.Storage {
            calls += 1
            let bytes = bytes
            if !open { await withCheckedContinuation { waiting.append($0) } }
            return SettingsAPI.Storage(parts: [.init(name: "items", bytes: bytes)])
        }

        func release() {
            open = true
            for one in waiting { one.resume() }
            waiting = []
        }

        func close(bytes: Int64) {
            open = false
            self.bytes = bytes
        }
    }

    @Test("大的资料库：头一回等不到就说正在数；数完再要是数好的、写着什么时候数的；30 秒内再要不重数；过了 30 秒先给上回的、后台重数；后台重开也先给记着的")
    func large() async throws {
        let clock = TestClock()
        let root = TestTemp.root.appending(path: "himind-storage-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let library = try Library(root: root, now: { clock.date })
        let gate = Gate()
        let meter = StorageMeter(library: library, wait: .milliseconds(100), count: { await gate.count() })

        let first = await meter.current()
        #expect(first.parts.isEmpty && first.measuredAt == nil && first.measuring, "防：打开设置要等几分钟数完才有回话：\(first)")
        let again = await meter.current(), calls = await gate.calls
        #expect(again.measuring && calls == 1, "数着的时候再要不另起一回")
        await gate.release()
        let counted = try await until(meter) { !$0.measuring }
        #expect(counted.parts == [.init(name: "items", bytes: 100)] && counted.measuredAt == clock.date)

        clock.advance(seconds: 20)
        let soon = await meter.current(), stillOnce = await gate.calls
        #expect(soon == counted && stillOnce == 1, "防：设置页数完一问又开始数，一直在数")

        await gate.close(bytes: 200)
        clock.advance(seconds: 15)
        let recounting = await meter.current()
        #expect(recounting.parts == counted.parts && recounting.measuredAt == counted.measuredAt && recounting.measuring, "先给上回的，写着正在重数：\(recounting)")
        await gate.release()
        let recounted = try await until(meter) { !$0.measuring }
        let twice = await gate.calls
        #expect(recounted.parts == [.init(name: "items", bytes: 200)] && recounted.measuredAt == clock.date && twice == 2)

        // 后台重开：先给记着的（核心库里），后台重数
        await gate.close(bytes: 300)
        clock.advance(seconds: 60)
        let reopened = StorageMeter(library: try Library(root: root, now: { clock.date }), wait: .milliseconds(100), count: { await gate.count() })
        let shown = await reopened.current()
        #expect(shown.parts == recounted.parts && shown.measuredAt == recounted.measuredAt && shown.measuring, "防：后台重开以后又要等几分钟：\(shown)")
        await gate.release()
        #expect(try await until(reopened) { !$0.measuring }.parts == [.init(name: "items", bytes: 300)])
    }

    @Test("小的资料库等一小会儿就数完：给的是刚数的；刚删掉一大块（invalidate）30 秒内再要也重数")
    func small() async throws {
        let clock = TestClock()
        let root = TestTemp.root.appending(path: "himind-storage-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let gate = Gate()
        await gate.release()
        let meter = StorageMeter(library: try Library(root: root, now: { clock.date }), count: { await gate.count() })
        let first = await meter.current()
        #expect(!first.measuring && first.parts == [.init(name: "items", bytes: 100)] && first.measuredAt == clock.date)

        await gate.close(bytes: 40)
        await gate.release()
        clock.advance(seconds: 5)
        await meter.invalidate()
        let after = await meter.current(), calls = await gate.calls
        #expect(!after.measuring && after.parts == [.init(name: "items", bytes: 40)] && calls == 2, "防：删掉已下好的以后「已用空间」不变小：\(after)")
    }

    /// 隔一会儿再要，等到条件成立
    func until(_ meter: StorageMeter, _ condition: (SettingsAPI.Storage) -> Bool) async throws -> SettingsAPI.Storage {
        for _ in Patience() {
            let now = await meter.current()
            if condition(now) { return now }
            try await Task.sleep(for: .milliseconds(50))
        }
        throw RawHTTP.Failure(description: "\(Patience.ranOut)数完")
    }
}
