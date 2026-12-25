import Foundation

// YouTube 工具（YouTube这条线第 08 张）：没有字幕的 YouTube 视频要转文字，得先下这条的声音，要两样小工具——下载工具 yt-dlp
// 和它要的跑 JavaScript 的 Deno。不打进安装包（2026-12-17 用户在问答台定）：头一回在这样的视频上点「转写」时，后台回 needStatus，
// 网页问一句「要先下载 YouTube 工具」，用户点了再带着 tools: true 重新点一回，后台排上这个视频、先下工具再转。
// 下好的放在资料库的「运行环境/YouTube 工具」，himind 每周看一回 GitHub 上有没有新版，有就自己换上（用户定的，YouTube 隔一两周改一回）。
// 哔哩哔哩的视频下到本机、导出、补下载（哔哩哔哩这条线第 06 张），没下到本机的转写（第 08 张）也用它，一样先问一句。
// 设置里那一行照 status 写：下好没有、在下到几成、两样各是哪一版、上回看新版是什么时候；点「检查更新」是 POST action: update。
// 网页经外框转过来，后台只收不带 Origin 的。样例在 app/Tests/Samples/WindowMessages.json。
public enum YouTubeToolsAPI {
    /// GET 回 Status；POST 正文 { action }，回 Status（下载、更新都是开始以后马上回，进度再 GET）
    public static let status = "/v1/youtube-tools"
    public static let paths: Set<String> = [status]

    /// 点「转写」时还没下好、请求里没写 tools: true：回这个状态和 need，网页照它问一句
    public static let needStatus = 412
    public static let need = "转写 YouTube 视频要先下载 YouTube 工具（约 80 MB），只下这一次，以后 himind 自己更新"
    /// 导出的里面有 YouTube 视频、工具还没下好、请求里没写 tools: true 时回 needStatus 和这句（YouTube这条线第 09 张，ExportAPI）
    public static let needForExport = "导出 YouTube 视频要先下载 YouTube 工具（约 80 MB），只下这一次，以后 himind 自己更新"

    /// 要下、要导出的里面有哔哩哔哩的视频（哔哩哔哩这条线第 06 张），工具还没下过、请求里没写 tools: true：回 needStatus 和这句
    public static let needForBili = "下载哔哩哔哩视频要先下载视频下载工具（约 80 MB），只下这一次，以后 himind 自己更新"

    /// 点「转写」的是没下到本机的哔哩哔哩视频，要临时下声音（第 08 张）：一样回 needStatus 和这句
    public static let needToTranscribeBili = "转写哔哩哔哩视频要先下载视频下载工具（约 80 MB），只下这一次，以后 himind 自己更新"

    /// 转写那一行在等工具下好时写的「在等谁」（ItemDetail.Transcript.waitingFor），进度照 progress 写；哔哩哔哩的写 downloadingForBili
    public static let downloading = "下载 YouTube 工具"
    public static let downloadingForBili = "下载视频下载工具"

    public enum State: String, Codable, Sendable, CaseIterable {
        /// 还没下过
        case missing
        /// 在下（头一回下、换新版都是）
        case downloading
        /// 下好了，能用
        case ready
        /// 头一回没下成（换新版没成的不算：旧的照样能用，是 ready 带 error）
        case failed
    }

    public enum Action: String, Codable, Sendable, CaseIterable {
        /// 下（设置里点「下载」；转写时后台自己下，不经这里）
        case download
        /// 现在就看有没有新版，有就换上
        case update
    }

    public struct Status: Codable, Sendable, Equatable {
        public var state: State
        /// 在下时下到几成（0 到 1）；不在下是 0
        public var progress: Double
        /// 没下成、上回换新版没成的原因；没有是 nil
        public var error: String?
        /// 下好的两样各是哪一版；没下好是 nil
        public var ytdlp: String?
        public var deno: String?
        /// 上回看 GitHub 上有没有新版是什么时候（ISO 8601）；没看过是 nil
        public var checkedAt: String?

        public init(state: State, progress: Double = 0, error: String? = nil, ytdlp: String? = nil, deno: String? = nil, checkedAt: String? = nil) {
            self.state = state
            self.progress = progress
            self.error = error
            self.ytdlp = ytdlp
            self.deno = deno
            self.checkedAt = checkedAt
        }
    }
}
