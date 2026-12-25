import Foundation

// 视频的详情（抖音这条线第 02 张，后台第一回真给；格式照网页早就定好的 web/src/bridge/lib/mediaProtocol.ts，第 1 段第 33 张）：
// 打开一条平台视频时要它的简介、能放的地址、画面比例；资料库记着的视频（抖音）还带它转文字转到哪了（抖音这条线第 07 张：
// 排着、在转、没转成、转好的文字，和推文详情里每个视频带的是同一样，ItemDetail.Transcript）。PDF 和 MD 那两种这一段后台还不给，网页读成空的。
// 只在备份里的视频（待定第 163 张）带着 backup，和图文详情一样。
public enum MediaDetail {
    /// GET ?id=7，回 Video；没有这一条、它不是视频是 404。多集的哔哩哔哩视频要看第 3 集写 &part=3，不写（没有这一集）是存的时候在看的
    public static let path = "/v1/items/media"

    public struct Size: Codable, Sendable, Equatable {
        public var width: Int
        public var height: Int

        public init(width: Int, height: Int) {
            self.width = width
            self.height = height
        }
    }

    /// 没有文字稿的哔哩哔哩视频，存的时候为什么没带来字幕（哔哩哔哩这条线第 08 张）；真没有字幕的不写
    public enum Uncaptioned: String, Codable, Sendable, CaseIterable {
        /// 网页没登录：登录后重新保存能带上
        case login
        /// 没读到：重新保存再试
        case unread
        /// 在封面上存的、手机发来 himind 自己去收的（第 10 张）、存的时候在看另一集的：没打开过这一集
        case unopened
    }

    /// 多集的哔哩哔哩视频里的一集（哔哩哔哩这条线第 07 张）
    public struct Part: Codable, Sendable, Equatable {
        /// 第几集，从 1 起
        public var page: Int
        public var title: String
        /// 在 视频/ 里叫什么：下载、转写、导出照它说是哪一集
        public var file: String
        /// 多长；不知道是 nil，不写
        public var seconds: Int?
        /// 下没下；没登记成文件的也是 remote
        public var state: ItemDetail.Medium.State
        public var error: String?
        /// 正在下的下到百分之几；还不知道一共多大是 nil，不写
        public var progress: Int?

        public init(page: Int, title: String, file: String, seconds: Int?, state: ItemDetail.Medium.State, error: String? = nil, progress: Int? = nil) {
            self.page = page
            self.title = title
            self.file = file
            self.seconds = seconds
            self.state = state
            self.error = error
            self.progress = progress
        }
    }

    /// 保存那一刻平台上写的数（哔哩哔哩）；没读到的是 nil，不写
    public struct Counts: Codable, Sendable, Equatable {
        public var views: Int?
        public var likes: Int?
        public var coins: Int?
        public var favorites: Int?

        public init(views: Int? = nil, likes: Int? = nil, coins: Int? = nil, favorites: Int? = nil) {
            self.views = views
            self.likes = likes
            self.coins = coins
            self.favorites = favorites
        }
    }

    public struct Video: Codable, Sendable, Equatable {
        public var kind = "video"
        public var id: Int64
        /// 简介（作者写的文字里标题后面那些）；没有是空的，不写
        public var summary: String
        /// 窗口能放的地址：下好的是本机那一份，没下的是原网站的；不下、要在嵌着的官方播放器里放的（YouTube）写空字
        public var play: String
        /// 嵌着放的地址（YouTube这条线第 05 张）：YouTube 视频是后台给的本机中转页（YouTubeEmbed），窗口在播放区嵌它、里面是 YouTube 官方的播放器；
        /// 作者不许在别处放的、别的视频是 nil，不写（窗口放封面、点了交给浏览器）
        public var embed: String?
        /// 没下到本机时点封面马上放的地址（哔哩哔哩这条线第 07 张）：哔哩哔哩官方的播放器（BiliEmbed），点了才嵌；别的视频、原视频没有了的是 nil，不写
        public var player: String?
        /// 画面的宽高；不知道是 nil，不写
        public var ratio: Size?
        /// 视频在收藏文件夹 视频/ 里叫什么、下没下（抖音这条线第 03 张：详情的「⋯」、右键菜单照它写单独下载、删除已下载的）；
        /// 本机的视频文件、不知道的是 nil，不写
        public var file: String?
        public var state: ItemDetail.Medium.State?
        /// 没下成的原因（哔哩哔哩没下到本机就放不了，得说清为什么）；别的时候是 nil，不写
        public var error: String?
        /// 正在下的下到百分之几（哔哩哔哩）；还不知道、别的时候是 nil，不写
        public var progress: Int?
        /// 多集的哔哩哔哩视频：上面说的是第几集，和一共有哪几集；只有一集的是 nil，不写
        public var page: Int?
        public var parts: [Part]?
        /// 简介下面那一行数字；别的来源是 nil，不写
        public var counts: Counts?
        /// 转文字转到哪了（抖音这条线第 07 张）；没转过、不是资料库记着的视频是 nil，不写
        public var transcript: ItemDetail.Transcript?
        public var uncaptioned: Uncaptioned?
        /// 这一集自己的网页地址（多集的哔哩哔哩视频，第 2 集起）：在浏览器里打开、跳到某一秒照它；和这条收藏的地址一样的是 nil，不写
        public var link: String?
        /// 只在备份里的视频、封面（待定第 163 张，和推文详情、图文详情同一份）：打不开的盖替换图和「从备份恢复」；没有是 nil，不写
        public var backup: ItemDetail.Backup?
        public init(id: Int64, summary: String, play: String, embed: String? = nil, ratio: Size?, file: String? = nil,
                    state: ItemDetail.Medium.State? = nil, error: String? = nil, transcript: ItemDetail.Transcript? = nil,
                    uncaptioned: Uncaptioned? = nil, link: String? = nil) {
            self.id = id
            self.summary = summary
            self.play = play
            self.embed = embed
            self.ratio = ratio
            self.file = file
            self.state = state
            self.error = error
            self.transcript = transcript
            self.uncaptioned = uncaptioned
            self.link = link
        }

