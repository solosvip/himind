import Foundation

// 单独下载、单独删除（下载与导出第 02 张，规格 .scratch/下载与导出/spec.md）：一条收藏、几条收藏，或者一条里的一个文件，下载到资料库、删除已下载的。
// 不看设置「下载媒体」的开关；单独下载的记上记号，设置里整批删时默认跳过（BackfillAPI.remove 带上 singles 才删）。
// 一条的马上下，几条一起的排进慢慢下（补下载暂停着也照下、排在补的前面）。视频的清晰度另走 VideoAPI。
// 网页经外框转过来（docs/adr/0007），后台只收不带 Origin 的。
public enum MediaAPI {
    /// POST Target：这几条现在怎样，回 State，不改什么（菜单写「下载」还是「删除已下载的」、提示条写下好了几个都照它）
    public static let state = "/v1/media/state"
    /// POST Target：下载到资料库，回排上以后的 State。没下成的再试；存好的不重下；原网站已经没有的不动。
    /// 里面有哔哩哔哩的视频、下载工具还没下过：回 YouTubeToolsAPI.needStatus，用户答应了带 "tools": true 再来一回（哔哩哔哩这条线第 06 张）
    public static let download = "/v1/media/download"
    /// POST Target：删除已下载的（还在排队的也不下了）、改回从原网站看，回 Removed 加撤销编号（TrashAPI.undo 照它撤，undoSeconds 以内能撤）
    public static let remove = "/v1/media/remove"
    public static let paths: Set<String> = [state, download, remove]

    /// 一回最多几条
    public static let maxIds = WindowAPI.maxLimit
    /// 删掉的文件先留着这么久（缓存/刚删除的媒体/），过了才真的删：撤销时原网站可能已经没有了，不能靠重下
    public static let undoSeconds = 300

    public struct Target: Codable, Sendable, Equatable {
        /// 哪几条收藏
        public var ids: [Int64]
        /// 只动这一条里的这个文件（详情里给的文件名）；不写是整条的图片和视频
        public var file: String?

        public init(ids: [Int64], file: String? = nil) {
            self.ids = ids
            self.file = file
        }
    }

    /// 图片（含动图，不含视频封面）、视频各怎样。一张图在对话里出现两次只算一个
    public struct State: Codable, Sendable, Equatable {
        public var images: Counts
        public var videos: Counts
        /// 这台 Mac 上找得到转视频格式的 ffmpeg：导出时现下的 YouTube 视频能挑 1440p、2160p（YouTubeVideoFile、VideoConverter，YouTube这条线第 10 张）；
        /// 只在 videos.exportOnly 不是 0 时说，别的时候不写
        public var converter: Bool?
        /// 有没下成的时候，为什么（几个原因不一样的写最多的那个）；没有没下成的不写
        public var reason: String?
        public init(images: Counts = Counts(), videos: Counts = Counts(), converter: Bool? = nil, reason: String? = nil) {
            self.images = images
            self.videos = videos
            self.converter = converter
            self.reason = reason
        }
    }

    public struct Counts: Codable, Sendable, Equatable {
        /// 存好的
        public var done: Int
        /// 排着、正在下的
        public var waiting: Int
        /// 没下成的
        public var failed: Int
        /// 没下的
        public var remote: Int
        /// 原网站已经没有了的
        public var gone: Int
        /// 不下进资料库、导出时才现下的（YouTube 的视频，YouTube这条线第 09 张）：菜单「导出」里照它写「视频」，「下载」「删除已下载的」不算它
        public var exportOnly: Int
        public init(done: Int = 0, waiting: Int = 0, failed: Int = 0, remote: Int = 0, gone: Int = 0, exportOnly: Int = 0) {
            self.done = done
            self.waiting = waiting
            self.failed = failed
            self.remote = remote
            self.gone = gone
            self.exportOnly = exportOnly
        }
    }

    /// 删掉了几个、占多大（视频封面算进大小，不算个数）
    public struct Removed: Codable, Sendable, Equatable {
        public var files: Int
        public var bytes: Int64
        /// 里面有原地址几天就失效的来源的（Instagram这条线第 04 张）：删了过几天就看不到了，提示条照它说；没有的不写
        public var expires: Bool?
        public init(files: Int, bytes: Int64, expires: Bool? = nil) {
            self.files = files
            self.bytes = bytes
            self.expires = expires
        }
    }
}
