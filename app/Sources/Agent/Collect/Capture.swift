import Foundation

/// 一次收件。各来源的适配器（SourceAdapter，现在只有 X）把插件交来的原始数据变成这个样子，
/// 资料库只认它，不管是哪个平台（规格「收件与处理流水线」：新增来源只加一个适配器）。
struct Capture: Sendable {
    var source: Source
    /// 这条收藏在平台上的编号（X 是对话第一条推文的编号）
    var sourceId: String
    var action: PluginProtocol.Action
    var url: String
    var authorId: String
    var authorHandle: String
    var published: Date
    /// 给文件夹起名用的正文；去掉链接、符号后没字时用 leadFallback（「图片」「视频」）
    var lead: String
    var leadFallback: String
    /// 这条收藏里每一份的编号（X 是对话里每条推文）：查「收过没有」时点其中哪个都算
    var memberIds: [String]
    /// 写进 .原始数据.json 的内容。existing 是原有的几份（重新抓取一份，认出同一对话时多份），第一次收是空数组。
    /// 各来源自己合并，资料库不需要知道里面的字段。
    var rawData: @Sendable (_ existing: [JSONValue]) -> JSONValue
    /// 照合好的原始数据写 内容.md（给 AI 读），同一趟列出 md 里引用的图片和对话里各人的头像；saved 是第一次保存的时间
    /// annotations：这条收藏文件夹里另外记的（译文、视频文字），没有是空的
    var contents: @Sendable (_ rawData: JSONValue, _ saved: Date, _ timeZone: TimeZone, _ annotations: Annotations) throws -> Contents
    /// 手机只交了链接，两个接口都没拿到内容；下一次普通保存也允许补全
    var needsCompletion = false
}

/// 一条收藏的 内容.md，和要下载的东西。图片的编号和 md 里写的是同一趟算出来的，下载照它存，两边对得上
struct Contents: Sendable {
    struct File: Sendable, Equatable {
        enum Kind: String, Sendable, CaseIterable {
            /// 图片（视频的封面也算）：转成 WebP 存
            case image
            /// X 的动图：其实是一小段 MP4，原样存；列表的缩略图取它的第一帧
            case clip
            /// 视频（媒体下载第 03 张）：MP4 原样存进 视频/，不做缩略图（列表显示它的封面）
            case video

            /// 存在这条收藏的哪个文件夹里：视频在 视频/，别的在 图片/（文件名的编号大家一起排，不会重）
            var folder: String { self == .video ? "视频" : "图片" }
            /// 存媒体的几个文件夹（图片/、视频/），各一次
            static var folders: [String] { allCases.map(\.folder).reduce(into: []) { if !$0.contains($1) { $0.append($1) } } }
        }

        /// 文件名，例如 1.webp、2.mp4（在 图片/ 还是 视频/ 看 kind）
        let name: String
        /// 下载地址；视频是自动下的那档（最接近 720p），也拿它认这个文件（用户另挑的一档另记，DownloadRecords 的 variant）
        let url: String
        let kind: Kind
        /// 列表里会显示的（第一条和它引用的推文里的），要生成缩略图
        var listed: Bool = false
        /// 不下载时（媒体下载第 01 张）列表里显示的原网站地址：图片是小一档的，动图是它的静态图；没写就用 url。
        /// Instagram 的图、视频都写带签名的那个，过没过期照它看（InsMedia.lapsed）
        var preview: String? = nil
        /// 视频：按时长和码率估的大小（字节），「要补多少」照它算；算不出是 nil
        var estimate: Int64? = nil
        /// 评论区里的（语义搜索算图片和视频画面时标成评论，搜索第 07 张）
        var comment = false
        /// 视频的封面：画面搜索不单独算它（下了的视频截帧算，没下的不算，2026-11-25 用户定）
        var poster = false
        /// 不管设置「下载媒体」勾没勾都下（和头像一样）：原地址过两周就失效的（抖音的封面带签名，抖音这条线第 02 张），
        /// 网页列表那一张（有的网站不许别处直接引用，网页这条线第 07 张）
        var always = false
        /// 实况图会动的那一段（小红书这条线第 07 张）：照视频下，画面搜索不单独算它（那张静图已经算了），不转文字
        var live = false
    }

    /// 一个人的头像：每人存一份，换了地址就是换了头像
    struct Avatar: Sendable, Equatable {
        let authorId: String
        let url: String
    }

    var text: String
    let files: [File]
    var avatars: [Avatar] = []
    var preview: ListPreview? = nil
    /// 关键词搜索要搜的字（ItemSearch）：适配器从原文里挑的，不是 内容.md 全文（那里还有链接、图片路径、评论）
    var search: String = ""
    /// 第一条翻过了（第 23 张工单）：列表那一行显示这段译文（长文是标题的译文）；没翻过是 nil
    var translatedLead: String? = nil
    /// 语义搜索切好的几段（搜索第 05 张，Passages 定怎么切）：适配器挑出正文和评论，各算一个向量
    var passages: [Passage] = []
    /// 原版.html（公众号这条线第 03 张，WechatOriginal）：有原版的来源才写；图写成 图片/<文件名>，不在本地的由资料库换成原地址（CleanHTML.linking）
    var original: String? = nil

    /// 语义搜索的一段：comment 是评论区里的（「含评论」不勾时不比它们）。
    /// media 是图片、视频画面（搜索第 07 张）：哪个文件、视频的第几秒；它的 text 不是给人看的字，是认这一段用的记号
    /// （Library.mediaKey、frameKey；切段时先空着，资料库看过文件在本机才写上，Library.downloaded）
    struct Passage: Sendable, Equatable {
        let text: String
        var comment = false
        var media: Media? = nil
        /// PDF 第几页，从 1 起（电脑上的文件第 03 张）；别的是 nil
        var page: Int? = nil
        /// 是第几张图里认出来的字（图片文字第 01 张）；作者写的、说的是 nil
        var picture: Int? = nil
    }

    /// 一张图、视频（动图也算视频）的一个画面
    struct Media: Sendable, Equatable {
        /// 动图算视频（照视频的办法截帧）
        enum Kind: Int, Sendable {
            case image = 1, video = 2

            init(_ file: File.Kind) { self = file == .image ? .image : .video }
        }
        let kind: Kind
        /// 在这条收藏文件夹里的位置，例如 图片/1.webp、视频/2.mp4、图片/3.mp4（动图）
        let path: String
        /// 视频的第几秒（每 2 秒截一张，整秒）；图片、还没截帧的视频是 nil
        var second: Int? = nil
    }
}
