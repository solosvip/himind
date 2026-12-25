import Foundation

// 图文的详情（公众号这条线第 08 张，后台第一回真给；格式照网页早就定好的 web/src/bridge/lib/noteProtocol.ts，第 1 段第 32 张）：
// 打开一条图文时要它全部的图（带宽高）、正文、收藏时存下的评论。公众号的小绿书没有评论；小红书（小红书这条线第 02 张）有收藏时页面上显示的评论；
// 哔哩哔哩的动态、专栏（哔哩哔哩这条线第 09 张）的评论还带图、置顶、下面的回复和一共多少条；转发的动态多一份原动态（第 11 张）。
public enum NoteAPI {
    /// GET ?id=7，回 Reply；没有这一条、它不是图文是 404
    public static let path = "/v1/items/note"

    public struct Reply: Codable, Sendable, Equatable {
        public var id: Int64
        /// 正文，分行照原样
        public var text: String
        public var images: [Image]
        /// 哔哩哔哩专栏的正文（哔哩哔哩这条线第 07 张）：MD，图留在原来的位置，地址就是 images 里的 src；
        /// 有它的排成一篇文章，不排图上字下。别的图文不写
        public var body: String?
        /// 转发的动态里的原动态（哔哩哔哩这条线第 11 张）；不是转发的不写
        public var original: Original?
        public var comments: [Comment]
        /// 存的时候原网站上一共多少条评论，回复也算；平台没给、只知道存了几条的不写
        public var total: Int?
        /// 视频笔记的视频（小红书这条线第 06 张），封面是 images 的第一张；图文没有，不写
        public var video: Video?
        /// 只在备份里的图、视频（待定第 163 张，和推文详情的同一份）：图、视频打不开时盖替换图和「从备份恢复」；没有不写
        public var backup: ItemDetail.Backup?

        public init(id: Int64, text: String, images: [Image], comments: [Comment] = [], total: Int? = nil, video: Video? = nil,
                    backup: ItemDetail.Backup? = nil) {
            self.id = id
            self.text = text
            self.images = images
            self.comments = comments
            self.total = total.flatMap { $0 > 0 ? $0 : nil }
            self.video = video
            self.backup = backup
        }
    }

    /// 视频笔记的视频：放哪个地址、画面多大，资料库里叫什么、下没下（「⋯」里下载、删除、导出照它）；
    /// 转文字转到哪了（小红书这条线第 08 张，和推文详情里每个视频带的同一样：详情里的「文字稿」照它画），没转过是 nil、不写
    public struct Video: Codable, Sendable, Equatable {
        /// 窗口能放的地址：下好的是本机那一份，没下的（不下载、在下、没下成）是原网站那一档
        public var src: String
        public var width: Int
        public var height: Int
        /// 视频/ 里的文件名
        public var file: String
        public var state: ItemDetail.Medium.State
        public var transcript: ItemDetail.Transcript?
        /// 网站说这段视频没有声音（Instagram 去掉了配乐的，Instagram这条线第 07 张）：窗口写明，不给「转写」；有声音、不知道的不写
        public var silent: Bool?

        public init(src: String, width: Int, height: Int, file: String, state: ItemDetail.Medium.State, transcript: ItemDetail.Transcript? = nil,
                    silent: Bool? = nil) {
            self.src = src
            self.width = width
            self.height = height
            self.file = file
            self.state = state
            self.transcript = transcript
            self.silent = silent
        }
    }

    public struct Image: Codable, Sendable, Equatable {
        /// 窗口能读的地址：下好的是本机那一份（himind://files/item/…），没下的是原网站的
        public var src: String
        public var width: Int
        public var height: Int
        /// 图片/ 里的文件名（只在备份里的照它认是哪一张）；资料库还没记这张（刚收下）是 nil，不写
        public var file: String?
        /// 下没下（和推文详情里的一样）：打不开时替换图写「原图已不可访问」还是「本机文件已丢失」照它
        public var state: ItemDetail.Medium.State
        /// 实况图会动的那一段（小红书这条线第 07 张）；不是实况图是 nil，不写
        public var live: Live?
        /// 这一张其实是一段视频（Instagram这条线第 03 张：多张图里夹着的），这张图是它的封面；是图的不写。单独一段视频的在 Reply.video
        public var video: Video?

