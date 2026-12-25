import Foundation

// 用 YouTube 工具里的 yt-dlp 下 YouTube 视频的几档（YouTube这条线第 08 张转写时下声音、第 09 张导出时下画面和声音），跑 JavaScript 交给 Deno。
// 先不带登录下；YouTube 说要登录（证明不是机器人）再借 Chrome 里的登录（--cookies-from-browser chrome，2026-12-17 用户在问答台选的；
// 头一回 macOS 会问能不能读「Chrome Safe Storage」），后面那几档直接带登录。
// 别的错先看一回有没有新版 yt-dlp（YouTube 常改，旧的就下不了），上回看是一小时以前的才看，换了新版再试一回（一回只换一次）。
// 下不了的说清为什么：视频没了（删了、私享了）照「原视频已不可访问」；要登录、借不到 Chrome 的登录各说一句；别的照 yt-dlp 最后那句错写。
// 几档照各自的分量合成一个 0～1；yt-dlp 怎么跑、进度怎么听、多久算卡住在 YtDlp。
struct YouTubeDownload: Sendable {
    let tools: YouTubeTools
    /// 借哪个浏览器的登录（真的是 chrome；检查里也写 chrome，假 yt-dlp 只记下参数，不碰真的 Chrome）
    let browser: String

    /// 要下的一档：yt-dlp 的 -f 写法、下到哪、占这一回进度的几成（几档加起来是 1）
    struct Part: Sendable {
        let format: String
        let file: URL
        let weight: Double
    }

    /// 照顺序下几档；what 是下的什么（「视频」「视频的声音」，错的时候照它说）。
    /// toolsProgress 是 YouTube 工具还没下好、先下工具时的进度；progress 是这几档一起下到几成
    func fetch(_ page: String, _ parts: [Part], what: String, toolsProgress: @escaping @Sendable (Double) async -> Void = { _ in },
               progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws {
        var paths = try await tools.prepare(onProgress: toolsProgress)
        var login = false
        var updated = false
        var before = 0.0
        for part in parts {
            let start = before
            let heard: @Sendable (Double) -> Void = { share in progress(min(1, start + part.weight * share)) }
            var said = await run(paths, page, part, login: login, heard: heard)
            if said.status != 0, !login, Self.wantsLogin(said.err) {
                login = true
                said = await run(paths, page, part, login: login, heard: heard)
            }
            if said.status != 0, said.stopped == nil, !updated, Self.reason(said.err).kind == .other, let fresh = try await tools.renewed() {
                updated = true
                paths = fresh
                said = await run(paths, page, part, login: login, heard: heard)
            }
            try Task.checkCancellation()
            guard said.status == 0, FileManager.default.fileExists(atPath: part.file.path) else {
                throw Self.reason(said.err).rejection(stopped: said.stopped, what: what)
            }
            before += part.weight
            progress(min(1, before))
        }
    }

    private func run(_ paths: YouTubeTools.Paths, _ page: String, _ part: Part, login: Bool, heard: @escaping @Sendable (Double) -> Void) async
        -> ProgramRun.Output {
        try? FileManager.default.removeItem(at: part.file)
        let choice = ["-f", part.format, "-o", part.file.path] + (login ? ["--cookies-from-browser", browser] : [])
        return await YtDlp.run(paths, choice, page: page, in: part.file.deletingLastPathComponent(), heard: heard)
    }

    static func wantsLogin(_ said: String) -> Bool {
        said.contains("Sign in to confirm") || said.contains("sign in to confirm") || said.contains("--cookies-from-browser or --cookies")
    }

    struct Reason {
        enum Kind { case gone, login, cookies, other }
        let kind: Kind
        let text: String

        func rejection(stopped: ProgramRun.Stop?, what: String) -> Rejection {
            if stopped == .timeout { return Rejection(status: 504, message: "下载 YouTube \(what)超时") }
            switch kind {
            case .gone: return Rejection(status: 410, message: Library.videoGone)
            case .login: return Rejection(status: 502, message: "YouTube 要求登录才能下载：请在 Chrome 里登录 YouTube 后重试")
            case .cookies: return Rejection(status: 502, message: "读不到 Chrome 里的 YouTube 登录：\(text)")
            case .other: return Rejection(status: 502, message: "YouTube 工具没能下载\(what)：\(text)")
            }
        }
    }

    /// 照 yt-dlp 说的最后那句错认是哪一种
    static func reason(_ said: String) -> Reason {
        let text = YtDlp.lastError(said)
        let gone = ["Video unavailable", "Private video", "This video has been removed", "This video is no longer available",
                    "account associated with this video has been terminated"]
        if gone.contains(where: said.contains) { return Reason(kind: .gone, text: text) }
        if said.contains("cookies") && (said.contains("Failed to decrypt") || said.contains("could not find") || said.contains("Keychain")) {
            return Reason(kind: .cookies, text: text)
        }
        if wantsLogin(said) { return Reason(kind: .login, text: text) }
        return Reason(kind: .other, text: text)
    }
}
