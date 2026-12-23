import Foundation

/// 网页的封面什么时候拍、没拍成怎么办（网页这条线第 10 张；怎么拍在 CoverShot，记在哪在 Library+WebCover）。一次拍一张：
/// - 下载队伍领到截图那一件（shoot）：拍不成的先退回正文第一张图（MediaFetcher.takeCover）。
/// - 原版刚存下、换了一份（add）：不管现在是什么图，重拍一张换上。
/// - 画面没画出来的：隔 1 分钟、10 分钟各再拍一回；还不成的不在这里等了，资料库里记着，下次开后台再拍（ShotBackfill）。
actor CoverShots {
    private let library: Library
    private let take: CoverShot.Take
    private let pauses: [Duration]
    private let camera = Gate(1)
    private var waiting: [Int64] = []
    private var working: Task<Void, Never>?
    private var missed: [Int64: Int] = [:]
    private var resting: [Int64: Task<Void, Never>] = [:]

    init(library: Library, pauses: [Duration] = [.seconds(60), .seconds(600)], take: @escaping CoverShot.Take) {
        self.library = library
        self.pauses = pauses
        self.take = take
    }

    /// 照这一条的原版拍一张；没有原版是 nil。没画出来的排上过会儿再拍
    func shoot(_ item: Int64) async throws -> CoverShot.Shot? {
        guard let original = try await library.originalFile(item: item) else { return nil }
        let shot = await camera.run { [take] in await take(original) }
        if case .missed = shot { rest(item) } else { missed[item] = nil }
        return shot
    }

    /// 重拍一张换上，从头数；歇着等再拍的作废。先记成没拍成的：拍好以前后台关了，下次开起来接着拍
    func add(_ item: Int64) async {
        missed[item] = nil
        resting.removeValue(forKey: item)?.cancel()
        do { try await library.noteCover(item: item, .missed) } catch { AgentLog.write("第 \(item) 条网页的封面要重拍，没记上：\(error)") }
        queue(item)
    }

    /// 都拍完了，歇着等再拍的也算（检查用）
    func settled() async {
        while let next = working ?? resting.values.first { await next.value }
    }

    func stop() {
        waiting = []
        for task in resting.values { task.cancel() }
        resting = [:]
    }

    private func queue(_ item: Int64) {
        if !waiting.contains(item) { waiting.append(item) }
        guard working == nil else { return }
        working = Task { await work() }
    }

    private func work() async {
        while !waiting.isEmpty { await retake(waiting.removeFirst()) }
        working = nil
    }

    private func retake(_ item: Int64) async {
        do {
            guard let job = try await library.coverJob(item: item), let shot = try await shoot(item) else { return }
            guard case .picture(let data) = shot else { return try await library.noteCover(item: item, shot) }
            let quality = try await library.imageQuality()
            let picture = try ImageCoder.webp(data, quality: quality, thumbnail: job.listed)
            try await library.swapCover(job, file: picture.file, thumbnail: picture.thumbnail, quality: quality)
        } catch { AgentLog.write("第 \(item) 条网页的封面没换上：\(error)") }
    }

    private func rest(_ item: Int64) {
        let times = missed[item, default: 0]
        guard times < pauses.count else {
            missed[item] = nil
            return
        }
        missed[item] = times + 1
        resting[item]?.cancel()
        resting[item] = Task {
            try? await Task.sleep(for: pauses[times])
            guard !Task.isCancelled else { return }
            resting[item] = nil
            queue(item)
        }
    }
}
