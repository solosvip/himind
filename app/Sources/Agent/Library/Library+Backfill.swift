import Foundation
import Shared

// 补下载、删掉已下载的（媒体下载第 02 张，Shared 的 BackfillAPI）：资料库这边的账。慢慢下的活由 SlowDownloads 去下。
// 暂停没有、这一轮一共几件记在核心库 settings 表的一行（JSON），后台重开还在；一轮补完（没有排着慢慢下的了）清零。
// 补下来的那条，内容.md 里的原地址换回本地路径（backfilled → relinkContents）。
extension Library {
    struct BackfillRecord: Codable, Equatable {
        var paused = false
        /// 这一轮一共排上了几件（点了几回补就加几回）
        var total = 0
    }

    private static let backfillKey = "backfill"
    /// 资料库里还没有下好的图片、量不出平均多大时，一张图片、一个头像按多大估（X 的原图转成 WebP 多在 100～500 KB，头像几十 KB）
    static let estimatedImageBytes: Int64 = 300_000
    static let estimatedAvatarBytes: Int64 = 30_000
    /// 原始数据里没写时长或码率的视频：按 720p 一分钟估（推特这条线第 08 张：720p 每分钟约 17MB）
    static let estimatedVideoBytes: Int64 = 17_000_000
    /// 量平均多大时最多看几张已经下好的
    private static let sampleSize = 200

    func backfillRecord() throws -> BackfillRecord {
        guard let text = try database.setting(Self.backfillKey) else { return BackfillRecord() }
        return (try? JSONDecoder().decode(BackfillRecord.self, from: Data(text.utf8))) ?? BackfillRecord()
    }

    private func saveBackfill(_ record: BackfillRecord) throws {
        try database.setSetting(Self.backfillKey, String(decoding: try JSONEncoder().encode(record), as: UTF8.self))
    }

    /// 要补多少（弹窗问「补不补」用，不改什么）
    func backfillPlan(_ choice: SettingsAPI.MediaChoice) throws -> BackfillAPI.Plan {
        let missing = try database.backfill.missing(choice, at: now())
        let bytes = Int64(missing.images) * (try averageImageBytes()) + Int64(missing.avatars) * Self.estimatedAvatarBytes
            + missing.videoBytes + Int64(missing.videosUnknown) * Self.estimatedVideoBytes
        return BackfillAPI.Plan(images: missing.images + missing.avatars, videos: missing.videos, bytes: bytes,
                                seconds: BackfillPace.live.estimate(missing.hosts))
    }

    /// 补：挑中的那几样（哪些来源的图片、视频）里只记地址的、没下的头像排进慢慢下，记上这一轮多了几件、不再暂停
    func startBackfill(_ choice: SettingsAPI.MediaChoice) throws {
        try addingToBackfill(resume: true) { try database.backfill.enqueue(choice, at: now()) }
    }

    /// 排进慢慢下的前后数一数多了几件，加进这一轮的总数（上一轮补完了就从这回排上的数起），进度才对得上
    private func addingToBackfill(resume: Bool, _ enqueue: () throws -> Void) throws {
        try countingBackfill(enqueue)
        guard resume else { return }
        var record = try backfillRecord()
        record.paused = false
        try saveBackfill(record)
    }

    /// 做一件会改慢慢下队伍的事：多了几件加进这一轮的总数，少了几件（单独下载提到马上下、单独删除、撤销）从总数里减掉，不算成下好了的
    func countingBackfill<Value>(_ change: () throws -> Value) throws -> Value {
        let before = try database.backfill.slowLeft().values.reduce(0, +)
        let value = try change()
        let after = try database.backfill.slowLeft().values.reduce(0, +)
        guard before != after else { return value }
        var record = try backfillRecord()
        record.total = max(after, (before == 0 ? 0 : record.total) + after - before)
        try saveBackfill(record)
        return value
    }

    func pauseBackfill(_ paused: Bool) throws {
        var record = try backfillRecord()
        record.paused = paused
        try saveBackfill(record)
    }

    /// 排着慢慢下的每个网站还有几件（SlowDownloads 照它给每个网站起一个）
    func slowLeft() throws -> [String: Int] {
        try database.backfill.slowLeft()
    }

    /// 补下载暂停着的时候只领单独下载的（下载与导出第 02 张）
    func nextSlowDownload(host: String, skipping stuck: Set<DownloadRecords.Job.Target>) throws -> DownloadRecords.Job? {
        try database.backfill.nextSlow(host: host, skipping: stuck, onlySingles: try backfillRecord().paused)
    }

    /// 补下来一件：收藏里的，这条的 内容.md 改回本地路径
    func backfilled(_ job: DownloadRecords.Job) {
        guard case .file(let item, _) = job.target else { return }
        relinkContents(item: item)
    }

