import Foundation
import Synchronization

/// 正在下的哔哩哔哩视频下到几成（哔哩哔哩这条线第 07 张）：详情里没下完的写「正在下载 34%」，多集的写在那一行上。
/// 只记在内存里，下完、没下成就没有了；还不知道一共多大时也没有，只写「正在下载」。
final class BiliProgress: Sendable {
    /// 隔这么久、数也变了才告诉窗口一回：一个视频报几百回，一回一回说窗口会一直在重取
    static let pause: Duration = .seconds(1)

    private struct One {
        var percent: Int
        var told: ContinuousClock.Instant
    }
    private let current = Mutex<[BiliPart: One]>([:])

    /// 百分之几；没在下、还不知道的是 nil
    subscript(part: BiliPart) -> Int? { current.withLock { $0[part]?.percent } }

    /// 记下到几成（0～1）；回要不要告诉窗口
    func hear(_ share: Double, of part: BiliPart, at now: ContinuousClock.Instant = .now) -> Bool {
        let percent = min(99, max(0, Int(share * 100)))
        return current.withLock { all in
            guard var one = all[part] else {
                all[part] = One(percent: percent, told: now)
                return true
            }
            guard one.percent != percent else { return false }
            one.percent = percent
            let tell = now - one.told >= Self.pause
            if tell { one.told = now }
            all[part] = one
            return tell
        }
    }

    func finish(_ part: BiliPart) { current.withLock { _ = $0.removeValue(forKey: part) } }
}

/// 画面、声音是先后两个文件，各报各的 0～1：并成一条往上走的。画面大得多，算九成
final class BiliShares: Sendable {
    private struct State {
        var before = 0.0
        var last = 0.0
    }
    private let state = Mutex(State())
    private static let picture = 0.9

    /// 下载工具报的：又从头报起就是换成了下一个文件
    func next(_ share: Double) -> Double {
        state.withLock { state in
            if share < state.last { state.before = Self.picture }
            state.last = share
            return state.before == 0 ? share * Self.picture : state.before + share * (1 - Self.picture)
        }
    }

    static func picture(_ share: Double) -> Double { share * picture }
    static func sound(_ share: Double) -> Double { picture + share * (1 - picture) }
}
