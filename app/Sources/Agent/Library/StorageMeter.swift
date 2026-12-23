import Foundation
import Shared

// 设置「资料库」的「已用空间」：资料库各部分占多大（第 1 段第 46 张）。数一遍要把资料库里的文件挨个看一遍（Library.storage），
// 量过：50 万个文件约 18 秒（刚写过、热的），照这个比例百万条三五百万个文件约 2～3 分钟，冷的更慢。所以记住上回数的（核心库的设置里，后台重开也在）：
// 要的时候先重数、等一小会儿（wait）——小的资料库这点时间就数完了，照旧给刚数的；等不到就先给上回的，写着什么时候数的、正在重数，数完下回再要就是新的。
// 一回只数一遍；上回数完不到 fresh（30 秒）的不重数（设置页数着的时候隔两秒问一回，不然数完一问又开始数）；
// 一下子删掉一大块的地方（删掉已经下好的媒体）叫 invalidate，下回要时不管多久前数的都重数。
actor StorageMeter {
    private let library: Library
    private let count: @Sendable () async -> SettingsAPI.Storage
    private let fresh: TimeInterval
    private let wait: Duration
    private var last: SettingsAPI.Storage?
    private var loaded = false
    private var counting: Task<Void, Never>?
    private var stale = false

    /// count 是怎么数（检查里换成慢的、数了几回记下来的）；不写就是 Library.storage，在别的线程里数
    init(library: Library, fresh: TimeInterval = 30, wait: Duration = .milliseconds(1500), count: (@Sendable () async -> SettingsAPI.Storage)? = nil) {
        self.library = library
        self.fresh = fresh
        self.wait = wait
        self.count = count ?? { [library] in await Task.detached(priority: .utility) { library.storage() }.value }
    }

    /// 设置页要的：数完了的（等得到）或者上回数的；一回都没数过、又没等到时 parts 是空的、measuredAt 是 nil
    func current() async -> SettingsAPI.Storage {
        if !loaded {
            loaded = true
            last = await library.savedStorage()
        }
        let now = library.now()
        if counting == nil, stale || last?.measuredAt.map({ now.timeIntervalSince($0) >= fresh }) ?? true {
            stale = false
            counting = Task { await self.finished(await self.count()) }
        }
        let deadline = ContinuousClock.now + wait
        while counting != nil, ContinuousClock.now < deadline { try? await Task.sleep(for: .milliseconds(20)) }
        var shown = last ?? SettingsAPI.Storage(parts: [])
        shown.measuring = counting != nil
        return shown
    }

    /// 刚删掉一大块：下回要时重数（正在数的那一回可能是删之前数的，数完也再数一回）
    func invalidate() {
        stale = true
    }

    private func finished(_ counted: SettingsAPI.Storage) async {
        let stamped = SettingsAPI.Storage(parts: counted.parts, media: counted.media, semanticIndex: counted.semanticIndex, measuredAt: library.now())
        last = stamped
        counting = nil
        do { try await library.saveStorage(stamped) } catch { AgentLog.write("记下资料库各部分多大没成：\(error)") }
    }
}