        public init(src: String, width: Int, height: Int, file: String? = nil, state: ItemDetail.Medium.State = .remote, live: Live? = nil,
                    video: Video? = nil) {
            self.src = src
            self.width = width
            self.height = height
            self.file = file
            self.state = state
            self.live = live
            self.video = video
        }
    }

    /// 实况图会动的那一段（一小段 MP4，存在 视频/ 里，照「下载媒体」视频那格下）：放哪个地址、资料库里叫什么、下没下
    public struct Live: Codable, Sendable, Equatable {
        /// 窗口能放的地址：下好的是本机那一份，没下的是原网站的
        public var src: String
        /// 视频/ 里的文件名；资料库还没记它（刚收下）是 nil，不写
        public var file: String?
        public var state: ItemDetail.Medium.State

        public init(src: String, file: String? = nil, state: ItemDetail.Medium.State = .remote) {
            self.src = src
            self.file = file
            self.state = state
        }
    }

    /// 转发的动态里的原动态：谁在哪天发的、标题、字、图，专栏另给照原来先后写的正文（和上面的 body 一样）；
    /// 原动态是视频、番剧、直播这些的，东西在 card。已经删了、看不到了的只有 gone
    public struct Original: Codable, Sendable, Equatable {
        public var gone: Bool?
        public var name: String
        public var avatar: String?
        public var published: String?
        /// 原动态在哪看
        public var url: String?
        public var title: String?
        public var text: String
        public var body: String?
        public var images: [Image]
        public var card: Card?

        public init(gone: Bool? = nil, name: String = "", text: String = "", images: [Image] = []) {
            self.gone = gone
            self.name = name
            self.text = text
            self.images = images
        }
    }

    /// 原动态里的那条视频、番剧、直播：封面、标题，点了打开哪；duration 是页面上写的时长（12:36），视频才有
    public struct Card: Codable, Sendable, Equatable {
        public var title: String
        public var url: String
        public var cover: Image?
        public var duration: String?

        public init(title: String, url: String, cover: Image? = nil, duration: String? = nil) {
            self.title = title
            self.url = url
            self.cover = cover
            self.duration = duration
        }
    }

    /// 收藏时存下的一条评论；byAuthor 是作者自己回的（网页那边叫 self）。
    /// 置顶、图、下面的回复、还有几条回复没存（哔哩哔哩这条线第 09 张）没有的都不写；回复里没有再下一层
    public struct Comment: Codable, Sendable, Equatable {
        public var name: String
        public var avatar: String?
        public var text: String
        /// 平台上写的时间（「1天前」），收藏那一刻存下的原样
        public var time: String
        public var likes: Int?
        public var byAuthor: Bool
        public var pinned: Bool?
        public var images: [Image]?
        public var replies: [Comment]?
        public var more: Int?

        public init(name: String, avatar: String?, text: String, time: String, likes: Int?, byAuthor: Bool, pinned: Bool = false,
                    images: [Image] = [], replies: [Comment] = [], more: Int = 0) {
            self.name = name
            self.avatar = avatar
            self.text = text
            self.time = time
            self.likes = likes
            self.byAuthor = byAuthor
            self.pinned = pinned ? true : nil
            self.images = images.isEmpty ? nil : images
            self.replies = replies.isEmpty ? nil : replies
            self.more = more > 0 ? more : nil
        }

        enum CodingKeys: String, CodingKey {
            case name, avatar, text, time, likes, pinned, images, replies, more
            case byAuthor = "self"
        }
    }
}
