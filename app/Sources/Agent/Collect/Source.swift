import Foundation
import Shared

/// 一个来源：协议和核心库里的写法（"x"），资料库里的文件夹名（「X」），
/// 能把收藏里的哪种内容媒体下到资料库（设置「下载媒体」的勾选名单照它列，媒体下载第 01 张），
/// 和它的适配器（这个来源的数据怎么收、怎么读）。认同一个来源只看编号
struct Source: Sendable, Equatable {
    let id: String
    let folder: String
    /// 图片：含动图、文章插图、视频封面
    var images = false
    var videos = false
    /// 图在本机存好之前，内容.md 和原版里写原地址（公众号这条线第 04 张）：原版里还在下的、没下成的照原地址从原网站显示，不裂图；
    /// 一篇的图都不在下了再改回本地路径（Library+MediaDownload 的 relinkWhenStored）。推文照旧写本地路径，下好了就在那里
    var remoteUntilStored = false
    /// 插件用哪个编号说它：插件只认平台，同一个平台分成几个来源的（公众号的小绿书，公众号这条线第 19 张）问、存都说平台的编号；nil 就是自己的编号
    var platform: String?
    /// 视频从不下到资料库、在 himind 里在线放（YouTube，YouTube这条线第 05 张）：设置「下载媒体」里列一行写清楚，勾不了；
    /// 视频从适配器列的认（speechVideos），转写时临时下声音。视频文字是不是平台字幕和这个无关，一个视频一个视频看（Transcripts.captioned）
    var playsOnline = false
    /// 电脑上的文件：原件就在这一条文件夹里，不用下载（转文字、看画面直接读它）
    var local = false
    /// 下图时带上是从哪个网站来的（Referer），和浏览器里看那一页时一样：不少网站的图没有它就不给（普通网页，网页这条线第 02 张）
    var sendsReferer = false
    /// 图和视频的原地址几天就失效（Instagram这条线第 04 张）：不下就等于过几天没了，所以默认就下，不看设置「下载媒体」的总开关，
    /// 只看它自己那两格（Library+MediaDownload）；过了期还没下的，详情写明，补下载也不算它。网页的来源名单里也写着这一条（sourceList 的 expires）
    var expires = false
    /// 图默认就存到本机（GitHub这条线第 18 张，说明书里的图）：项目删了、没有网络时照样能看。和 expires 一样不看总开关，网页那边是 sourceList 的 keeps
    var keeps = false
    let adapter: any SourceAdapter

    /// 插件说的平台编号
    var platformId: String { platform ?? id }

    /// 内容.md 里不在本机的那几个文件（名字 → 原地址）照这个来源的写法换成要写的地址（适配器的 contentsLink）
    func contentsLinks(_ remote: [String: String]) -> [String: String] { remote.mapValues(adapter.contentsLink) }

