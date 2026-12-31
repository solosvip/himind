import Foundation

// 设置页用的本地接口（第 1 段第 21 张工单）：和列表那几条一样，网页经外框转过来（docs/adr/0007），后台只收不带 Origin 的。
// 网页那边照同一份格式写（web/src/bridge），样例在 app/Tests/Samples/WindowMessages.json，三边的小测试照它核对。
// 字段名、时间的写法和列表那几条一样（WindowAPI.encoder）。
public enum SettingsAPI {
    /// GET 设置，回 Settings；PUT 改几项（正文只写要改的那几项，格式是 Change），回改好以后的 Settings
    public static let settings = "/v1/settings"
    /// GET 资料库在哪，回 Library。很快：外框「在访达中显示」也问它
    public static let library = "/v1/library"
    /// GET 资料库各部分占多少空间，回 Storage。要把资料库里的文件数一遍，大的资料库要等一会儿；
    /// POST 是「重新计算」（统计页第 04 张）：不管上回多久前数的都重数，回的一样
    public static let storage = "/v1/library/storage"
    /// GET 图片下载的情况：没下成的几张、各是什么原因、还有几张在排队，回 Downloads
    public static let downloads = "/v1/downloads"
    /// POST 没下成的都再试一次（不等下完就回），回 Downloads
    public static let retry = "/v1/downloads/retry"
    /// GET 浏览器插件上次来说话、上次存下一条是什么时候，回 Plugin
    public static let plugin = "/v1/plugin"

    /// 后台听的、外框替网页转的设置页的路
    public static let paths: Set<String> = [settings, library, storage, downloads, retry, plugin]

    /// 图片清晰度：真实质量 70～95，默认 80（规格「收件与处理流水线」：不做无损）
    public static let imageQualities = 70...95
    public static let defaultImageQuality = 80

    /// 外观（第 1 段第 37 张工单）：窗口铺哪一种纸、每种纸调到的不透明度。有哪几种纸、最透能拉到多少是网页那份名单的事
    /// （web/src/paper），后台只照原样记着：纸的名字是小写字母、数字、连字符（1～32 个），不透明度是 0～100 的整数。
    /// 没选过是白纸（2026-11-10 用户定）；没调过的纸不写，网页照名单里的默认值
    public static let defaultPaper = "white"
    public static let paperAlphas = 0...100

    /// 公众号列表怎么排（2026-12-05 用户看过小样，在设置「外观」里选）：rows 一行一篇（标题在左、小封面在右），cards 大图卡片
    /// （整幅封面在中间、标题在下，像微信的订阅号消息）。没选过是 rows
    public static let wechatLooks: Set<String> = ["rows", "cards"]
    public static let defaultWechatLook = "rows"

    /// 纸的名字写得对不对（只看写法，不看名单里有没有）
    public static func isPaperName(_ name: String) -> Bool {
        (1...32).contains(name.count) && name.allSatisfy { ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "-" }
    }

    /// 改过的快捷键写得对不对（待定第 40 张；只看写法，不看有没有这个操作、这组键能不能用）：操作是英文字母（1～32 个），
    /// 键是「ctrl+alt+shift+cmd+KeyS」这样的一串，没有快捷键的是空字；最多 100 个
    public static func isShortcuts(_ shortcuts: [String: String]) -> Bool {
        shortcuts.count <= 100 && shortcuts.allSatisfy { action, combo in
            action.wholeMatch(of: /[a-zA-Z]{1,32}/) != nil && (combo.isEmpty || combo.wholeMatch(of: /((ctrl|alt|shift|cmd)\+){0,4}[A-Za-z0-9]{1,20}/) != nil)
        }
    }

    /// 导出到的文件夹写得对不对（下载与导出「导出放哪」）：空字是「下载」文件夹；别的要是完整路径（/ 开头），最多 1024 个字，不带换行
    public static func isExportFolder(_ folder: String) -> Bool {
        folder.isEmpty || (folder.hasPrefix("/") && folder.count <= 1024 && !folder.contains(where: { $0.isNewline || $0 == "\0" }))
    }

