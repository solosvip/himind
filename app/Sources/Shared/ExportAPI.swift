import Foundation

// 导出整条收藏（媒体下载第 04 张，规格 .scratch/媒体下载/spec.md 用户故事 48～57）：每条收藏的菜单里「导出」下的三样——
// 导出全部媒体、另存为 MD、另存为 HTML。网页先叫外框弹面板选导出到哪个文件夹，再经外框交给后台；后台只收不带 Origin 的。
// 每条导成选的文件夹下的一个文件夹（名字和资料库里那条的文件夹一样，重名加「 2」「 3」，不覆盖）；本地有的复制，没有的从原网站下，
// 都不写回资料库，收藏本身一个字节不改。一次只导一批：几条一起导时要从网上下的照「慢慢下」的速度（同一网站隔 1～3 秒），能取消。
// 导出一个视频的一档（下载与导出第 04 张，视频上右键、播放器「⋯」的「导出视频 ▸」）也走这里：format 是 video，导成选的文件夹里一个 MP4；
// 资料库里存着的正好是这一档的原样拷，不是的从 X 取那一档，取来的不放进资料库。
// YouTube 的视频不下进资料库（YouTube这条线第 09 张）：导出整条时用 YouTube 工具现下一份（最高 1080p 的 mp4），和别的视频一样放进 视频/。
// YouTube 工具还没下好、请求里没写 tools: true 时回 YouTubeToolsAPI.needStatus，网页问一句，答应了带 tools: true 再开始一回；
// 现下的时候 step 写在下什么、到几成（先下工具的也写），任务条照它写。
// 网页那边照同一份写（web/src/bridge），样例在 app/Tests/Samples/WindowMessages.json。
public enum ExportAPI {
    /// GET 导出现在怎样，回 State
    public static let state = "/v1/exports"
    /// POST 开始导出：正文是 Request，回 State。不在了的收藏照样开始，记进 failures；ids 是空的、文件夹不在、不是文件夹、在资料库里面 400；
    /// format 是 video 时 ids 不是一条、没写 video、名字里有「/」也 400；正在导 409
    public static let start = "/v1/exports/start"
    /// POST 取消：等正在导的那条收完尾再回 State（没写完的删掉，刚好写完的算导好的），已经导好的留着；没在导 409
    public static let cancel = "/v1/exports/cancel"
    public static let paths: Set<String> = [state, start, cancel]

    /// 导成什么：只要图片视频、一个 MD 加图片视频、一个 HTML 加图片视频；video 是一个视频的一档（Request.video 说哪个、哪档）
    public enum Format: String, Codable, Sendable, CaseIterable {
        case media
        case markdown
        case html
        case video
    }

    /// 导出一个视频的一档
    public struct Video: Codable, Sendable, Equatable {
        /// 视频/ 里的文件名（详情里 video.file）
        public var file: String
        /// 要几 p（详情里 qualities 的 lines）；公众号原版里的视频只有一档，写 0、不看它（公众号这条线第 23 张）
        public var lines: Int
        /// 导成的文件名，不带 .mp4（网页照导出图片的起：「@账号 发布日期」）；重名的加「 2」「 3」
        public var name: String

        public init(file: String, lines: Int, name: String) {
            self.file = file
            self.lines = lines
            self.name = name
        }
    }

    public struct Request: Codable, Sendable, Equatable {
        /// 要导的收藏，照这个顺序导
        public var ids: [Int64]
        public var format: Format
        /// 导到哪个文件夹（照设置里的导出放哪，完整路径）：每条在它里面建一个文件夹；导一个视频的直接放进去
        public var folder: String
        /// format 是 video 时导哪个视频的哪一档
        public var video: Video?
        /// 用户答应了先下 YouTube 工具（导的里面有 YouTube 视频、工具还没下好时才看它）
        public var tools: Bool?
        /// 导出时现下的 YouTube 视频要几 p（「导出 ▸ 视频 ▸」下一级挑的，YouTube这条线第 10 张）；不写照 1080，没有这么清楚的挑不超过它里最清楚的
        public var lines: Int?

        public init(ids: [Int64], format: Format, folder: String, video: Video? = nil, tools: Bool? = nil, lines: Int? = nil) {
            self.ids = ids
            self.format = format
            self.folder = folder
            self.video = video
            self.tools = tools
            self.lines = lines
        }
    }

    public struct State: Codable, Sendable, Equatable {
        public enum Phase: String, Codable, Sendable {
            /// 这回开后台以后还没导过
            case idle
            case running
            case done
            /// 用户取消了：导好的那几条留着
            case cancelled
        }

        public var phase: Phase
        public var format: Format?
        /// 导到的那个文件夹（选的那个）
        public var folder: String?
        /// 一共几条、已经过了几条（导好的加没导成的，进度照它画）
        public var total: Int
        public var done: Int
        /// 原网站已经拿不到的图片视频几个（MD、HTML 里留着原地址）
        public var missing: Int
        /// 导好的每条的文件夹（完整路径，照导的顺序）：一条时导完在访达里显示它；导一个视频的是那个 MP4
        public var saved: [String]
        /// 哪几条没导成、为什么（收藏不在了、写不进文件夹；视频原网站没有了、连不上）；都成了是空的
        public var failures: [String]
        /// 正在下的要等一会儿的那一样（YouTube 工具、YouTube 视频）和到几成；没在下是 nil
        public var step: Step?

        public init(phase: Phase, format: Format? = nil, folder: String? = nil, total: Int = 0, done: Int = 0, missing: Int = 0,
                    saved: [String] = [], failures: [String] = [], step: Step? = nil) {
            self.phase = phase
            self.format = format
            self.folder = folder
            self.total = total
            self.done = done
            self.missing = missing
            self.saved = saved
            self.failures = failures
            self.step = step
        }
    }

    /// 导一条时现下的那一样：what 是 tools（先下 YouTube 工具）、video（YouTube 视频）或 convert（1080p 以上的转格式，第 10 张），progress 是 0～1
    public struct Step: Codable, Sendable, Equatable {
        public enum What: String, Codable, Sendable, CaseIterable {
            case tools
            case video
            case convert
        }

        public var what: What
        public var progress: Double

        public init(what: What, progress: Double) {
            self.what = what
            self.progress = progress
        }
    }
}