    static let x = Source(id: "x", folder: "X", images: true, videos: true, adapter: XAdapter())
    /// 公众号文章（公众号这条线第 02 张）：图片照设置「下载媒体」下（第 04 张；占位图认得出，Placeholders）。
    /// 没下、还在下、没下成的图，原版里照原地址从微信显示，窗口不提几张没拿到、不放重试（2026-12-09 小样定）。
    /// 原版里的视频也照它下（第 23 张，2026-12-16 用户定，取代 12-15 的「点了现取，不下载」）：没下的点了去微信现取（WechatVideos）
    static let wechat = Source(id: "wechat", folder: "公众号", images: true, videos: true, remoteUntilStored: true, adapter: WechatAdapter())
    /// 公众号的小绿书（公众号这条线第 19 张，2026-12-15 用户定单独成一类、文件单独放「小绿书」）：插件照旧说 wechat，
    /// 公众号的适配器照文章种类分到这里（WechatAdapter.capture）；以前存在公众号里的，后台打开时挪过来（Library+WechatNotes）
    static let wechatNote = Source(id: "wxnote", folder: "小绿书", images: true, remoteUntilStored: true, platform: wechat.id, adapter: WechatAdapter())
    /// 小红书的笔记（小红书这条线第 02 张）：图片记不带签名的原图地址，照设置「下载媒体」下到资料库（第 03 张），不下的看的时候去取；
    /// 内容.md 里不在本机的图写小红书转好 JPG 的地址（XhsImageLink）。视频笔记的视频（第 06 张）也照「下载媒体」下，记不带签名的备用地址，不下的点了从小红书放
    static let xhs = Source(id: "xhs", folder: "小红书", images: true, videos: true, remoteUntilStored: true, adapter: XhsAdapter())
    /// 抖音的视频（抖音这条线第 02 张）：封面的原地址带签名、两周就失效，不管设置都下（DouyinContents）；视频记只带视频编号的地址，
    /// 照设置「下载媒体」下到资料库（第 03 张），不下的详情里从抖音放。图文作品（第 06 张）的图也带签名、一个月左右失效，也不管设置都下，
    /// 所以「下载媒体」里抖音只有视频那一格
    static let douyin = Source(id: "douyin", folder: "抖音", videos: true, remoteUntilStored: true, adapter: DouyinAdapter())
    /// Reddit 的帖子（Reddit这条线第 02 张）：标题、原帖、页面上显示的评论。图（第 03 张）记 i.redd.it 不带签名的原图地址，
    /// 照设置「下载媒体」下到资料库，没下的看的时候在线取、内容.md 里写原图地址；视频（第 04 张）记 v.redd.it 的视频编号，
    /// 也照「下载媒体」下（画面和声音合成一个 mp4，DashVideo），没下的在线放不过期的 HLS
    static let reddit = Source(id: "reddit", folder: "Reddit", images: true, videos: true, remoteUntilStored: true, adapter: RedditAdapter())
    /// YouTube 的视频（YouTube这条线第 03 张）：标题、频道、简介、章节、字幕（评论不存，12-17 用户定）。视频不下到资料库，在 himind 里用官方播放器在线放
    /// （12-16 用户定）；字幕当视频文字。封面不管设置都下，「下载媒体」里那一行没有可勾的，写视频在线放（第 05 张）
    static let youtube = Source(id: "youtube", folder: "YouTube", remoteUntilStored: true, playsOnline: true, adapter: YouTubeAdapter())
    /// 哔哩哔哩的视频和图文（哔哩哔哩这条线第 02 张）：视频封面、图文的第一张图不管设置都下，下图带上来路。
    /// 图文别的图照设置「下载媒体」下（第 05 张），没下的看的时候在线取；视频也照它下（第 06 张，BiliVideoFile），没下的在 himind 里放不了
    static let bili = Source(id: "bili", folder: "哔哩哔哩", images: true, videos: true, remoteUntilStored: true, sendsReferer: true, adapter: BiliAdapter())
    /// Instagram 的帖子（Instagram这条线第 02 张）：单张图、多张图、短视频。图和视频记帖子的网址加这一张的编号（InsMedia），
    /// 下的时候换成带签名的地址；带签名的几天就失效，没下的过几天在 himind 里就看不到了，所以默认就下（第 04 张）。
    /// 第一张图不管设置都下：去掉勾的，列表和详情里也还有一张封面
    static let ins = Source(id: "ins", folder: "Instagram", images: true, videos: true, remoteUntilStored: true, expires: true, adapter: InsAdapter())
    /// 普通网页（网页这条线第 02 张）：正文的图照设置「下载媒体」下，没下的看的时候从原网站取
    static let web = Source(id: "web", folder: "网页", images: true, remoteUntilStored: true, sendsReferer: true, adapter: WebAdapter())
    /// GitHub 的项目（GitHub这条线第 02 张）：资料、说明书全文、封面。封面不管设置都下，说明书里的图照设置「下载媒体」下、没下的看的时候在线取
    static let github = Source(id: "github", folder: "GitHub", images: true, remoteUntilStored: true, keeps: true, adapter: GitHubAdapter())
    /// 电脑上拖进来的三栏（电脑上的文件第 01 张）：没有作者、插件收不了、没有要下载的；哪种文件归哪一栏在 LocalKind
    static let video = Source(id: "video", folder: "视频", local: true, adapter: LocalFileAdapter())
    static let image = Source(id: "image", folder: "图片", local: true, adapter: LocalFileAdapter())
    static let file = Source(id: "file", folder: "文件", local: true, adapter: LocalFileAdapter())
    /// 这三栏在资料库里是「收藏/来源/这一条」，中间没有别的来源那一层作者（备份比对照它认路径，BackupCompare）
    static let localFolders = Set(all.filter(\.local).map(\.folder))
    /// 认得的来源。新增来源写一个适配器、在这里加一行；资料库默认照它认（检查可以另给一份，Library.init）
    static let all = [x, wechat, wechatNote, xhs, douyin, reddit, youtube, bili, ins, web, github, video, image, file]

    static func == (a: Source, b: Source) -> Bool { a.id == b.id }

    /// 评论区里的一条（删评论，第 11 张工单）
    struct Comment: Sendable, Equatable {
        let id: String
        /// 第一条的作者本人写的（「仅保留作者本人」留下它）
        let byAuthor: Bool
    }
}

