import Foundation

extension WindowAPI {
    /// 第一条推文的配图，按正文编号排，最多四张；下载之前也有原始尺寸。
    /// thumb：下好了是本机缩略图的地址；不下载的（媒体下载第 01 张）是原网站的地址；在下、还没好是 nil。
    /// gone：原网站已经拿不到了，窗口画「原图已不可访问」，视频的封面画「原视频已不可访问」（只在拿不到时写）。
    /// video 是视频的封面（一张图，画上播放标记；媒体下载第 03 张之前视频封面也写 image）
    public struct Media: Codable, Sendable, Equatable {
        public enum Kind: String, Codable, Sendable { case image, clip, video }
        public var kind: Kind
        public var width: Int
        public var height: Int
        public var thumb: String?
        public var gone: Bool
        /// 拖进来的动图（GIF）：图片墙上写「GIF」、指到了才动
        public var moving: Bool

        public init(kind: Kind, width: Int, height: Int, thumb: String? = nil, gone: Bool = false, moving: Bool = false) {
            self.kind = kind
            self.width = width
            self.height = height
            self.thumb = thumb
            self.gone = gone
            self.moving = moving
        }

        private enum CodingKeys: String, CodingKey { case kind, width, height, thumb, gone, moving }

        public init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            self.init(kind: try values.decode(Kind.self, forKey: .kind), width: try values.decode(Int.self, forKey: .width),
                      height: try values.decode(Int.self, forKey: .height), thumb: try values.decodeIfPresent(String.self, forKey: .thumb),
                      gone: try values.decodeIfPresent(Bool.self, forKey: .gone) ?? false,
                      moving: try values.decodeIfPresent(Bool.self, forKey: .moving) ?? false)
        }

        public func encode(to encoder: any Encoder) throws {
            var values = encoder.container(keyedBy: CodingKeys.self)
            try values.encode(kind, forKey: .kind)
            try values.encode(width, forKey: .width)
            try values.encode(height, forKey: .height)
            try values.encode(thumb, forKey: .thumb)
            if gone { try values.encode(true, forKey: .gone) }
            if moving { try values.encode(true, forKey: .moving) }
        }
    }

    /// 保存或重新抓取时的互动数。未知和零不同；全未知时 Item.stats 为 nil。
    public struct Stats: Codable, Sendable, Equatable {
        public var replies: Int64?
        public var reposts: Int64?
        public var likes: Int64?
        public var views: Int64?

        public init(replies: Int64? = nil, reposts: Int64? = nil, likes: Int64? = nil, views: Int64? = nil) {
            self.replies = replies
            self.reposts = reposts
            self.likes = likes
            self.views = views
        }

        public var hasValues: Bool { replies != nil || reposts != nil || likes != nil || views != nil }
        private enum CodingKeys: String, CodingKey { case replies, reposts, likes, views }

        public func encode(to encoder: any Encoder) throws {
            var values = encoder.container(keyedBy: CodingKeys.self)
            try values.encode(replies, forKey: .replies)
            try values.encode(reposts, forKey: .reposts)
            try values.encode(likes, forKey: .likes)
            try values.encode(views, forKey: .views)
        }
    }
}
