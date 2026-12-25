import Foundation
import Shared

// YouTube 工具（YouTube这条线第 08 张，Shared 的 YouTubeToolsAPI）：没有字幕的 YouTube 视频转文字前，下这条声音要的两样——yt-dlp 和 Deno。
// 放在资料库「运行环境/YouTube 工具」：yt-dlp、deno 两个程序和 版本.json（两样各是哪一版、上回看新版是什么时候）。运行环境不跟着备份走，丢了再下。
// 不打进安装包，头一回要用时才下（用户点「转写」、答应了先下）；以后每周看一回 GitHub 上有没有新版，有就自己换上（2026-12-17 用户定）：
// 不另开定时，要用时上回看新版已经过了一周就在后台看一回、这回先用手上的（不用就不连 GitHub）；yt-dlp 下不了时也看一回（YouTubeAudio）。
// 下、换新版都先下进旁边的「YouTube 工具.下载中」，两样都下好、核对过、yt-dlp 问得出版本才整个换过去：正在用的那份不会下到一半。
// 只换有新版的那一样，另一样从现在的那份拷过去。同一时间只下一回：转写、设置里点的都等这同一回。
// 头一回没下成的说清原因（state failed），下回要用再下；换新版没成的旧的照样能用（ready 带 error）。
actor YouTubeTools {
    /// 两个程序在哪、yt-dlp 的缓存放哪（解题脚本跑出来的东西，留着下回快一点）
    struct Paths: Sendable, Equatable {
        let ytdlp: URL
        let deno: URL
        let cache: URL
    }

    /// 版本.json：两样各是哪一版、上回看新版是什么时候
    struct Versions: Codable, Sendable, Equatable {
        var ytdlp: String
        var deno: String
        var checked: Date
    }

    static let folderName = "YouTube 工具"
    /// 隔多久看一回新版
    static let checkEvery: TimeInterval = 7 * 24 * 3600

    private let folder: URL
    private let releases: YouTubeToolReleases
    private let download: FileDownload
    private let now: @Sendable () -> Date
    private var job: Task<Paths, Error>?
    private var progress: Double = 0
    private var error: String?

    init(runtimes: URL, releases: YouTubeToolReleases, download: FileDownload, now: @escaping @Sendable () -> Date) {
        folder = runtimes.appending(path: Self.folderName, directoryHint: .isDirectory)
        self.releases = releases
        self.download = download
        self.now = now
    }

    private var staging: URL { folder.deletingLastPathComponent().appending(path: Self.folderName + ".下载中", directoryHint: .isDirectory) }
    private var old: URL { folder.deletingLastPathComponent().appending(path: Self.folderName + ".旧", directoryHint: .isDirectory) }

    private static func paths(in folder: URL) -> Paths {
        Paths(ytdlp: folder.appending(path: "yt-dlp"), deno: folder.appending(path: "deno"), cache: folder.appending(path: "缓存", directoryHint: .isDirectory))
    }

    private static func versions(in folder: URL) -> Versions? {
        guard let data = try? Data(contentsOf: folder.appending(path: "版本.json")) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(Versions.self, from: data)
    }

    private static func write(_ versions: Versions, in folder: URL) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(versions).write(to: folder.appending(path: "版本.json"), options: .atomic)
    }

    /// 下好了的：两个程序都在、记着版本
    private var installed: (paths: Paths, versions: Versions)? {
        let paths = Self.paths(in: folder)
        let files = FileManager.default
        guard let versions = Self.versions(in: folder), files.isExecutableFile(atPath: paths.ytdlp.path), files.isExecutableFile(atPath: paths.deno.path)
        else { return nil }
        return (paths, versions)
    }

    var ready: Bool { installed != nil }

    private func installedPaths() -> Paths? { installed?.paths }

    func status() -> YouTubeToolsAPI.Status {
        let have = installed
        let state: YouTubeToolsAPI.State = job != nil ? .downloading : have != nil ? .ready : error != nil ? .failed : .missing
        var status = YouTubeToolsAPI.Status(state: state, progress: job != nil ? progress : 0, error: error,
                                            ytdlp: have?.versions.ytdlp, deno: have?.versions.deno)
        if let checked = have?.versions.checked { status.checkedAt = ISO8601DateFormatter().string(from: checked) }
        return status
    }

    /// 要用了：下好了直接给；正在下就等这一回；没下过就下（转写时用户已经答应了）。onProgress 收到下到几成
    func prepare(onProgress: @escaping @Sendable (Double) async -> Void = { _ in }) async throws -> Paths {
        if job == nil, let have = installed {
            if now().timeIntervalSince(have.versions.checked) >= Self.checkEvery { _ = begin(update: true) }
            return have.paths
        }
        let running = job ?? begin(update: false)
        let watch = Task { [weak self] in
            while !Task.isCancelled {
                if let self { await onProgress(await self.progress) }
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
        defer { watch.cancel() }
        return try await running.value
    }

    /// 设置里点「下载」：开始下（已经下好、正在下的不再下），马上回
    func startDownload() {
        guard job == nil, installed == nil else { return }
        _ = begin(update: false)
    }

    /// 现在就看有没有新版（设置里点「检查更新」；yt-dlp 下不了声音时也看一回）：有就换上。没下过的不看（等要用时再下）
    func startUpdate() {
        guard job == nil, installed != nil else { return }
        _ = begin(update: true)
    }

    /// 上回看新版是多久以前（yt-dlp 下不了声音时看要不要马上看一回新版）；没下好是 nil
    func checkedAgo() -> TimeInterval? {
        installed.map { now().timeIntervalSince($0.versions.checked) }
    }

    /// 下不成又说不清为什么：上回看新版过了一小时就再看一回，回能用的那份；刚看过的回 nil（一回只换一次由叫的地方管）
    func renewed() async throws -> Paths? {
        guard let ago = checkedAgo(), ago > 3600 else { return nil }
        startUpdate()
        return try await prepare()
    }

    /// 能用了，或者正在下（等得到）；没下过、也没人答应下的是 false
    var coming: Bool { job != nil || installed != nil }

    /// 下（或换新版）的那一回；下完不管成没成都清掉 job、记下原因（这件活跟着这个 actor 走：begin 回去以后它才开始跑，job 先记上了）
    private func begin(update: Bool) -> Task<Paths, Error> {
        progress = 0
        let task = Task { () throws -> Paths in
            do {
                let paths = try await install()
                settle(nil)
                return paths
            } catch {
                let reason = (error as? Rejection)?.message ?? "\(error)"
                AgentLog.write("YouTube 工具\(update ? "换新版" : "下载")没成：\(error)")
                settle(reason)
                // 换新版没成：旧的照样用
                if update, let paths = installedPaths() { return paths }
                throw Rejection(status: 502, message: "YouTube 工具下载失败：\(reason)")
            }
        }
        job = task
        return task
    }

    private func settle(_ reason: String?) {
        job = nil
        error = reason
    }

    private func advanced(_ value: Double) { progress = value }

    /// 问 GitHub 两样最新的版本；有新版的那样（没下过的两样都）下进「下载中」，核对、试跑过再整个换过去
    private func install() async throws -> Paths {
        let ytdlp = try await releases.ytdlp(), deno = try await releases.deno()
        let have = installed
        let current = Self.paths(in: folder)
        if let have, have.versions.ytdlp == ytdlp.version, have.versions.deno == deno.version {
            try Self.write(Versions(ytdlp: ytdlp.version, deno: deno.version, checked: now()), in: folder)
            return have.paths
        }
        let files = FileManager.default
        try files.createDirectory(at: staging, withIntermediateDirectories: true)
        let fresh = Self.paths(in: staging)
        let needYtdlp = have?.versions.ytdlp != ytdlp.version, needDeno = have?.versions.deno != deno.version
        let total = Double((needYtdlp ? ytdlp.asset.size : 0) + (needDeno ? deno.asset.size : 0))
        let counter = ByteCounter()
        let report: @Sendable (Int64) -> Void = { more in
            let got = counter.add(more)
            Task { await self.advanced(total > 0 ? min(1, Double(got) / total) : 0) }
        }
        try? files.removeItem(at: fresh.ytdlp)
        // 下到一半的文件名带版本号：上回没下完的接着下，别的版本留下的不会被当成这一版
        if needYtdlp {
            let part = staging.appending(path: "yt-dlp-\(ytdlp.version).下载")
            try await download.file(from: ytdlp.asset.url, to: part, sha256: ytdlp.asset.sha256, size: ytdlp.asset.size, progress: report)
            try files.moveItem(at: part, to: fresh.ytdlp)
        } else {
            try files.copyItem(at: current.ytdlp, to: fresh.ytdlp)
        }
        try? files.removeItem(at: fresh.deno)
        if needDeno {
            let zip = staging.appending(path: "deno-\(deno.version).zip")
            try await download.file(from: deno.asset.url, to: zip, sha256: deno.asset.sha256, size: deno.asset.size, progress: report)
            try await Self.unzip(zip, into: staging)
            try? files.removeItem(at: zip)
        } else {
            try files.copyItem(at: current.deno, to: fresh.deno)
        }
        for program in [fresh.ytdlp, fresh.deno] { try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: program.path) }
        // yt-dlp 问得出版本才算能用（下来的不是这台 Mac 能跑的、被拦了，这里就知道）
        let asked = await ProgramRun.run(fresh.ytdlp, ["--version"], environment: ["PATH": "/usr/bin:/bin", "HOME": NSHomeDirectory()], in: staging,
                                         timeout: .seconds(120))
        guard asked.status == 0 else { throw YouTubeToolReleases.Failure(description: "下好的 yt-dlp 跑不起来：\(asked.err.suffix(300))") }
        try Self.write(Versions(ytdlp: ytdlp.version, deno: deno.version, checked: now()), in: staging)
        // 别的版本下到一半留下的不带过去
        for left in (try? files.contentsOfDirectory(at: staging, includingPropertiesForKeys: nil)) ?? []
        where !["yt-dlp", "deno", "版本.json"].contains(left.lastPathComponent) { try? files.removeItem(at: left) }
        // 换过去：现在的挪开、下好的挪进来、挪开的删掉（缓存不要了，新版自己再攒）
        try? files.removeItem(at: old)
        if files.fileExists(atPath: folder.path) { try files.moveItem(at: folder, to: old) }
        try files.moveItem(at: staging, to: folder)
        try? files.removeItem(at: old)
        return Self.paths(in: folder)
    }

    /// Deno 的压缩包里只有一个 deno；用系统自带的 ditto 解开
    private static func unzip(_ zip: URL, into folder: URL) async throws {
        let said = await ProgramRun.run(URL(filePath: "/usr/bin/ditto"), ["-x", "-k", zip.path, folder.path], environment: ["PATH": "/usr/bin:/bin"],
                                        in: folder, timeout: .seconds(120))
        guard said.status == 0, FileManager.default.fileExists(atPath: folder.appending(path: "deno").path) else {
            throw YouTubeToolReleases.Failure(description: "Deno 的压缩包解不开：\(said.err.suffix(300))")
        }
    }
}

/// 两个文件一起下时数一共下了多少字节（FileDownload 报的是「这次新增的」，可能是负的：从头再来时扣回去）
private final class ByteCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var got: Int64 = 0
    func add(_ more: Int64) -> Int64 { lock.withLock { got += more; return got } }
}