/// 一个来源的采集适配器：插件交来的请求怎么收成一条、存下的 .原始数据.json 怎么读（规格「收件与处理流水线」）。
/// 资料库经它碰各来源的字段。这个来源没有的（评论、详情……）不用写，用下面的默认。
/// 例外：另挑视频清晰度现在只有 X 有，资料库照 X 的办法读（Library+Video），别的来源说「暂不支持」；哪个来源也要了，再把它挪进适配器
/// （转文字已经挪进来了：speechVideos，视频转文字第 07 张；翻译也挪进来了：translationUnits，Reddit这条线第 02 张）
protocol SourceAdapter: Sendable {
    /// 插件交来的一次收件读成资料库认的样子；缺东西、读不懂就拒收，原因写给用户看
    func capture(_ request: CollectRequest) throws(Rejection) -> Capture
    /// 照原始数据写 内容.md、列出要下载的（旧收藏重建列表、要搜的字、语义搜索、导出都照它现算）
    func contents(_ raw: JSONValue, saved: Date, timeZone: TimeZone, annotations: Annotations) throws -> Contents
    /// 这条收藏里能删的评论，按编号先后；没有评论区、原始数据读不懂是 nil
    func comments(in raw: JSONValue) -> [Source.Comment]?
    /// 原始数据里拿掉这几条评论（删评论、重新抓取时跳过删除名单里的）：只拿掉它们自己，回它们的照留
    func removing(_ ids: Set<String>, from raw: JSONValue) -> JSONValue
    /// 评论区里只留作者自己说的（AuthorOnly，读进知识库用）
    func authorOnly(_ raw: JSONValue) -> JSONValue
    /// 作者资料卡的简介：照他最近存的那条的原始数据现读；读不出来是 nil
    func bio(of author: String, in raw: JSONValue) -> String?
    /// 作者在平台上的主页（小红书的要用户编号）
    func authorURL(id: String, handle: String) -> String
    /// 打开一条时的详情：lookup 是资料库查好的（图片下好没有、译文、视频文字），avatars 照作者编号查头像地址。
    /// 这个来源还没有详情、原始数据读不懂是 nil
    func detail(_ raw: JSONValue, saved: Date, lookup: DetailLookup, avatars: ([String]) throws -> [String: String]) throws -> DetailParts?
    /// 图文的详情（NoteAPI，公众号这条线第 08 张）：全部的图、正文；这一条不是图文、原始数据读不懂是 nil
    func note(_ raw: JSONValue, id: Int64, lookup: DetailLookup) -> NoteAPI.Reply?
    /// 平台视频的详情（MediaDetail，抖音这条线第 02 张）：简介、能放的地址、画面比例；这一条不是视频、原始数据读不懂是 nil
    func media(_ raw: JSONValue, id: Int64, lookup: DetailLookup) -> MediaDetail.Video?
    /// 内容.md 里不在本机的文件写哪个地址：默认就是原地址；小红书的图加一段转成 JPG（XhsImageLink）
    func contentsLink(_ url: String) -> String
    /// 这条里能转文字的视频（视频转文字第 07 张），照 内容.md 里的先后；没有视频、原始数据读不懂是空的
    func speechVideos(in raw: JSONValue) -> [SpeechVideo]
    /// 不下进资料库、导出时才现下的视频（Source.playsOnline 的，YouTube这条线第 09 张）；没有、原始数据读不懂是 nil
    func onlineVideo(in raw: JSONValue) -> OnlineVideo?
    /// 这条自带的视频文字（YouTube、哔哩哔哩的字幕）：存、重新抓取时资料库写进 .视频文字.json；没有字幕、原始数据读不懂是空的
    func captions(in raw: JSONValue) -> [VideoCaptions]
    /// 图文详情里要用本机那份头像的人（作者编号）；网上的头像一直看得到的来源不用写
    func people(in raw: JSONValue) -> [String]
    /// 多少人存了（X 的书签、小红书和抖音的收藏）：知识库拆一条时记下来（v0.4.719）；平台没给、原始数据读不懂是 nil
    func saves(in raw: JSONValue) -> Int?
    /// 翻译（TranslateAPI）这一回要翻的几条：part 是正文那一回（TranslateAPI.Request.main）或一条评论的编号；
    /// 只列外文、有字的（翻过的也列，资料库自己跳过）。这个来源不能翻抛 400，part 说的评论不在抛 404
    func translationUnits(in raw: JSONValue, part: String) throws -> [TranslationUnit]
}

extension SourceAdapter {
    func comments(in raw: JSONValue) -> [Source.Comment]? { nil }
    func removing(_ ids: Set<String>, from raw: JSONValue) -> JSONValue { raw }
    func bio(of author: String, in raw: JSONValue) -> String? { nil }
    func detail(_ raw: JSONValue, saved: Date, lookup: DetailLookup, avatars: ([String]) throws -> [String: String]) throws -> DetailParts? { nil }
    func note(_ raw: JSONValue, id: Int64, lookup: DetailLookup) -> NoteAPI.Reply? { nil }
    func media(_ raw: JSONValue, id: Int64, lookup: DetailLookup) -> MediaDetail.Video? { nil }
    func contentsLink(_ url: String) -> String { url }
    func speechVideos(in raw: JSONValue) -> [SpeechVideo] { [] }
    func onlineVideo(in raw: JSONValue) -> OnlineVideo? { nil }
    func captions(in raw: JSONValue) -> [VideoCaptions] { [] }
    func people(in raw: JSONValue) -> [String] { [] }
    func saves(in raw: JSONValue) -> Int? { nil }
    func translationUnits(in raw: JSONValue, part: String) throws -> [TranslationUnit] {
        throw Rejection(status: 400, message: "此来源暂不支持翻译")
    }

