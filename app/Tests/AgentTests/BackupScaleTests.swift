import Darwin
import Foundation
import Testing
@testable import Agent

// 备份、还原碰到大资料库时内存不跟着涨（第 1 段第 44 张工单；工具/跑Swift测试.py 跑 规模）。量的是整个测试进程占的内存，
// 所以要单独一个进程跑（--filter BackupScaleTests）：和列表、搜索的规模检查一起跑，它们造几十万条的内存会算进来（实测涨到近 700 MB）。
// ① 还原完逐个核对：一个假 restic 印一百万行文件清单，边读边比（RestoreCheck），内存涨不过 48 MB；
//    对照：同一份清单照旧写法整份留着，涨得超过这条线（证明量得出来，不是怎么写都过）。
// ② 恢复演练抽收藏：一百万条的核心库里抽 40 条，0.05 秒内（按编号直接找几行，不扫整个库）。
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["HIMIND_LIST_SCALE"] == "1", "量规模那台才跑：工具/跑Swift测试.py 跑 规模"))
struct BackupScaleTests {
    static let lines = 1_000_000
    static let limit: Int64 = 48 << 20

    /// 这个进程现在实际占的内存（活动监视器里的「内存」那一栏）
    static func footprint() -> Int64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let task = mach_task_self_
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(task, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return result == KERN_SUCCESS ? Int64(info.phys_footprint) : 0
    }

    /// 读的时候隔一阵量一回，记下最高的
    final class Peak: @unchecked Sendable {
        private let lock = NSLock()
        private var seen: Int64 = 0
        private var count = 0
        func tick() {
            lock.withLock {
                count += 1
                if count % 20_000 == 0 { seen = max(seen, BackupScaleTests.footprint()) }
            }
        }
        var highest: Int64 { lock.withLock { max(seen, BackupScaleTests.footprint()) } }
    }

    /// 假 restic：不管叫它做什么，都印 lines 行文件清单（资料库里都没有这些文件）
    static func fakeRestic() throws -> URL {
        let folder = try BackupTests.temporary("假restic")
        let program = folder.appending(path: "restic")
        try """
            #!/bin/sh
            yes '{"name":"1.webp","type":"file","path":"/收藏/X/@规模/2026-11-21 一条很长很长的虚构推文的文件夹/图片/1.webp","size":204800,"message_type":"node","struct_type":"node"}' | head -n \(lines)
            """.write(to: program, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: program.path)
        return program
    }

    @Test("还原核对：一百万行清单边读边比，内存涨不过 48 MB；整份留着的对照涨得过（防：又写回一次全读进来）")
    func restoreCheck() async throws {
        let restic = Restic(program: try Self.fakeRestic(), cache: try BackupTests.temporary("缓存"))
        let root = try BackupTests.temporary("资料库")
        let target = Restic.Target(repository: root.path)

        let before = Self.footprint()
        let check = RestoreCheck(root: root)
        let peak = Peak()
        let streamed = try await restic.run(["ls", "x"], target: target, password: "不用", each: { line in
            check.add(line)
            peak.tick()
        })
        let grew = peak.highest - before
        #expect(streamed.code == 0 && streamed.output.isEmpty)
        #expect(check.count == Self.lines && check.examples.count == RestoreCheck.examples, "\(check.count)")
        #expect(grew < Self.limit, "边读边比涨了 \(grew >> 20) MB")

        let baseline = Self.footprint()
        let kept = try await restic.run(["ls", "x"], target: target, password: "不用", keep: true)
        let held = Self.footprint() - baseline
        #expect(kept.output.count == Self.lines)
        #expect(held > Self.limit, "对照：整份留着只涨了 \(held >> 20) MB，量法抓不住")
        print("还原核对一百万行：边读边比涨 \(grew >> 20) MB，整份留着涨 \(held >> 20) MB")
    }

    @Test("演练抽收藏：一百万条里抽 40 条，0.05 秒内（防：扫整个库）")
    func sampler() throws {
        let (core, _) = try ItemSamplerTests.database(1_000_000)
        var random = SystemRandomNumberGenerator()
        var times: [Double] = []
        for _ in 0..<5 {
            let start = Date()
            let folders = try core.sampler.folders(count: 40, using: &random)
            times.append(Date().timeIntervalSince(start))
            #expect(folders.count == 40 && Set(folders).count == 40)
        }
        let median = times.sorted()[2]
        #expect(median < 0.05, "抽 40 条要 \(median) 秒")
        print("一百万条里抽 40 条：中位数 \(Int(median * 1000)) 毫秒")
    }
}