    /// 收藏里的内容媒体（图片、动图、文章插图、视频封面、视频）下不下到资料库（媒体下载第 01 张）：总开关，加勾着的来源（来源编号，如 "x"）。
    /// 图片和视频分开勾（待定第 59 张）：images 是勾了图片的来源（动图、文章插图、视频封面跟着图片），videos 是勾了视频的来源。
    /// 真正下载要三样都成：总开关开着、这条收藏的来源勾着这一样、这个来源能下这一样（mediaSources）。头像这类固定资源不归它管，一律下载
    public struct MediaDownload: Codable, Sendable, Equatable {
        public var enabled: Bool
        public var images: [String]
        public var videos: [String]
        public init(enabled: Bool, images: [String], videos: [String]) {
            self.enabled = enabled
            self.images = images
            self.videos = videos
        }

        /// 这几个来源图片、视频都勾
        public init(enabled: Bool, sources: [String]) {
            self.init(enabled: enabled, images: sources, videos: sources)
        }

        /// 勾着的（不管总开关）；真正在下的是后台的 Library.downloading
        public var ticked: MediaChoice { MediaChoice(images: images, videos: videos) }
    }

    /// 挑了哪几个来源的图片、哪几个来源的视频（来源编号）：补下载、删掉已下载的也照它说要动哪些
    public struct MediaChoice: Codable, Sendable, Equatable {
        public var images: [String]
        public var videos: [String]
        public init(images: [String] = [], videos: [String] = []) {
            self.images = images
            self.videos = videos
        }

        public var isEmpty: Bool { images.isEmpty && videos.isEmpty }

        /// 去掉另一份里有的（改了设置以后，哪些不下了、哪些开始下了）
        public func subtracting(_ other: MediaChoice) -> MediaChoice {
            MediaChoice(images: images.filter { !other.images.contains($0) }, videos: videos.filter { !other.videos.contains($0) })
        }
    }

    /// 勾选名单里的一个来源能下什么（来源的名字、图标在网页的来源名单里）。两样都不能的列着、勾不了，写「暂时下不了」；
    /// online：视频不下、在 himind 里在线放的（YouTube，YouTube这条线第 05 张），写这个不写「暂时下不了」；不是的不写这个字段
    public struct MediaSource: Codable, Sendable, Equatable {
        public var id: String
        public var images: Bool
        public var videos: Bool
        public var online: Bool
        public init(id: String, images: Bool, videos: Bool, online: Bool = false) {
            self.id = id
            self.images = images
            self.videos = videos
            self.online = online
        }

        private enum CodingKeys: String, CodingKey { case id, images, videos, online }

        public init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            id = try values.decode(String.self, forKey: .id)
            images = try values.decode(Bool.self, forKey: .images)
            videos = try values.decode(Bool.self, forKey: .videos)
            online = try values.decodeIfPresent(Bool.self, forKey: .online) ?? false
        }

        public func encode(to encoder: any Encoder) throws {
            var values = encoder.container(keyedBy: CodingKeys.self)
            try values.encode(id, forKey: .id)
            try values.encode(images, forKey: .images)
            try values.encode(videos, forKey: .videos)
            if online { try values.encode(true, forKey: .online) }
        }

