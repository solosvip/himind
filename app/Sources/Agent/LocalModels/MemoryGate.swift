import Foundation
import Shared

// 内存统筹（docs/adr/0012，本地模型统一管理第 03 张）：一个本地模型要把模型装进内存前（ModelService 起服务前）先问这里——
//   装了它还剩 reserve（2 GB）以上可用内存：放行，和正在跑的一起跑；
//   不够：先卸掉闲着（这会儿没活在做、只是还没到 10 分钟）的别的模型，再看一回；
//   还不够：排队，先来先轮。装着的那个手上这件活一做完（有人排着时不等 10 分钟闲置）就卸掉，轮到排着的；
//   别的模型一个都没装着：照样放行（不然永远轮不到；内存只能由系统自己挤）。
// 刚放行一分钟内的别的模型可能还在往内存里装（系统报的可用内存还没降下来）：照它约占的先从可用内存里扣掉，
// 不然后台重开、两边排着的活同时接着做时，会以为装得下两个。
// 「一件活」由用它的那一层说（ModelService.session）：转文字是一整个视频，算语义索引是一条收藏——不在一件活的中间被卸掉。
// 谁在等谁：排着的看 waiting、听 watch（详情里写「排着：等语义搜索做完」）；点了还没开始的看 wouldWait（提示条）。
// 按意思搜让路（第 04 张）：搜索要装向量模型、内存不够时不排队（makeRoom）——先卸闲着的，还不够就叫手上有活的那个马上停下让路
// （preempt：转文字停在交给它的那一段上，那一段要重做，重交时照常 admit 排队）。叫谁让了路，搜完向量模型留 hold（一分钟）：这一分钟里又搜了
// 照常搜，让路的接着等（不在两回搜索中间装回来又被赶走）；一分钟里没再搜就卸掉，轮到让路的接着做。没叫谁让路的不留（别的模型要内存时，
// 它闲着就照常先卸）。没人排着时照旧闲 10 分钟再卸（ModelService）。
// 规格说让路的「回到队伍最前面」：现在只有两个本地模型，它重交时队里没有别人，排哪都一样；以后多了模型、队里可能有别人时，
// admit 要给重交的一个排队头的口子（本地模型统一管理第 04 张工单里记着）。
actor MemoryGate {
    typealias Key = LocalModelAPI.Key

    /// 一个本地模型：干活时叫什么（「转写」，提示和状态里用）、约占多少内存、怎么把它卸掉——
    /// unload 停掉服务（停完它会来说 unloaded），回 false 是刚好又来了一件活、没停（这一件做完再说）
    struct Member: Sendable {
        var work: String
        var need: Int64
        var unload: @Sendable () async -> Bool
        /// 马上停下让路（手上有活也停）：停完不用再来说 unloaded，这里已经记成没装着了
        var preempt: @Sendable () async -> Void = {}
        /// 按意思搜时叫什么（「搜索」：让路的那个详情里写「让搜索先用」）；不会让别的让路的是 nil
        var urgentWork: String? = nil
    }

    private struct Waiter {
        let id: UUID
        let key: Key
        let wake: CheckedContinuation<Void, Never>
    }

    /// 可用内存从哪来：这台 Mac 现在的（装着的模型已经占着），或者假装的（检查版本机真跑看排队用，--memory：装着的模型照各自约占的从里面减掉）
    enum Reading: Sendable {
        case system(@Sendable () -> Int64)
        case pretend(Int64)
    }

    private let reading: Reading
    private let reserve: Int64
    private var members: [Key: Member] = [:]
    /// 模型在内存里的（放行了还没卸掉，包括正在加载的）
    private var loaded: Set<Key> = []
    /// 什么时候放行的（刚放行的还在加载，系统报的可用内存里还没算上它）
    private var loadedAt: [Key: ContinuousClock.Instant] = [:]
    static let settling: Duration = .seconds(60)
    /// 手上有活的（在一件活里）
    private var busy: Set<Key> = []
    /// 排着的，先来先轮
    private var queue: [Waiter] = []
    private var waits: [Key: String] = [:]
    /// 叫谁让了路的：留满之前不卸（别的排着也不卸），见 makeRoom。记着最近一回留的是第几回、留满了没有：
    /// 到点时对得上才算留满（后来又留过的等后来那回）；正在算按意思搜那一句的（头一回要装模型，可能比留的还久）一直留着，见 held
    private var holds: [Key: Hold] = [:]
    private struct Hold {
        var number: Int
        var over = false
    }
    private var holdsMade = 0
    private var searching: [Key: Int] = [:]
    private let timer: HoldTimer
    /// 听 key 在等谁的：每个一条按先后送的队（一个一个送、不乱序：不然「等建索引」晚到、盖掉「不用等了」，在转了还写排着）
    private var watchers: [Key: [AsyncStream<String?>.Continuation]] = [:]

    /// 叫谁让了路以后，搜完留多久
    static let searchHold: Duration = .seconds(60)

    /// reading：可用内存从哪来（字节，检查里是假的）；reserve：装了以后至少还要剩多少；hold：搜完留多久怎么数（检查里短的，或者手动拨的）
    init(_ reading: Reading = .system(SystemMemory.available), reserve: Int64 = 2_000_000_000, hold: HoldTimer = .after(searchHold)) {
        self.reading = reading
        self.reserve = reserve
        self.timer = hold
    }

    /// 不用了（后台退出、检查里一个后台用完）：听着的那几条队收尾，送信的任务跟着结束
    deinit {
        for sends in watchers.values { for send in sends { send.finish() } }
    }

    func join(_ key: Key, _ member: Member) {
        members[key] = member
    }

    /// 要把 key 的模型装进内存：能装马上回；不能装先卸闲着的，还不能就排着，轮到了才回。排着时被取消（停服务、后台退出）马上回
    func admit(_ key: Key) async {
        if loaded.contains(key) { return }
        if queue.isEmpty, !fits(key) { await unloadIdle(except: key) }
        if queue.isEmpty, fits(key) { return load(key) }
        let id = UUID()
        await withTaskCancellationHandler {
            await withCheckedContinuation { wake in
                queue.append(Waiter(id: id, key: key, wake: wake))
                updateWaiting(key)
            }
        } onCancel: {
            Task { await self.cancel(id) }
        }
    }

    /// 卸掉了（服务停了）：轮到排着的。手上有没有活照 working 记的，不在这里改（一件活中间换服务、重起也还算在干活）
    func unloaded(_ key: Key) async {
        loaded.remove(key)
        loadedAt[key] = nil
        await next()
    }

    /// 一件活开始（on）、做完了：做完时有人排着，马上卸掉它（叫谁让了路的留到 hold 满）
    func working(_ key: Key, _ on: Bool) async {
        if on { busy.insert(key); return }
        busy.remove(key)
        if loaded.contains(key), !queue.isEmpty, !held(key), let member = members[key] { _ = await member.unload() }
    }

    /// 按意思搜要用 key 的模型：马上给它腾地方，不排队。装得下直接放行；装不下先卸闲着的，还不够叫手上有活的马上停下让路。
    /// 回让路的那几个干活时叫什么（「转写」，网页照它弹提示条）；不用谁让路是空的。叫谁让了路才从这时起留 hold，搜完（searched）再从头算；
    /// 留着时又搜了也从头算
    func makeRoom(_ key: Key) async -> [String] {
        if holds[key] != nil { keep(key) }
        if loaded.contains(key) { return [] }
        if !fits(key) { await unloadIdle(except: key) }
        if loaded.contains(key) { return [] }
        let paused = fits(key) ? [] : loaded.intersection(busy).subtracting([key]).sorted { $0.rawValue < $1.rawValue }
        // 先记好谁装着再叫它停：停的时候它那边重交那一段、又来问能不能装，这时已经轮不到它
        for other in paused {
            loaded.remove(other)
            loadedAt[other] = nil
        }
        load(key)
        // 叫它停之前就留着：它停下以后马上来重交那一段，得排着等
        if !paused.isEmpty { keep(key) }
        for other in paused { await members[other]?.preempt() }
        await next()
        return paused.compactMap { members[$0]?.work }
    }

    /// 按意思搜开始算那一句：算完（searched）之前一直留着
    func search(_ key: Key) {
        searching[key, default: 0] += 1
    }

    /// 按意思搜这一回算完了：叫谁让了路的再留 hold（一分钟），到点没再搜、有人排着就卸掉它
    func searched(_ key: Key) {
        searching[key] = max(0, (searching[key] ?? 1) - 1)
        if holds[key] != nil { keep(key) }
    }

    /// key 这会儿排着在等谁做完（那个模型干活时叫什么）；没排着是 nil
    func waiting(_ key: Key) -> String? { waits[key] }

    /// key 要是现在开始一件活，要不要排队、等谁做完（点了「转写」时的提示条用）；不用等是 nil
    func wouldWait(_ key: Key) -> String? {
        if let waiting = waits[key] { return waiting }
        if loaded.contains(key) || (queue.isEmpty && fits(key)) { return nil }
        return blocker(of: key)
    }

    /// key 排着等谁、轮到了时告诉它（等谁 / nil 是不用等了）
    func watch(_ key: Key, _ watcher: @escaping @Sendable (String?) async -> Void) {
        let (changes, send) = AsyncStream<String?>.makeStream()
        watchers[key, default: []].append(send)
        Task { for await who in changes { await watcher(who) } }
    }

    /// key 这会儿排着的话，把在等谁再送一回给听着的（刚开始听的那件活也要知道；走同一条队，不和后来的「不用等了」乱序）
    func replay(_ key: Key) {
        guard let who = waits[key] else { return }
        for send in watchers[key] ?? [] { send.yield(who) }
    }

    // MARK: 里面

    /// 装得下：别的一个都没装着，或者装了它还剩 reserve 以上
    private func fits(_ key: Key) -> Bool {
        let others = loaded.subtracting([key])
        if others.isEmpty { return true }
        let needs = { (keys: [Key]) in keys.reduce(0) { $0 + (self.members[$1]?.need ?? 0) } }
        let available = switch reading {
        case .system(let read): read() - needs(others.filter { loadedAt[$0].map { $0.duration(to: .now) < Self.settling } ?? false })
        case .pretend(let bytes): bytes - needs(Array(others))
        }
        return available - (members[key]?.need ?? 0) >= reserve
    }

    /// 这会儿不卸 key：正在算按意思搜那一句，或者叫谁让了路、还没留满
    private func held(_ key: Key) -> Bool {
        (searching[key] ?? 0) > 0 || holds[key].map { !$0.over } ?? false
    }

    /// 从现在起留 key 一个 hold
    private func keep(_ key: Key) {
        holdsMade += 1
        let number = holdsMade
        holds[key] = Hold(number: number)
        timer.start { [weak self] in await self?.release(key, number) }
    }

    /// 第 number 回留的到点了（后来又留过的不算：等后来那回的到点）：排着的接着轮（装不下就卸掉它）。
    /// 还在算那一句的照旧留着（见 held），也还记着叫谁让过路：算完（searched）从那时起再留一个 hold
    private func release(_ key: Key, _ number: Int) async {
        guard holds[key]?.number == number else { return }
        if (searching[key] ?? 0) == 0 { holds[key] = nil } else { holds[key]?.over = true }
        await next()
    }

    private func load(_ key: Key) {
        loaded.insert(key)
        loadedAt[key] = .now
    }

    /// 别的、装着、手上没活的、没留着的（见 held），卸掉（停服务；停完它会来说 unloaded，从 loaded 里去掉）
    private func unloadIdle(except key: Key) async {
        for other in loaded.subtracting(busy).subtracting([key]).filter({ !held($0) }).sorted(by: { $0.rawValue < $1.rawValue }) {
            if let member = members[other] { _ = await member.unload() }
        }
    }

    /// 排头的能装就放它进来，接着看下一个；排头的还装不下就都等着（先来先轮，后面的不插队）。
    /// 中间要等着卸别的模型：卸的时候别处可能已经放走了排头的，回来先看排头的还是不是它
    private func next() async {
        while let first = queue.first {
            if !fits(first.key) {
                await unloadIdle(except: first.key)
                guard queue.first?.id == first.id else { continue }
                guard fits(first.key) else { return updateWaiting(first.key) }
            }
            queue.removeFirst()
            load(first.key)
            setWaiting(first.key, nil)
            first.wake.resume()
        }
    }

    private func cancel(_ id: UUID) async {
        guard let index = queue.firstIndex(where: { $0.id == id }) else { return }
        let waiter = queue.remove(at: index)
        setWaiting(waiter.key, nil)
        waiter.wake.resume()
        await next()
    }

    /// 挡着它的：装着、留着给按意思搜的（「搜索」），或者装着、手上有活的那个（干活时叫什么）
    private func blocker(of key: Key) -> String? {
        let others = loaded.subtracting([key]).sorted { $0.rawValue < $1.rawValue }
        if let searching = others.first(where: { held($0) && members[$0]?.urgentWork != nil }) { return members[searching]?.urgentWork }
        return others.filter { busy.contains($0) }.compactMap { members[$0]?.work }.first
    }

    /// 排着的在等谁：挡着它的那个；没有（排在别的排着的后面）就是排在它前面的那个
    private func updateWaiting(_ key: Key) {
        let ahead = queue.prefix { $0.key != key }.first.flatMap { members[$0.key]?.work }
        setWaiting(key, blocker(of: key) ?? ahead ?? members.filter { $0.key != key && loaded.contains($0.key) }.first?.value.work)
    }

    private func setWaiting(_ key: Key, _ who: String?) {
        guard waits[key] != who else { return }
        waits[key] = who
        for send in watchers[key] ?? [] { send.yield(who) }
    }
}
