import Foundation

// 公众号原版里的视频按块记着（公众号这条线第 24 张）：窗口里的播放器（WebKit）读视频是一小段一小段地要——
// 开头的目录一次 8 个字节，放的时候一帧几百字节；一段两分钟的视频，放之前要一百三十回，放完一千六七百回（2026-12-16 量过）。
// 每回都去微信取，一回 0.02 秒起：点了要等 4 秒多才放，拖一下又要等将近 2 秒；网慢时更久（用户说等了 6–10 秒）。
// 所以向微信一次要一整块，记在内存里，播放器要的小段从块里切给它（同样量过：点了到放 0.46 秒，拖一下 0.16 秒）。
// 只留最近用过的几块：放长视频时内存不一直涨，往回拖到放掉的那块就再取一回。
struct VideoBlocks<Key: Hashable & Sendable>: Sendable {
    /// 第几段视频的第几块（从 0 数）
    struct Slot: Hashable, Sendable {
        let key: Key
        let index: Int
    }

    /// 一块多少字节、最多留几块
    let size: Int
    let kept: Int

    private var tasks: [Slot: Task<Data, Error>] = [:]
    /// 最近用过的排在后面
    private var recent: [Slot] = []

    init(size: Int, kept: Int) {
        self.size = size
        self.kept = max(1, kept)
    }

    /// 这一块正在取的、取好了的；都没有就照 start 开一个去取。用过的挪到最后，多出来的放掉最早用的那块
    mutating func task(_ slot: Slot, start: () -> Task<Data, Error>) -> Task<Data, Error> {
        let task = tasks[slot] ?? start()
        tasks[slot] = task
        recent.removeAll { $0 == slot }
        recent.append(slot)
        while recent.count > kept { tasks[recent.removeFirst()] = nil }
        return task
    }

    /// 取失败的这块不留，下回重取（已经换上新的一回就不动）
    mutating func drop(_ slot: Slot, _ failed: Task<Data, Error>) {
        guard tasks[slot] == failed else { return }
        tasks[slot] = nil
        recent.removeAll { $0 == slot }
    }

    /// 这一块记着没有（正在取的也算）
    func has(_ slot: Slot) -> Bool { tasks[slot] != nil }

    /// 第 index 块里落在 [start, end] 的那一截；end 过了块尾切到块尾，start 不在这块里是空的
    func cut(_ block: Data, index: Int, from start: Int, to end: Int) -> Data {
        let offset = start - index * size
        guard offset >= 0, offset < block.count, end >= start else { return Data() }
        let upto = min(end - index * size, block.count - 1)
        return Data(block.dropFirst(offset).prefix(upto - offset + 1))
    }
}
