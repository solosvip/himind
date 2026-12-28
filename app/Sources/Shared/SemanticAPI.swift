import Foundation

// 按意思搜（搜索第 05 张，规格 .scratch/搜索/spec.md 用户故事 8～11、13、19）：打开了语义搜索时，搜索结果页不按时间排，
// 后台照「意思多像」和「一字不差搜到」合在一起排好一串回来（最多 maxResults 条），网页照这个顺序列，没有时间轴。
// 网页经外框转过来（WindowAPI.forwarded），后台只收不带 Origin 的 GET。网页那边照同一份写（web/src/bridge/lib/semanticProtocol.ts），样例在 app/Tests/Samples/WindowMessages.json。
public enum SemanticAPI {
    /// GET ?q=<一句话或几个词>（要写）、?source=、?category=、?author=、?from=、?to=（同 WindowAPI.items 的搜索）、
    /// ?what=text|image|video|all（搜什么，不写是 text；搜索第 07 张）、
    /// ?comments=1（含评论：评论区里的那几段也比；不写不比）、?wait=1（向量服务还没起来时等它起来再搜；不写就先回 preparing），回 Results。
    /// 没打开语义搜索（或者还一段都没算好）时照样回，只排关键词搜到的（搜图片、视频时没有关键词那一份，回空的）
    public static let path = "/v1/items/semantic"
    /// GET，回 MediaCounts：有几条收藏的图片、视频画面能搜（搜索面板「图片」「视频」后面写的数；搜索第 07 张）。
    /// 范围（?source= 等）、?comments=1 和 path 一样：数的就是这样搜时能比的那几条（废纸篓里的不算）
    public static let mediaPath = "/v1/items/semantic/media"
    public static let paths: Set<String> = [path, mediaPath]
    /// 最多回几条
    public static let maxResults = 200

    public struct Results: Codable, Sendable, Equatable {
        /// 向量服务还没起来（第一次搜要加载模型，几秒）：这一回没搜、已经叫它起来了，items 是空的；网页写「正在准备语义搜索」，再带 wait=1 问一回
        public var preparing: Bool
        /// preparing 是因为先要照新的版本单补装库（himind 升级以后头一回用；本地模型统一管理第 02 张）：true，网页写「正在更新语义搜索要用的库」；不是 nil（不写）
        public var updating: Bool?
        /// 内存不够、为这一回搜索先停下让路的后台活（「转写」，本地模型统一管理第 04 张）：网页弹提示条「可用内存较低，转写先暂停，让搜索先用」；
        /// 没谁让路（内存够、向量模型已经在内存里）是 nil（不写）
        public var paused: String?
        /// 最像的也说不准是不是，又没有一字不差搜到的：true，网页在最前面说一声；不是 nil（不写）
        public var near: Bool?
        /// 按意思没有像的，也没有一字不差搜到的，items 是空的：查过多少条；别的时候是 nil（不写）
        public var looked: Looked?
        /// 排好的，最像的在前
        public var items: [WindowAPI.Item]
        /// 和 items 一条对一条：为什么搜到它
        public var hits: [Hit]

        public init(preparing: Bool, updating: Bool? = nil, paused: String? = nil, near: Bool? = nil, looked: Looked? = nil,
                    items: [WindowAPI.Item], hits: [Hit]) {
            self.preparing = preparing
            self.updating = updating
            self.paused = paused
            self.near = near
            self.looked = looked
            self.items = items
            self.hits = hits
        }
    }

    /// 没找到时，范围里查过哪些
    public struct Looked: Codable, Sendable, Equatable {
        /// 查过几条
        public var items: Int
        /// 没有字可查的几条：图片、扫描件没认出字，或者刚存的还没处理完
        public var left: Int

        public init(items: Int, left: Int) {
            self.items = items
            self.left = left
        }
    }

    /// 搜什么：字（正文、评论里的字，默认）、下到本机的图片、视频和动图的画面、全部。
    /// 图片、视频只比画面，不并上关键词搜到的；全部是字、图片、视频、关键词各排一份名次再合起来（三种的「多像」不能直接比大小）
    public enum What: String, Codable, Sendable, CaseIterable {
        case text, image, video, all
    }

    public struct MediaCounts: Codable, Sendable, Equatable {
        public var images: Int
        public var videos: Int
        /// 范围里还排着没算完、本机有下好的图片（视频）的几条：是 0 的那种灰着时，有没算完的说「还在算」，没有才说「没下载」
        /// （只有字要算的不数：没开下载、刚导入一大批的，照样说没下载）
        public var waitingImages: Int
        public var waitingVideos: Int

        /// 两个字的名字写明下划线：后台照下划线写，测试照原样读，两边对得上
        enum CodingKeys: String, CodingKey {
            case images, videos
            case waitingImages = "waiting_images"
            case waitingVideos = "waiting_videos"
        }

        public init(images: Int, videos: Int, waitingImages: Int = 0, waitingVideos: Int = 0) {
            self.images = images
            self.videos = videos
            self.waitingImages = waitingImages
            self.waitingVideos = waitingVideos
        }
    }

    public struct Hit: Codable, Sendable, Equatable {
        public enum Part: String, Codable, Sendable {
            /// 正文（第一条和推文串、长文、引用、译文、视频文字）
            case body
            /// 评论区里的
            case comment
        }

        public var id: Int64
        /// 意思上最像的是哪一段、那一段的字；只是一字不差搜到的（这条还没算好、或者不够像排不上）没有
        public var part: Part?
        public var text: String?
        /// 一字不差搜到的（关键词搜索也搜得到它）
        public var exact: Bool
        /// 画面上最像的是哪张图、视频的第几秒（搜图片、视频、全部时；搜索第 07 张）；没比画面、或画面排不上的没有
        public var media: Media?
        /// 最像的那一段在 PDF 的第几页（电脑上的文件第 03 张），点开翻到那一页；不是分页的没有
        public var page: Int?

        public init(id: Int64, part: Part?, text: String?, exact: Bool, media: Media? = nil) {
            self.id = id
            self.part = part
            self.text = text
            self.exact = exact
            self.media = media
        }

        public struct Media: Codable, Sendable, Equatable {
            public enum Kind: String, Codable, Sendable {
                case image
                /// 视频、动图
                case video
            }

            public var kind: Kind
            /// 这条收藏里的文件名（列表那一行、详情里的图片和视频照它认，如 2.webp、3.mp4）
            public var name: String
            /// 视频的第几秒（每 2 秒截一张，是那 2 秒的开头）；图片没有
            public var second: Int?
            /// 评论区里的
            public var comment: Bool
            /// 列表那一行的第几张图就是它（视频是它的封面那张，从 0 数）；行里没有它（评论里的、推文串和引用里的、第五张以后的）是 nil
            public var tile: Int?
            /// 一张小图（列表的缩略图，没有就是原图；视频是封面）：行里没有它、或者全部来源一起搜那种一行只放一张图时用；动图没缩略图、视频没封面时没有
            public var thumb: String?

            public init(kind: Kind, name: String, second: Int?, comment: Bool, tile: Int? = nil, thumb: String? = nil) {
                self.kind = kind
                self.name = name
                self.second = second
                self.comment = comment
                self.tile = tile
                self.thumb = thumb
            }
        }
    }
}