    /// 没有另外记的译文、视频文字时
    func contents(_ raw: JSONValue, saved: Date, timeZone: TimeZone) throws -> Contents {
        try contents(raw, saved: saved, timeZone: timeZone, annotations: .none)
    }
}

/// 详情要从核心库、收藏文件夹查的（资料库查好交给适配器）：图片下好没有、译文、视频文字
struct DetailLookup: Sendable {
    struct File: Sendable {
        let state: ItemDetail.Medium.State
        let error: String?
        /// 窗口能读的地址；没下好是 nil
        let src: String?
        /// 要下的地址：视频另挑了一档的是那一档（媒体下载第 03 张），别的就是下载地址
        var url: String? = nil
        /// 视频：用户刚挑、还没下好的那一档的下载地址，和它没下成的原因
        var pick: String? = nil
        var pickError: String? = nil
    }
    /// 图片/ 里每个文件（按文件名）
    var files: [String: File] = [:]
    /// 头像下好了的人（按作者编号）的头像地址：资料库不知道这条里有哪些人，留空交给适配器，适配器照 detail 的 avatars 查好填上
    var avatars: [String: String] = [:]
    /// 翻过的（第 23 张工单，收藏文件夹里的 .译文.json）
    var translations: Translations = .none
    /// 正在翻、翻到一半停下的（收藏文件夹里的 .译文草稿.json）
    var drafts: TranslationDrafts = .none
    /// 转好的视频文字（视频转文字第 01 张，收藏文件夹里的 .视频文字.json），和排着、在转、没转成的（都按视频的地址）
    var transcripts: Transcripts = .none
    var transcribing: [String: ItemDetail.Transcript] = [:]
    /// 资料库的时区（检查里固定成上海）：详情里要写成字的时间照它写（小红书评论的日期）
    var timeZone: TimeZone = .current
    /// 资料库的「现在」：原地址过没过期照它看（Instagram）
    var now = Date()
    /// 多集的哔哩哔哩视频：窗口要看第几集（nil 是存的时候在看的），和正在下的那几集下到百分之几
    var part: Int? = nil
    var downloading: @Sendable (BiliPart) -> Int? = { _ in nil }

    /// 一条的译文：翻好存下的；没有就照草稿拼到翻到的地方（unit 是这一条要翻的几段，有草稿时才去算）
    func translation(_ id: String, _ unit: () -> TranslationUnit?) -> ItemDetail.Translation? {
        if let saved = translations[id] { return saved }
        return drafts.texts.isEmpty ? nil : unit().flatMap(drafts.shown)
    }

    /// 转文字转到哪了（video 是视频的地址，和 内容.md 里记的一样）：排着、在转、没转成的照队伍里的（以前转好过的文字照带着），
    /// 不在队伍里、转好了的是转好了；整理好的带着整理稿，排着整理、在整理、没整理成的照队伍里的（第 05 张）；
    /// 转好过的带着记下的谁转的、谁整理的、谁翻的，译文，是不是外文（待定第 29 张）。推文和抖音的视频详情都照它写
    func transcript(of video: String) -> ItemDetail.Transcript? {
        guard let job = transcribing[video] else {
            return transcripts[video] == nil ? nil : transcripts.filling(ItemDetail.Transcript(state: .done, progress: 1), video: video)
        }
        return transcripts.filling(job, video: video)
    }
}

/// 详情里适配器画的那部分：第一条、接着的串、评论（编号、地址、保存时间、内容.md 的路径由资料库填）
struct DetailParts: Sendable {
    let root: ItemDetail.Post
    var thread: [ItemDetail.Post] = []
    var comments: [ItemDetail.Comment] = []
}

/// 不下进资料库、导出时才现下的视频（YouTube，YouTube这条线第 09 张）：视频页的地址；内容.md 里嵌着它的那一行照给的地址怎么写
/// （导出时换成本地的 视频/1.mp4，没下成的换回视频页）
struct OnlineVideo: Sendable {
    let page: String
    let embed: @Sendable (String) -> String
    /// 竖着的（Shorts）：导出时挑几 p 照宽算（YouTubeVideoFile）
    var portrait = false
}