    /// 导入旧推文导完：导的时候只记了地址的头像排进慢慢下（内容媒体等用户自己点补），算进这一轮的总数；用户暂停着的照旧暂停
    func queueImportedAvatars() throws {
        try addingToBackfill(resume: false) { try database.backfill.queueAvatars(at: now()) }
    }

    /// 补下载现在怎样。restingUntil：慢慢下的队伍这会儿都在歇的话歇到什么时候（它在 Images/SlowDownloads 里，由叫的地方问好了带过来）
    func backfillState(restingUntil: Date?) throws -> BackfillAPI.State {
        let left = try database.backfill.slowLeft()
        let remaining = left.values.reduce(0, +)
        var record = try backfillRecord()
        if remaining == 0, record.total != 0 || record.paused {
            record = BackfillRecord()
            try saveBackfill(record)
        }
        let missing = try backfillPlan(Self.downloading(try mediaDownload()))
        let shown: BackfillAPI.State.Phase
        var until: Date? = nil
        switch (remaining, record.paused, restingUntil) {
        case (0, _, _): shown = .idle
        case (_, true, _): shown = .paused
        case (_, false, .some(let date)): shown = .resting; until = date
        default: shown = .running
        }
        let resting = until.map { max(0, Int($0.timeIntervalSinceNow.rounded(.up))) } ?? 0
        return BackfillAPI.State(phase: shown, done: max(0, record.total - remaining), total: max(record.total, remaining),
                                 seconds: remaining == 0 ? 0 : BackfillPace.live.estimate(left) + resting, restUntil: until, missing: missing)
    }

    /// 挑中的那几样里已经下好的文件（图片/、视频/ 里的，和列表用的缩略图）：删掉以前先量占多少。singles 写了就只要单独下载的、或者只要不是的
    func downloadedFiles(_ choice: SettingsAPI.MediaChoice, singles: Bool? = nil) throws -> [URL] {
        var urls: [URL] = []
        var folders: [Int64: URL] = [:]
        for file in try database.backfill.downloaded(choice, singles: singles) {
            if folders[file.item] == nil, let folder = try database.folder(of: file.item) {
                folders[file.item] = root.appending(path: folder, directoryHint: .isDirectory)
            }
            if let item = folders[file.item] { urls.append(Self.mediaFile(file.name, kind: file.kind, in: item)) }
            if file.kind != .video { urls.append(thumbnailURL(item: file.item, name: file.name)) }
        }
        return urls
    }

    /// 挑中的那几样里单独下载的有几个
    func singleDownloads(_ choice: SettingsAPI.MediaChoice) throws -> Int {
        try database.backfill.singles(choice)
    }

    /// 删掉挑中的那几样里已经下好的（单独下载的要 singles 才删）：先在核心库改回只记地址，再删文件和缩略图（反过来的话删到一半出错，核心库会说存好了、文件却没了），
    /// 重写这几条的 内容.md 指向原地址；头像不动。回腾出了多少
    func removeDownloaded(_ choice: SettingsAPI.MediaChoice, singles: Bool = false) throws -> BackfillAPI.Local {
        let only: Bool? = singles ? nil : false
        let files = try downloadedFiles(choice, singles: only)
        let media = try database.backfill.downloaded(choice, singles: only).map { (item: $0.item, path: $0.kind.folder + "/" + $0.name) }
        let freed = Self.measure(files)
        let items = try database.backfill.unload(choice, singles: singles, at: now())
        for file in files { try? FileManager.default.removeItem(at: file) }
        for item in items { relinkContents(item: item) }
        if !items.isEmpty { changes.record(items) }
        // 图片、视频不在本机了：画面那几段不要了，当场清（字的照用，不用重算）
        removeMediaSemantic(media)
        queueSemantic(items)
        return freed
    }

    /// 这些文件一共占多少硬盘（不在的不算）
    nonisolated static func measure(_ files: [URL]) -> BackfillAPI.Local {
        var bytes: Int64 = 0, count = 0
        for file in files where FileManager.default.fileExists(atPath: file.path) {
            bytes += DiskUse.bytes(file)
            count += 1
        }
        return BackfillAPI.Local(bytes: bytes, files: count)
    }

    /// 已经下好的图片平均一张多大：看最近存好的几张，没有就用估计值
    private func averageImageBytes() throws -> Int64 {
        var total: Int64 = 0, count: Int64 = 0
        for (item, name) in try database.backfill.recentImages(limit: Self.sampleSize) {
            guard let folder = try database.folder(of: item) else { continue }
            let file = Self.imagesFolder(in: root.appending(path: folder, directoryHint: .isDirectory)).appending(path: name)
            guard FileManager.default.fileExists(atPath: file.path) else { continue }
            total += DiskUse.bytes(file)
            count += 1
        }
        return count == 0 ? Self.estimatedImageBytes : total / count
    }
}
