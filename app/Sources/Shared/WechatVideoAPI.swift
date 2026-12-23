import Foundation

/// 公众号原版里点了一段视频（公众号这条线第 20 张）：回播放器要的地址和尺寸；存好在资料库里的放本机那份，没存的后台去微信现取。
/// 取不到回原因（网页照它说一句，在浏览器里打开原文）。还回这段视频在资料库里叫什么、下没下（第 23 张：播放器上的下载、删除照它）。
public enum WechatVideoAPI {
    /// POST Request：这一条收藏原版里的这段视频，回 Reply
    public static let play = "/v1/items/wechat-video"
    public static let paths: Set<String> = [play]

    public struct Request: Codable, Sendable, Equatable {
        /// 收藏编号
        public var id: Int64
        /// 微信给这段视频的编号（原版里 js_mpvedio_wrapper_ 后面那段，wxv_…）
        public var video: String

        public init(id: Int64, video: String) {
            self.id = id
            self.video = video
        }
    }

    public struct Reply: Codable, Sendable, Equatable {
        /// 播放器的地址（himind://files/wxvideo/…，外框转给后台，后台去微信按段取）
        public var src: String
        public var width: Int
        public var height: Int
        /// 多少秒
        public var duration: Double
        /// 视频/ 里的文件名（单独下载、删除照它认）；核心库里还没记这段（以前存的还没补记）是 nil
        public var file: String?
        /// 下没下，和详情里的文件一样写；没记这段是 nil
        public var state: ItemDetail.Medium.State?

        public init(src: String, width: Int, height: Int, duration: Double, file: String? = nil, state: ItemDetail.Medium.State? = nil) {
            self.src = src
            self.width = width
            self.height = height
            self.duration = duration
            self.file = file
            self.state = state
        }
    }
}
