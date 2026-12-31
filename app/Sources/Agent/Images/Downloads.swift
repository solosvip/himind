import Foundation

// 后台的下载工人（马上下的队伍）：收下、重新抓取以后，把排队的图片、动图、头像从网上下下来，转好交给资料库写（规格「收件与处理流水线」）。
// 不挡收件：插件的那一下早就回话了，这里在后面慢慢下。分两条道同时走：图片、动图、头像一次最多 4 个，视频一次最多 2 个——
// 几百 MB 的视频下着的时候，后面存的收藏图片照样马上下（哔哩哔哩这条线第 06 张）。下、转、存在 MediaFetcher（和慢慢下的队伍共用一个）。
// 每件失败都记原因，重开后台时再试；没连上、那边忙的隔一会儿自己也再下（putOff，待定第 300 张）。补下载走慢慢下的队伍（SlowDownloads，媒体下载第 02 张），不在这里排。
actor Downloads {
    static let parallel = 4
    static let parallelVideos = 2

    private let library: Library
    /// 下、转、存（转 WebP 一次只转一张，两条队伍一起排）
    let fetcher: MediaFetcher
    private var lanes: [Lane: Work] = [:]
    private var waiters: [CheckedContinuation<Void, Never>] = []
    /// 这次开着的时候缩略图做不出来的：不在同一张上反复试，下次开后台再试
    private var thumbnailFailures: Set<DownloadRecords.StoredFile> = []
    /// 没连上、那边忙的，隔多久自己再下；都试过了等重开后台、点「重试」
    private var delays: [TimeInterval] = [60, 600, 3600, 21600]
    private var later: [DownloadRecords.Job.Target: (at: Date, times: Int)] = [:]
    private var alarm: Task<Void, Never>?

    /// 检查用：隔多久再下
    func tune(delays: [TimeInterval]) { self.delays = delays }

    /// 不存 cookie、不留缓存：图片地址本来就公开
    static var network: URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 120
        return configuration
    }

    /// network 给检查换成不上网的（只连本机的假图片服务）；wechat 是公众号的视频现取地址的地方（MediaFetcher.WechatVideo）；
    /// shot 是网页的原版怎么拍成封面（CoverShot；检查换成假的，不开窗口）
    init(library: Library, network: URLSessionConfiguration = Downloads.network, wechat: MediaFetcher.WechatVideo? = nil,
         bili: BiliVideoFile? = nil, shot: CoverShot.Take? = nil) {
        self.library = library
        let covers = CoverShots(library: library, take: shot ?? { await CoverShot.take($0) })
        fetcher = MediaFetcher(library: library, network: network, wechat: wechat, bili: bili, covers: covers)
    }

    /// 有新活了：收下、重新抓取以后，后台启动时。手上没满就马上接着领
    func kick() {
        for lane in Lane.allCases {
            lanes[lane, default: Work()].stuck = []
            if lane == .pictures { lanes[lane, default: Work()].thumbnails = true }
            look(lane)
        }
    }

    /// 两条道，各领各的
    private enum Lane: CaseIterable {
        case pictures, videos
        var limit: Int { self == .videos ? Downloads.parallelVideos : Downloads.parallel }
    }

    /// 一条道上的活
    private struct Work {
        /// 正在领活；领着的时候又有新活、又空出手来，领完再看一遍
        var looking = false
        var again = false
        /// 手上正在下的
        var active: Set<DownloadRecords.Job.Target> = []
        /// 存不进去、连失败都记不上的（磁盘满了、核心库坏了）：下回有新活以前不再领，不在同一件上打转
        var stuck: Set<DownloadRecords.Job.Target> = []
        /// 这一回要先补缩略图
        var thumbnails = false
        var idle: Bool { !looking && active.isEmpty }
    }

    /// 正在下（设置的资料库页：点了「重试」以后，等它停下来才算试完）
    var busy: Bool { lanes.values.contains { !$0.idle } }

    /// 等手上的活都干完（检查用）
    func idle() async {
        guard busy else { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    /// 看看还有没有活，有空手就领
    private func look(_ lane: Lane) {
        guard lanes[lane]?.looking != true else { lanes[lane]?.again = true; return }
        lanes[lane]?.looking = true
        Task { await take(lane) }
    }

    /// 领到手满、或者没有可领的为止。下完一件马上再看一遍：不等同一批里别的下完，一个大视频挡不住后面的
    private func take(_ lane: Lane) async {
        repeat {
            lanes[lane]?.again = false
            if lanes[lane]?.thumbnails == true {
                lanes[lane]?.thumbnails = false
                await makeMissingThumbnails()
            }
            while let work = lanes[lane], work.active.count < lane.limit,
                  let jobs = try? await library.pendingDownloads(limit: lane.limit - work.active.count, skipping: work.stuck.union(work.active),
                                                                 videos: lane == .videos), !jobs.isEmpty {
                let quality = (try? await library.imageQuality()) ?? Library.defaultQuality
                for job in jobs where lanes[lane]?.active.insert(job.target).inserted == true {
                    Task { self.finished(job.target, in: lane, await self.download(job, quality: quality)) }
                }
            }
        } while lanes[lane]?.again == true
        lanes[lane]?.looking = false
        rest()
    }

    private func finished(_ target: DownloadRecords.Job.Target, in lane: Lane, _ ended: Ended) {
        lanes[lane]?.active.remove(target)
        switch ended {
        case .settled: later[target] = nil
        case .later: putOff(target)
        case .stuck: lanes[lane]?.stuck.insert(target)
        }
        look(lane)
    }

    /// 没连上、那边忙：隔一会儿自己再下
    private func putOff(_ target: DownloadRecords.Job.Target) {
        let times = later[target]?.times ?? 0
        guard times < delays.count else {
            later[target] = nil
            return
        }
        later[target] = (Date().addingTimeInterval(delays[times]), times + 1)
        arm()
    }

    private func arm() {
        alarm?.cancel()
        guard let first = later.values.map(\.at).filter({ $0 != .distantFuture }).min() else { return }
        alarm = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(first.timeIntervalSinceNow, 0.05)))
            guard !Task.isCancelled else { return }
            await self?.takeUp()
        }
    }

    /// 到时候了的重新排队；差不多同时的（一起断的网）一回排上
    private func takeUp() async {
        let due = later.filter { $0.value.at.timeIntervalSinceNow < 1 }.map(\.key)
        for target in due { later[target]?.at = .distantFuture }
        do { try await library.downloadAgain(due) } catch { AgentLog.write("没下成的没重新排上：\(error)") }
        kick()
        arm()
    }

    /// 都停下来了：叫醒等着的
    private func rest() {
        guard !busy else { return }
        for waiter in waiters { waiter.resume() }
        waiters = []
    }

    /// 下完一件：有了结果、过一会儿再下、连结果都没记上（这件还在排队）
    private enum Ended { case settled, later, stuck }

    /// 下一件，存好或记下失败原因
    private nonisolated func download(_ job: DownloadRecords.Job, quality: Int) async -> Ended {
        do {
            try await fetcher.fetchAndStore(job, quality: quality)
            return .settled
        } catch {
            // 原网站说没有了：收藏里的文件记成拿不到、不再试，内容.md 改写原地址（媒体下载第 01 张）；别的记成没下成
            guard await fetcher.record(job, error) else { return .stuck }
            return (error as? MediaFetcher.Failure)?.kind == .retryLater ? .later : .settled
        }
    }

    /// 缓存被清掉了、上次没做成的：照存好的图重做列表要的缩略图，不重新下载
    private func makeMissingThumbnails() async {
        guard let missing = try? await library.thumbnailsToMake() else { return }
        for (file, source) in missing where !thumbnailFailures.contains(file) {
            if !(await fetcher.makeThumbnail(file, from: source)) { thumbnailFailures.insert(file) }
        }
    }
}
