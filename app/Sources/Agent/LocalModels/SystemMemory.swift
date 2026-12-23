import Darwin
import Foundation

// 这台 Mac 现在的可用内存（本地模型统一管理第 03 张，内存统筹 MemoryGate 用）：空闲的，加上随时能腾出来的——
// 不常用的页（inactive）、预读进来还没用上的（speculative）。
// 程序标了「可清掉」的（purgeable）不另加：它们本来就在常用、不常用的页里，再加一遍会把不常用里的那部分算两回（这台 Mac 上约 0.5 GB）。
// 不算正在用的页（active）：系统「内存压力」把它也当成能压缩腾出来的，照它算会在已经开始压缩内存的时候还往里装模型；
// 也不照活动监视器「已使用内存」反推（总的减去程序、联动、被压缩的）：缓存的程序页都当成占着，64 GB 的 Mac 开着一堆程序时两个模型也只能排队。
// 2026-11-25 在这台 64 GB 的 Mac 上同一时刻量过两回：这里算 27 GB、34 GB，活动监视器反推 12 GB、20 GB，「内存压力」74%（47 GB）、86%（59 GB）。
// 读不出来时当成够用（不因为读不出来就让本地模型一直排着）。
enum SystemMemory {
    static func available() -> Int64 {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count) }
        }
        guard result == KERN_SUCCESS else { return .max }
        let pages = Int64(stats.free_count) + Int64(stats.inactive_count) + Int64(stats.speculative_count)
        return pages * Int64(getpagesize())
    }
}
