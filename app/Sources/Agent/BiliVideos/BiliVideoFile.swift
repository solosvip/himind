import AVFoundation
import Foundation
import Shared

// 把哔哩哔哩视频的一集下到本机（哔哩哔哩这条线第 06 张）。画面、声音是分开的两个文件，各下一份再原样合成一个 mp4（DashVideo.mux）。
// 没下到本机、又没有字幕的要转文字，只下声音那一份（sound，第 08 张），也走这两条路。
// 两条路：
// 1. 插件带来的播放地址还在（BiliPlays）：直接下，登录着存的就是 1080P。
// 2. 没有、失效了、不灵了：用 YouTube 工具里的 yt-dlp，照不会变的那个地址下，不借 Chrome 的登录，没登录也到 1080P；一次只跑一个。
// 工具没下过、也没人答应下：不自己去下，记成没下成、写明要先下工具；用户点「下载」时先问一句（needsTool）。
// 下来的明显比页面上写的短：是只给看一段的试看，算没下成，不存半截。
// 日志、没下成的原因里都不写播放地址（里面有账号）。
struct BiliVideoFile: Sendable {
    typealias Failure = MediaFetcher.Failure

    let plays: BiliPlays
    let tools: YouTubeTools
    let network: URLSessionConfiguration
    /// 问这条视频还在不在的接口（检查换成本机的假哔哩哔哩）
    var api = BiliVideoFile.live
    private let ranged: RangedFile
    private let turns = Turns()

    static let live = URL(string: "https://api.bilibili.com/x/web-interface/view")!
    static let referer = BiliFields.host + "/"
    static let noTool = "需要先下载视频下载工具"
    /// 画面挑 H.264、HEVC 里最清楚的一档，没有分开给的要合在一起的；声音挑 AAC。一回取两样，省得问两遍视频页（2026-12-24 真跑过）
    static let choice = ["-f", "bv[vcodec~='^(avc|hvc|hev)'][dynamic_range=SDR]/b[ext=mp4],ba[acodec^=mp4a]", "-S", "quality,res,fps,vcodec:h264"]

    /// 只要声音；没有分开给的要合在一起的
    static let soundOnly = ["-f", "ba[acodec^=mp4a]/b[ext=mp4]"]

    init(plays: BiliPlays, tools: YouTubeTools, network: URLSessionConfiguration, api: URL = BiliVideoFile.live) {
        self.plays = plays
        self.tools = tools
        self.network = network
        self.api = api
        ranged = RangedFile(session: URLSession(configuration: MediaFetcher.videoNetwork(network)), referer: Self.referer)
    }

    /// 这几集里有要用工具才下得了的，工具又还没下过：先问用户
    func needsTool(_ addresses: [String]) async -> Bool {
        let parts = addresses.compactMap(BiliPart.init)
        guard !parts.isEmpty, await !tools.coming else { return false }
        for part in parts where await plays.play(for: part) == nil { return true }
        return false
    }

    /// 用户要下、要导出、要转写这几集：用得着工具又还没下过的，没答应（agreed）先回 412 问一句（need），答应了马上开始下工具
    func allow(_ addresses: [String], agreed: Bool, need: String = YouTubeToolsAPI.needForBili) async throws {
        guard await needsTool(addresses) else { return }
        guard agreed else { throw Rejection(status: YouTubeToolsAPI.needStatus, message: need) }
        await tools.startDownload()
    }

