import Foundation

// 补下载、删掉已下载的（媒体下载第 02 张，规格 .scratch/媒体下载/spec.md 用户故事 21～30、33～40）：设置「资料库」的「下载媒体」那一组用。
// 要动哪些都写成 SettingsAPI.MediaChoice（哪些来源的图片、哪些来源的视频，待定第 59 张）。补：勾着的那几样里只记地址的，加上没下的头像，排进慢慢下（同一网站隔 1～3 秒、每 1000 个歇 500～800 秒）；能暂停、接着。
// 删：去掉勾的那几样里已经下好的，删掉文件、改回只记原地址（头像不删；单独下载的默认留着，MediaAPI）。
// 网页经外框转过来（docs/adr/0007），后台只收不带 Origin 的。网页那边照同一份写（web/src/bridge），样例在 app/Tests/Samples/WindowMessages.json。
public enum BackfillAPI {
    /// GET 补下载现在怎样，回 State
    public static let state = "/v1/downloads/backfill"
    /// POST 要补多少：正文 {"images": [来源编号], "videos": [来源编号]}，回 Plan。打开总开关、勾上一样时弹窗问「补不补」用，不改什么
    public static let plan = "/v1/downloads/backfill/plan"
    /// POST 开始补：正文 {"images": [来源编号], "videos": [来源编号]}，回 State。已经在补的接着补，新排上的加进去
    public static let start = "/v1/downloads/backfill/start"
    /// POST 暂停、接着：正文 {"paused": true|false}，回 State
    public static let pause = "/v1/downloads/backfill/pause"
    /// POST 挑中的那几样已经下好的占多少：正文 {"images": [来源编号], "videos": [来源编号]}，回 Local。关掉时弹窗写「腾出约 X」用，不改什么
    public static let local = "/v1/downloads/local"
    /// POST 删掉挑中的那几样已经下好的、改回原网址：正文 {"images": [来源编号], "videos": [来源编号], "singles": true|false}，回 Local（腾出了多少）。
    /// 单独下载的默认留着，singles 写 true 才一起删（下载与导出第 02 张）
    public static let remove = "/v1/downloads/local/remove"
    public static let paths: Set<String> = [state, plan, start, pause, local, remove]

    /// 要补的有多少、约多大、按慢速约多久补完
    public struct Plan: Codable, Sendable, Equatable {
        /// 图片（含动图、视频封面、文章插图、没下的头像）几张
        public var images: Int
        /// 视频几个
        public var videos: Int
        /// 约多大（图片按资料库里已下好的平均每张估，没下过用固定估计值）
        public var bytes: Int64
        /// 按慢速约几秒补完
        public var seconds: Int
        public init(images: Int, videos: Int, bytes: Int64, seconds: Int) {
            self.images = images
            self.videos = videos
            self.bytes = bytes
            self.seconds = seconds
        }

        public var isEmpty: Bool { images == 0 && videos == 0 }
    }

    public struct State: Codable, Sendable, Equatable {
        public enum Phase: String, Codable, Sendable {
            /// 没有在补的
            case idle
            /// 在下
            case running
            /// 在歇（每下 1000 个歇一会儿，或者网连不上时歇一会儿再试），restUntil 是最早到什么时候接着
            case resting
            /// 暂停着
            case paused
        }

        public var phase: Phase
        /// 这一轮补了几件、一共几件（一轮补完清零）
        public var done: Int
        public var total: Int
        /// 按慢速约还要几秒
        public var seconds: Int
        public var restUntil: Date?
        /// 勾着的来源里还没下的（总开关关着是 0）：设置里「还有几张图片、几个视频没下」那一行
        public var missing: Plan

        public init(phase: Phase, done: Int, total: Int, seconds: Int, restUntil: Date? = nil, missing: Plan) {
            self.phase = phase
            self.done = done
            self.total = total
            self.seconds = seconds
            self.restUntil = restUntil
            self.missing = missing
        }
    }

    /// 已经下好的（删掉时：腾出了的）占多少硬盘、几个文件（缩略图一起算）
    public struct Local: Codable, Sendable, Equatable {
        public var bytes: Int64
        public var files: Int
        /// 挑中的那几样里单独下载的（上面两个数不含它们）：几个图片和视频、占多少；没有的、删完回的不带
        public var singles: Singles?
        public init(bytes: Int64, files: Int, singles: Singles? = nil) {
            self.bytes = bytes
            self.files = files
            self.singles = singles
        }

        public struct Singles: Codable, Sendable, Equatable {
            public var bytes: Int64
            public var files: Int
            public init(bytes: Int64, files: Int) {
                self.bytes = bytes
                self.files = files
            }
        }
    }
}
