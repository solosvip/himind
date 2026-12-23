import Foundation

/// 详情里视频上的下载按钮（媒体下载第 03 张，规格用户故事 43～45）：挑一档就马上下，下好换掉原来那份，资料库里一个视频只留一份。
/// 不看设置「下载媒体」的开关：用户自己点的，关着也下。
public enum VideoAPI {
    /// POST VideoAPI.Request：这个视频下这一档，回这个视频现在的样子（ItemDetail.Medium.Video，在下）
    public static let download = "/v1/items/video"
    public static let paths: Set<String> = [download]

    public struct Request: Codable, Sendable, Equatable {
        /// 收藏编号
        public var id: Int64
        /// 视频/ 里的文件名（详情里 video.file）
        public var file: String
        /// 要几 p（详情里 qualities 的 lines）
        public var lines: Int

        public init(id: Int64, file: String, lines: Int) {
            self.id = id
            self.file = file
            self.lines = lines
        }
    }
}