    /// 下好的一个 mp4，在临时文件夹里，用完由叫的地方删；seconds 是页面上写的多长，不知道是 nil；heard 收到下了几成
    func fetch(_ part: BiliPart, seconds: Int?, heard: @escaping @Sendable (Double) -> Void = { _ in }) async throws -> URL {
        let work = Scratch.path("哔哩哔哩")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }
        let hasTool = await tools.coming
        if let play = await plays.play(for: part), !(play.limited && hasTool) {
            var made: URL?
            do {
                made = try await join(try await straight(play, in: work, heard: heard))
            } catch let failure as Failure where failure.kind != .retryLater {
                await plays.drop(part)
                AgentLog.write("\(part.address) 照网页给的地址没下成，换下载工具：\(failure)")
            }
            // 登录着的网页都只给一段试看，不登录的工具也拿不到整个的，不再换
            if let made { return try await whole(made, seconds: seconds) }
        }
        guard await tools.coming else { throw Failure(description: Self.noTool) }
        let folder = try await turns.run { try await byTool(part, Self.choice, in: work, heard: heard) }
        guard let picture = Self.file("picture", in: folder) else { throw Failure(description: "视频下载工具没能下载画面") }
        return try await whole(try await join(Made(picture: picture, sound: Self.file("sound", in: folder))), seconds: seconds)
    }

    /// 只下声音，写在 work 里，用完由叫的地方删；onProgress 是先下工具时下到几成
    func sound(_ part: BiliPart, seconds: Int?, into work: URL, onProgress: @escaping @Sendable (Double) async -> Void) async throws -> URL {
        if let play = await plays.play(for: part), !play.sound.isEmpty {
            let file = work.appending(path: "声音.mp4")
            var got = false
            do {
                try await ranged.fetch(play.sound, to: file)
                got = true
            } catch let failure as Failure where failure.kind != .retryLater {
                await plays.drop(part)
                AgentLog.write("\(part.address) 照网页给的地址没下到声音，换下载工具：\(failure)")
            }
            if got { return try await whole(file, seconds: seconds, for: "无法转写") }
        }
        guard await tools.coming else { throw Failure(description: Self.noTool) }
        let folder = try await turns.run { try await byTool(part, Self.soundOnly, in: work, onProgress: onProgress) }
        guard let file = Self.file("sound", in: folder) ?? Self.file("picture", in: folder) else { throw Failure(description: "视频下载工具没能下载声音") }
        return try await whole(file, seconds: seconds, for: "无法转写")
    }

    private struct Made {
        let picture: URL
        let sound: URL?
    }

    private func straight(_ play: BiliPlays.Play, in work: URL, heard: @escaping @Sendable (Double) -> Void) async throws -> Made {
        let picture = work.appending(path: "画面.mp4"), sound = work.appending(path: "声音.mp4")
        try await ranged.fetch(play.picture, to: picture) { heard(BiliShares.picture($0)) }
        guard !play.sound.isEmpty else { return Made(picture: picture, sound: nil) }
        try await ranged.fetch(play.sound, to: sound) { heard(BiliShares.sound($0)) }
        return Made(picture: picture, sound: sound)
    }

    /// 回下好的那个文件夹：picture.mp4 是有画面的，sound.mp4 是只有声音的，照 choice 可能只有一样。
    /// onProgress 是先下工具时下到几成，heard 是视频下了几成
    private func byTool(_ part: BiliPart, _ choice: [String], in work: URL, onProgress: @escaping @Sendable (Double) async -> Void = { _ in },
                        heard: @escaping @Sendable (Double) -> Void = { _ in }) async throws -> URL {
        var paths: YouTubeTools.Paths
        do { paths = try await tools.prepare(onProgress: onProgress) } catch let rejection as Rejection { throw Failure(description: rejection.message) }
        var renewed = false
        while true {
            let folder = work.appending(path: "工具-\(renewed ? 2 : 1)", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let target = folder.path + "/%(height&picture|sound)s.mp4", shares = BiliShares()
            let said = await YtDlp.run(paths, choice + ["-o", target], page: part.address, in: folder) { heard(shares.next($0)) }
            try Task.checkCancellation()
            if said.status == 0, ["picture", "sound"].contains(where: { Self.file($0, in: folder) != nil }) { return folder }
            if said.stopped == .timeout { throw Failure(description: "下载超时", kind: .retryLater) }
            if let known = await why(part, said.err) { throw known }
            if !renewed, let fresh = try await tools.renewed() {
                (renewed, paths) = (true, fresh)
                continue
            }
            throw Failure(description: "视频下载工具没能下载：\(YtDlp.lastError(said.err))")
        }
    }

    private static func file(_ name: String, in folder: URL) -> URL? {
        let file = folder.appending(path: name + ".mp4")
        return FileManager.default.fileExists(atPath: file.path) ? file : nil
    }

    /// 画面、声音合成一个；HEVC 的换成苹果认的记号，不然下好了打不开
    private func join(_ made: Made) async throws -> URL {
        let target = Scratch.path("视频", ending: ".mp4")
        do {
            if let sound = made.sound { try await DashVideo.mux(video: made.picture, audio: sound, to: target) }
            else { try FileManager.default.moveItem(at: made.picture, to: target) }
            try HEVCTag.fix(target)
            return target
        } catch {
            try? FileManager.default.removeItem(at: target)
            if error is CancellationError { throw error }
            throw Failure(description: "画面和声音没合成：\(error)")
        }
    }

    /// 核对够不够长：比页面上写的短一截的是试看，不留；outcome 是说原因时最后那半句
    private func whole(_ made: URL, seconds: Int?, for outcome: String = "未保存") async throws -> URL {
        do {
            let length = try await AVURLAsset(url: made).load(.duration).seconds
            guard let seconds, length < Double(seconds) * 0.95 - 3 else { return made }
            throw Failure(description: "只能下载 \(Transcripts.stamp(length)) 的试看片段，完整视频 \(Transcripts.stamp(Double(seconds)))，\(outcome)")
        } catch {
            try? FileManager.default.removeItem(at: made)
            throw error
        }
    }

    // MARK: 为什么没下成

    /// 说得清的原因：先问哔哩哔哩这条还在不在（工具只会说它没读到），再认工具说的话；认不出是 nil
    private func why(_ part: BiliPart, _ said: String) async -> Failure? {
        switch await answer(part.id) {
        case nil: return Failure(description: "无法连接网络", kind: .retryLater)
        case -404, 62002, 62012: return Failure(description: Library.videoGone, kind: .gone)
        case 62004: return Failure(description: "视频正在审核，暂时无法下载")
        default: return Self.reason(said)
        }
    }

    static func reason(_ said: String) -> Failure? {
        let known: [(marks: [String], failure: Failure)] = [
            (["supporter-only", "premium members", "only the preview"], Failure(description: "此视频需要充电或开通大会员才能观看，无法下载")),
            (["geo-restricted", "geo restriction"], Failure(description: "哔哩哔哩限制了可观看此视频的地区，无法下载")),
            (["rate limit", "wait and try later", "HTTP Error 412", "HTTP Error 429"], Failure(description: "哔哩哔哩暂时限制下载，请稍后重试", kind: .retryLater)),
            (["log in", "login", "registered users"], Failure(description: "此视频需要登录哔哩哔哩才能观看：请在 Chrome 中登录，打开此视频后重新保存")),
            (["timed out", "Unable to connect", "Failed to resolve", "Connection re"], Failure(description: "无法连接网络", kind: .retryLater)),
        ]
        return known.first { $0.marks.contains(where: said.contains) }?.failure
    }

    /// 哔哩哔哩说这条视频怎样：0 是好好的；连不上是 nil
    private func answer(_ id: String) async -> Int64? {
        let session = URLSession(configuration: network)
        defer { session.finishTasksAndInvalidate() }
        guard let (data, _) = try? await session.data(from: api.appending(queryItems: [URLQueryItem(name: "bvid", value: id)])) else { return nil }
        return (try? JSONValue.parse(data))?["code"].int ?? 0
    }
}
