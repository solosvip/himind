import Foundation

// 慢慢下的队伍（媒体下载第 02 张，规格 .scratch/媒体下载/spec.md 用户故事 24～30）：补下载、导入旧推文以后补头像走这里，平时新存的不在这里排。
// 按网站（下载地址的主机名）分开排，每个网站一个一个领活；轮到谁、隔多久、每 1000 个歇一次由 HostTurns 管（几条一起导出也在那里排，同一网站一次一个）。
// 网连不上、那边忙这类过一会儿可能就好的，先不记成没下成：这个网站歇一会儿再试同一件（1 分钟起，每回翻倍，最多 30 分钟），
// 同一件试过 3 回还不行才记成没下成、接着下别的。原网站说没有了的记成拿不到，别的错记成没下成（MediaFetcher.record）。
// 要不要补、暂停没有记在核心库（Library+Backfill）：后台重开从没下的接着，下好的已经记成存好了，不会重下。
actor SlowDownloads {
    private let library: Library
    private let fetcher: MediaFetcher
    private let turns: HostTurns
    private var hosts: [String: Task<Void, Never>] = [:]
    /// 过一会儿再试的网站歇到什么时候（每 1000 个歇的那种记在 HostTurns）
    private var resting: [String: Date] = [:]
    /// 每个网站连着过一会儿再试了几回（歇多久照它翻倍）
    private var retries: [String: Int] = [:]
    /// 同一件过一会儿再试了几回
    private var attempts: [DownloadRecords.Job.Target: Int] = [:]
    private var waiters: [CheckedContinuation<Void, Never>] = []

    init(library: Library, fetcher: MediaFetcher, turns: HostTurns) {
        self.library = library
        self.fetcher = fetcher
        self.turns = turns
    }

    private var pace: BackfillPace { turns.pace }

    /// 在补的网站都歇着时，最早歇到什么时候；有在下的、没在补的是 nil
    func restingUntil() async -> Date? {
        let running = Array(hosts.keys)
        guard !running.isEmpty else { return nil }
        var until: [Date] = []
        for host in running {
            if let backoff = resting[host] {
                until.append(backoff)
            } else if let rest = await turns.restingUntil(host) {
                until.append(rest)
            } else {
                return nil
            }
        }
        return until.min()
    }

    /// 有新活了（点了补、接着补、单独下载了几条、导入导完、后台启动）：排着慢慢下的每个网站起一个，已经在下的不重起。
    /// 补下载暂停着时只领得到单独下载的（nextSlowDownload），一件也领不到的马上停
    func kick() async {
        guard let left = try? await library.slowLeft() else { return }
        for host in left.keys.sorted() where hosts[host] == nil {
            hosts[host] = Task { await self.run(host: host) }
        }
    }

    /// 暂停：手上那件下完（或者正隔着、歇着、排着的马上）就停，等都停了再回
    func stop() async {
        let running = Array(hosts.values)
        for task in running { task.cancel() }
        for task in running { await task.value }
    }

    /// 等都停下来（检查用）
    func idle() async {
        guard !hosts.isEmpty else { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    /// stored 存好了；recorded 记成没下成、拿不到了（也算下了一个、照样隔）；later 过一会儿再试同一件；stuck 连结果都记不上，这一轮跳过它
    private enum Outcome { case stored, recorded, later, stuck }

    /// 一个网站：先看还有没有下一件，有才排队、才隔（排空了不白等）；轮到了、隔完了再领一遍（中间可能关掉了这个来源）
    private func run(host: String) async {
        var backoff: Double = 0
        var stuck: Set<DownloadRecords.Job.Target> = []
        while !Task.isCancelled {
            guard (try? await library.nextSlowDownload(host: host, skipping: stuck)) != nil else { break }
            if backoff > 0 {
                resting[host] = Date().addingTimeInterval(backoff)
                do { try await pace.sleep(host, backoff) } catch { break }
                resting[host] = nil
                backoff = 0
                continue
            }
            let skipping = stuck
            let turn: (job: DownloadRecords.Job, outcome: Outcome)?
            do {
                turn = try await turns.run(host) { () async -> (value: (job: DownloadRecords.Job, outcome: Outcome)?, counted: Bool) in
                    guard let job = try? await self.library.nextSlowDownload(host: host, skipping: skipping) else { return (nil, false) }
                    let quality = (try? await self.library.imageQuality()) ?? Library.defaultQuality
                    let outcome = await self.download(job, quality: quality, giveUp: await self.lastTry(job.target))
                    return ((job, outcome), outcome == .stored || outcome == .recorded)
                }
            } catch {
                break
            }
            guard let (job, outcome) = turn else { continue }
            switch outcome {
            case .stored, .recorded:
                // 只有真存好了才不再翻倍歇（防：网断着时每 3 分钟就把一件记成没下成）
                if case .stored = outcome { retries[host] = 0 }
                attempts[job.target] = nil
            case .later:
                attempts[job.target, default: 0] += 1
                retries[host, default: 0] += 1
                backoff = min(pace.backoff.lowerBound * pow(2, Double(retries[host, default: 1] - 1)), pace.backoff.upperBound)
            case .stuck:
                stuck.insert(job.target)
            }
        }
        hosts[host] = nil
        resting[host] = nil
        if hosts.isEmpty {
            for waiter in waiters { waiter.resume() }
            waiters = []
        }
    }

    /// 这一件已经过一会儿再试过几回了，这回还不行就记成没下成
    private func lastTry(_ target: DownloadRecords.Job.Target) -> Bool {
        attempts[target, default: 0] + 1 >= pace.attempts
    }

    /// giveUp：这一件已经过一会儿再试过几回了，这回还是不行就记成没下成
    private nonisolated func download(_ job: DownloadRecords.Job, quality: Int, giveUp: Bool) async -> Outcome {
        do {
            try await fetcher.fetchAndStore(job, quality: quality)
            await library.backfilled(job)
            return .stored
        } catch let failure as MediaFetcher.Failure where failure.kind == .retryLater && !giveUp {
            AgentLog.write("补下载 \(job.url)：\(failure.description)，这个网站歇一会儿再试")
            return .later
        } catch {
            return await fetcher.record(job, error) ? .recorded : .stuck
        }
    }
}
