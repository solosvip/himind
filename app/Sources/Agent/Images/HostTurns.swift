import Foundation

// 慢慢下的各个网站轮到谁（规格 .scratch/媒体下载/spec.md「慢慢下」）：补下载、导入以后补头像（SlowDownloads）和几条一起导出（Export/Exporter）共用这一份。
// 同一网站一次一个（先来先下），下完一个到下一个之间随机隔 pace.gap，每下 restEvery 个随机歇 pace.rest；不同网站各算各的、互不耽误。
// 要隔多久记在网站上、由下一个来的去等：补下载刚下完 X 的一个、接着导出要 X，导出照样先隔；网站闲着的时间已经比要隔的长了就不再等（排空了不白等）。
// 每个网站下了几个一直接着数（暂停再接着、排空了又来活、补下载和导出都算进去），一停一开、连着导几批都不会连着下几千个不歇。
// 等的时候被取消（暂停补下载、取消导出）：这一回要等的算等过了，下一个来的不再补等（暂停本身就停了一会儿）。
actor HostTurns {
    private struct Host {
        var busy = false
        var queue: [(id: UUID, resume: CheckedContinuation<Void, Error>)] = []
        var count = 0
        /// 上一个什么时候下完、下一个要先隔几秒
        var owed: (since: ContinuousClock.Instant, seconds: Double)?
        /// 歇着的（隔一两秒的不算）歇到什么时候
        var restingUntil: Date?
    }

    /// 隔多久、歇多久照它；SlowDownloads 的过一会儿再试也照它
    let pace: BackfillPace
    private var hosts: [String: Host] = [:]

    init(pace: BackfillPace) {
        self.pace = pace
    }

    /// 网址里的网站：「//」后面截到下一个「/」（主机名，带端口）。和补下载在核心库里分网站的那句（BackfillRecords.host）一个写法，
    /// 两边排的是同一个队（防：一边带端口、一边不带，同一网站排成两个队一起下）
    nonisolated static func site(of address: String) -> String {
        guard let slashes = address.range(of: "//") else { return address }
        let rest = address[slashes.upperBound...]
        return String(rest.prefix { $0 != "/" })
    }

    /// 这个网站正歇着（每 restEvery 个歇的那一下）的话歇到什么时候
    func restingUntil(_ host: String) -> Date? {
        hosts[host]?.restingUntil
    }

    /// 轮到这个网站、该隔的隔完了再做 work。work 回做出来的，和算不算下了一个（连不上、过一会儿再试同一件的不算，不往下数、不让下一个隔）。
    /// 排着、隔着的时候被取消扔 CancellationError，work 不做；work 做了就一定把这个网站让给下一个
    func run<T: Sendable>(_ host: String, _ work: @Sendable () async -> (value: T, counted: Bool)) async throws -> T {
        try await take(host)
        let (value, counted) = await work()
        give(host, counted: counted)
        return value
    }

    private func take(_ host: String) async throws {
        if hosts[host, default: Host()].busy {
            let id = UUID()
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                    if Task.isCancelled { continuation.resume(throwing: CancellationError()) }
                    else { hosts[host, default: Host()].queue.append((id, continuation)) }
                }
            } onCancel: {
                Task { await self.leave(host, id) }
            }
            // 前一个让给我了（busy 照旧，算我的），可这时已经取消了：让给下一个
            if Task.isCancelled {
                give(host, counted: false)
                throw CancellationError()
            }
        } else {
            hosts[host, default: Host()].busy = true
        }
        guard let owed = hosts[host]?.owed, ContinuousClock.now - owed.since < .seconds(owed.seconds) else {
            hosts[host]?.owed = nil
            return
        }
        if owed.seconds > pace.gap.upperBound { hosts[host]?.restingUntil = Date().addingTimeInterval(owed.seconds) }
        do {
            try await pace.sleep(host, owed.seconds)
        } catch {
            hosts[host]?.restingUntil = nil
            hosts[host]?.owed = nil
            give(host, counted: false)
            throw error
        }
        hosts[host]?.restingUntil = nil
        hosts[host]?.owed = nil
    }

    /// 让给排着的下一个；counted 的话往下数一个、定下一个要先隔多久（数到 restEvery 的倍数是歇）
    private func give(_ host: String, counted: Bool) {
        guard var entry = hosts[host] else { return }
        if counted {
            entry.count += 1
            entry.owed = (ContinuousClock.now, entry.count % pace.restEvery == 0 ? pace.random(pace.rest) : pace.random(pace.gap))
        }
        guard !entry.queue.isEmpty else {
            entry.busy = false
            hosts[host] = entry
            return
        }
        let next = entry.queue.removeFirst()
        hosts[host] = entry
        next.resume.resume()
    }

    /// 排着的时候取消了：从队里拿掉（已经轮到了的不在队里，由 take 自己让出去）
    private func leave(_ host: String, _ id: UUID) {
        guard let at = hosts[host]?.queue.firstIndex(where: { $0.id == id }) else { return }
        let waiter = hosts[host]!.queue.remove(at: at)
        waiter.resume.resume(throwing: CancellationError())
    }
}