        public var downloadable: Bool { images || videos }
    }

    public struct Settings: Codable, Sendable, Equatable {
        public var imageQuality: Int
        /// 滑块的两头（imageQualities）
        public var imageQualityMin: Int
        public var imageQualityMax: Int
        /// 每档质量存出来约是原图的几分之几，从 imageQualityMin 排到 imageQualityMax（ImageSizes 量的一张固定的表）
        public var imageRatios: [Double]
        /// 窗口铺的纸（defaultPaper、isPaperName）
        public var paper: String
        /// 调过的纸各调到多少：纸的名字 → 不透明度
        public var paperAlpha: [String: Int]
        /// 收藏里的图片和视频下不下（MediaDownload）
        public var mediaDownload: MediaDownload
        /// 勾选名单：后台照各来源的采集适配器列（Library.mediaSources）
        public var mediaSources: [MediaSource]
        /// 设置里露不露「高级」那一页（待定第 37 张）：按 ⌥⌘, 打开过就一直露着，点「隐藏高级设置」收回去
        public var advanced: Bool
        /// 改过的快捷键（待定第 40 张）：操作 → 键（「alt+cmd+KeyS」），没有快捷键的是空字。有哪些操作、默认是什么键是网页那份键表（web/src/shortcuts），后台只照原样记
        public var shortcuts: [String: String]
        /// 导出放哪（下载与导出，2026-12-05 用户看定的小样）：exportAsk 是每次询问；exportFolder 是导出到的文件夹，空字是「下载」。
        /// 每次询问时它是上次选的文件夹，选文件夹的面板从它打开。只是这台电脑上的一个路径：换了电脑、移动硬盘拔了，外框找不到就退回「下载」
        public var exportAsk: Bool
        public var exportFolder: String
        /// 公众号列表怎么排（wechatLooks）
        public var wechatLook: String
        /// 公众号自动保存（公众号这条线第 05 张）：开着时插件在 Chrome 里一打开公众号文章就存，关着时文章页上只有保存按钮；默认关
        public var wechatAutoSave: Bool
        /// 收件箱里的推文自动保存（第 17 张）：开着时从收件箱在 Chrome 里打开的推文插件一打开就存，在 X 上平常浏览的不存；默认关
        public var inboxTweetAutoSave: Bool
        /// 小红书自动保存（小红书这条线第 04 张）：开着时插件在 Chrome 里一点开小红书笔记就存，关着时点笔记下面那一排的按钮才存；默认关
        public var xhsAutoSave: Bool
        /// 抖音自动保存（抖音这条线第 04 张）：开着时插件在 Chrome 里一点开抖音视频就存（推荐页往下刷，刷到的每一条都存），关着时点按钮才存；默认关
        public var douyinAutoSave: Bool
        /// Reddit 自动保存（Reddit这条线第 05 张）：开着时插件在 Chrome 里一打开 Reddit 帖子就存（帖子页、列表里点开浮着的那一层），列表里刷过的不存；默认关
        public var redditAutoSave: Bool
        /// YouTube 自动保存（YouTube这条线第 06 张）：开着时插件在 Chrome 里一打开 YouTube 视频就存（Shorts 往下刷到的每一条都存）；默认关
        public var youtubeAutoSave: Bool
        /// 哔哩哔哩自动保存（哔哩哔哩这条线第 10 张）：开着时插件在 Chrome 里一打开哔哩哔哩的视频、动态、专栏就存（自动连播到的下一个也存），封面上路过的不存；默认关
        public var biliAutoSave: Bool
        /// Instagram 自动保存（Instagram这条线第 06 张）：开着时插件在 Chrome 里一点开 Instagram 的帖子就存（短视频往下刷，刷到的每一条都存），首页刷过去的不存；默认关
        public var insAutoSave: Bool
        /// 普通网页右下角的小圆钮出不出现（网页这条线第 04 张），默认出现；webDotHidden 是在网页上右键关掉了的那几个网站（域名），后关的在前
        public var webDot: Bool
        public var webDotHidden: [String]
        /// 图片照画面自动归类（图片页第 02 张），默认开着；用的是语义搜索的模型，没开语义搜索时不归
        public var photoFiling: Bool
        /// 自动做的几样各开着没有（Automatic 的名字 → 开着）
        public var automatic: [String: Bool]

        public init(imageQuality: Int, imageRatios: [Double], paper: String = SettingsAPI.defaultPaper, paperAlpha: [String: Int] = [:],
                    mediaDownload: MediaDownload = MediaDownload(enabled: false, sources: []), mediaSources: [MediaSource] = [], advanced: Bool = false,
                    shortcuts: [String: String] = [:], exportAsk: Bool = false, exportFolder: String = "", wechatLook: String = SettingsAPI.defaultWechatLook,
                    wechatAutoSave: Bool = false, inboxTweetAutoSave: Bool = false, xhsAutoSave: Bool = false, douyinAutoSave: Bool = false,
                    redditAutoSave: Bool = false, youtubeAutoSave: Bool = false, biliAutoSave: Bool = false, insAutoSave: Bool = false,
                    webDot: Bool = true, webDotHidden: [String] = [], photoFiling: Bool = true, automatic: [String: Bool] = [:]) {
            self.imageQuality = imageQuality
            imageQualityMin = SettingsAPI.imageQualities.lowerBound
            imageQualityMax = SettingsAPI.imageQualities.upperBound
            self.imageRatios = imageRatios
            self.paper = paper
            self.paperAlpha = paperAlpha
            self.mediaDownload = mediaDownload
            self.mediaSources = mediaSources
            self.advanced = advanced
            self.shortcuts = shortcuts
            self.exportAsk = exportAsk
            self.exportFolder = exportFolder
            self.wechatLook = wechatLook
            self.wechatAutoSave = wechatAutoSave
            self.inboxTweetAutoSave = inboxTweetAutoSave
            self.xhsAutoSave = xhsAutoSave
            self.douyinAutoSave = douyinAutoSave
            self.redditAutoSave = redditAutoSave
            self.youtubeAutoSave = youtubeAutoSave
            self.biliAutoSave = biliAutoSave
            self.insAutoSave = insAutoSave
            self.webDot = webDot
            self.webDotHidden = webDotHidden
            self.photoFiling = photoFiling
            self.automatic = automatic
        }
    }

    /// PUT 时要改的几项；不改的不写。paperAlpha 只写这回调了的那几种纸，和记着的合在一起，别的纸不动
    public struct Change: Codable, Sendable, Equatable {
        public var imageQuality: Int?
        public var paper: String?
        public var paperAlpha: [String: Int]?
        /// 整个换掉（总开关和勾着的来源一起写）
        public var mediaDownload: MediaDownload?
        public var advanced: Bool?
        /// 改过的快捷键整个换掉
        public var shortcuts: [String: String]?
        /// 导出放哪：每次询问、导出到的文件夹（空字是「下载」）
        public var exportAsk: Bool?
        public var exportFolder: String?
        /// 公众号列表怎么排（wechatLooks）
        public var wechatLook: String?
        /// 公众号自动保存、收件箱里的推文自动保存、小红书自动保存、抖音自动保存、Reddit 自动保存、YouTube 自动保存、哔哩哔哩自动保存、Instagram 自动保存
        public var wechatAutoSave: Bool?
        public var inboxTweetAutoSave: Bool?
        public var xhsAutoSave: Bool?
        public var douyinAutoSave: Bool?
        public var redditAutoSave: Bool?
        public var youtubeAutoSave: Bool?
        public var biliAutoSave: Bool?
        public var insAutoSave: Bool?
        /// 普通网页的小圆钮出不出现；webDotRestore 是要恢复的那一个网站。不整个换掉名单：设置页开着时网页上又关了一个，换掉会把它丢了
        public var webDot: Bool?
        public var webDotRestore: String?
        /// 图片照画面自动归类
        public var photoFiling: Bool?
        /// 自动做的几样里要改的那几个，不写的不动
        public var automatic: [String: Bool]?

        public init(imageQuality: Int? = nil, paper: String? = nil, paperAlpha: [String: Int]? = nil, mediaDownload: MediaDownload? = nil, advanced: Bool? = nil,
                    shortcuts: [String: String]? = nil, exportAsk: Bool? = nil, exportFolder: String? = nil, wechatLook: String? = nil,
                    wechatAutoSave: Bool? = nil, inboxTweetAutoSave: Bool? = nil, xhsAutoSave: Bool? = nil, douyinAutoSave: Bool? = nil,
                    redditAutoSave: Bool? = nil, youtubeAutoSave: Bool? = nil, biliAutoSave: Bool? = nil, insAutoSave: Bool? = nil,
                    webDot: Bool? = nil, webDotRestore: String? = nil, photoFiling: Bool? = nil, automatic: [String: Bool]? = nil) {
            self.imageQuality = imageQuality
            self.paper = paper
            self.paperAlpha = paperAlpha
            self.mediaDownload = mediaDownload
            self.advanced = advanced
            self.shortcuts = shortcuts
            self.exportAsk = exportAsk
            self.exportFolder = exportFolder
            self.wechatLook = wechatLook
            self.wechatAutoSave = wechatAutoSave
            self.inboxTweetAutoSave = inboxTweetAutoSave
            self.xhsAutoSave = xhsAutoSave
            self.douyinAutoSave = douyinAutoSave
            self.redditAutoSave = redditAutoSave
            self.youtubeAutoSave = youtubeAutoSave
            self.biliAutoSave = biliAutoSave
            self.insAutoSave = insAutoSave
            self.webDot = webDot
            self.webDotRestore = webDotRestore
            self.photoFiling = photoFiling
            self.automatic = automatic
        }
    }

    public struct Library: Codable, Sendable, Equatable {
        /// 资料库文件夹的完整路径
        public var path: String
        public init(path: String) { self.path = path }
    }

    /// 「已用空间」里媒体分开数的几种，照这个顺序（Storage.media）
    public static let storageMedia = ["image", "clip", "video", "avatar"]

    public struct Storage: Codable, Sendable, Equatable {
        /// 资料库最外层的几部分，顺序固定：items 收藏、database 数据库、cache 缓存、models 模型、runtimes 运行环境、
        /// other 不在这几部分里的（资料库最外层别的文件）。按占硬盘的大小算，和访达「显示简介」里的「磁盘上」一样；
        /// 本地模型下载库的缓存算在 runtimes 里，和运行环境共用的同一份只算一次（待定第 60 张），cache 里不算它
        public var parts: [Part]
        public var total: Int64
        /// 收藏里的媒体各占多少（设置「统计」的「媒体」，统计页第 02 张），算在 items 里面，顺序固定：image 图片（含文章插图、视频封面）、
        /// clip 动图、video 视频、avatar 头像。照文件放在哪认：收藏文件夹的 图片/ 里是图片（.mp4 是动图），视频/ 里是视频，来源的 .头像/ 里是头像。
        /// 上回数时还没分开数的（升级前记下的）是空的
        public var media: [Part]
        /// 语义搜索索引占多少（设置「统计」的「占用空间」，统计页第 04 张），算在 database 里面；没建过是 0。上回数时还没分开数的（升级前记下的）是 nil
        public var semanticIndex: Int64?
        /// 资料库所在的那块盘还剩多少（和访达「显示简介」的「可用」一样，算上系统能腾出来的）：每回要时现读、不跟着记；读不出来是 nil
        public var free: Int64?
        /// 什么时候数的（还一回都没数过是 nil，这时 parts 是空的；第 1 段第 46 张）
        public var measuredAt: Date?
        /// 正在重数：先给的是上回数的，数完再要就是新的（设置页这时隔一会儿再要一回）
        public var measuring: Bool

        public struct Part: Codable, Sendable, Equatable {
            public var name: String
            public var bytes: Int64
            public init(name: String, bytes: Int64) {
                self.name = name
                self.bytes = bytes
            }
        }

        public init(parts: [Part], media: [Part] = [], semanticIndex: Int64? = nil, measuredAt: Date? = nil, measuring: Bool = false) {
            self.parts = parts
            self.media = media
            self.semanticIndex = semanticIndex
            total = parts.reduce(0) { $0 + $1.bytes }
            self.measuredAt = measuredAt
            self.measuring = measuring
        }
    }

    public struct Downloads: Codable, Sendable, Equatable {
        /// 没下成的一共几张（图片、动图、头像都算）
        public var failed: Int
        /// 各是什么原因、各几张，张数多的在前
        public var reasons: [Reason]
        /// 还在排队等下的
        public var waiting: Int
        /// 下载工人正在干活（点了「重试」以后，等它停下来才算试完）
        public var busy: Bool

        public struct Reason: Codable, Sendable, Equatable {
            public var reason: String
            public var count: Int
            public init(reason: String, count: Int) {
                self.reason = reason
                self.count = count
            }
        }

        public init(failed: Int, reasons: [Reason], waiting: Int, busy: Bool) {
            self.failed = failed
            self.reasons = reasons
            self.waiting = waiting
            self.busy = busy
        }
    }

    public struct Plugin: Codable, Sendable, Equatable {
        /// 插件上次来和后台说话（查蓝勾、存东西都算）；从没来过不写
        public var seenAt: Date?
        /// 插件上次存下（或重新抓取）一条；从没存过不写
        public var savedAt: Date?
        /// Chrome 里的插件是哪一版：插件报到时说的（插件跟着himind走第 02 张）；没报到过（旧插件不报到）不写
        public var version: String?
        /// himind 应用里带的那份插件是哪一版（PluginHome）；开发时直接跑、没打包的不写
        public var bundled: String?
        /// Chrome 里的插件为了 himind 带的新版重新加载过、读到的还是旧的（插件不是从 himind 的文件夹装的，第 03 张）；
        /// 只在是的时候写 true
        public var stuck: Bool?
        public init(seenAt: Date?, savedAt: Date?, version: String? = nil, bundled: String? = nil, stuck: Bool? = nil) {
            self.seenAt = seenAt
            self.savedAt = savedAt
            self.version = version
            self.bundled = bundled
            self.stuck = stuck
        }
    }
}