        private enum CodingKeys: String, CodingKey {
            case kind, id, summary, play, embed, player, ratio, file, state, error, progress, page, parts, counts, transcript, uncaptioned, link, backup
        }

        public init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            kind = try values.decode(String.self, forKey: .kind)
            id = try values.decode(Int64.self, forKey: .id)
            summary = try values.decodeIfPresent(String.self, forKey: .summary) ?? ""
            play = try values.decode(String.self, forKey: .play)
            embed = try values.decodeIfPresent(String.self, forKey: .embed)
            player = try values.decodeIfPresent(String.self, forKey: .player)
            ratio = try values.decodeIfPresent(Size.self, forKey: .ratio)
            file = try values.decodeIfPresent(String.self, forKey: .file)
            state = try values.decodeIfPresent(ItemDetail.Medium.State.self, forKey: .state)
            error = try values.decodeIfPresent(String.self, forKey: .error)
            progress = try values.decodeIfPresent(Int.self, forKey: .progress)
            page = try values.decodeIfPresent(Int.self, forKey: .page)
            parts = try values.decodeIfPresent([Part].self, forKey: .parts)
            counts = try values.decodeIfPresent(Counts.self, forKey: .counts)
            transcript = try values.decodeIfPresent(ItemDetail.Transcript.self, forKey: .transcript)
            uncaptioned = try values.decodeIfPresent(Uncaptioned.self, forKey: .uncaptioned)
            link = try values.decodeIfPresent(String.self, forKey: .link)
            backup = try values.decodeIfPresent(ItemDetail.Backup.self, forKey: .backup)
        }

        public func encode(to encoder: any Encoder) throws {
            var values = encoder.container(keyedBy: CodingKeys.self)
            try values.encode(kind, forKey: .kind)
            try values.encode(id, forKey: .id)
            if !summary.isEmpty { try values.encode(summary, forKey: .summary) }
            try values.encode(play, forKey: .play)
            try values.encodeIfPresent(embed, forKey: .embed)
            try values.encodeIfPresent(player, forKey: .player)
            try values.encodeIfPresent(ratio, forKey: .ratio)
            try values.encodeIfPresent(file, forKey: .file)
            try values.encodeIfPresent(state, forKey: .state)
            try values.encodeIfPresent(error, forKey: .error)
            try values.encodeIfPresent(progress, forKey: .progress)
            try values.encodeIfPresent(page, forKey: .page)
            try values.encodeIfPresent(parts, forKey: .parts)
            try values.encodeIfPresent(counts, forKey: .counts)
            try values.encodeIfPresent(transcript, forKey: .transcript)
            try values.encodeIfPresent(uncaptioned, forKey: .uncaptioned)
            try values.encodeIfPresent(link, forKey: .link)
            try values.encodeIfPresent(backup, forKey: .backup)
        }
    }

    /// 电脑上的「文件」的详情（第 03 张）：同一个地址，PDF 给能直接显示的地址和页数，MD（和以后的 Word、纯文本）给要排版的 Markdown
    public struct Document: Codable, Sendable, Equatable {
        /// "pdf" 或 "md"
        public var kind: String
        public var id: Int64
        /// PDF 原文件的地址（himind://files/local/…）
        public var view: String?
        /// PDF 有几页，数不出来的（加了密码）写 0
        public var pageCount: Int?
        /// MD 的正文
        public var text: String?
        /// 搜不到里面的字之类，写给用户看的一句话
        public var trouble: String?
        /// 原件只在备份里（丢了、坏了）：详情里写「本机文件已丢失」、给「从备份恢复」；没有不写
        public var backup: ItemDetail.Backup?

        public init(id: Int64, pdf view: String, pages: Int, trouble: String?) {
            kind = "pdf"
            self.id = id
            self.view = view
            pageCount = pages
            self.trouble = trouble
        }

        public init(id: Int64, markdown text: String, trouble: String?) {
            kind = "md"
            self.id = id
            self.text = text
            self.trouble = trouble
        }
    }
}
