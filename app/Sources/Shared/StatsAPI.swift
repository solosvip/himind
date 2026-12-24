import Foundation

// 设置「统计」那一页（统计页第 01 张，待定第 34 张）：收了多少——各时间段、各来源、最近 30 天、整理、收藏最多的作者。只读，不改任何东西。
// 都不算废纸篓里的（「整理」里废纸篓自己那一格除外）；今天、本周（周一起）、本月、今年按这台 Mac 的时区分。
// 「媒体」（第 02 张）照下载记录数各种媒体几个；各占多少不在这里，在「已用空间」（SettingsAPI.Storage.media，要把资料库挨个看一遍，慢）。
// 「AI 处理」（第 03 张）：视频文字、校对稿、翻译、语义索引各做好了几个；视频文字这几样存在收藏文件夹的隐藏文件里，后台记着上回读的，只重读改过的。
// 「占用空间」（第 04 张）在「已用空间」（SettingsAPI.Storage）里。「后台与备份」（第 05 张）这里只给后台开了多久、最近自动重启过几次；
// 插件上次来说话、备份怎样照设置里「收集」「备份」两页要的（SettingsAPI.plugin、BackupAPI），两处说的一样。
// 「知识库」（知识库第 08 张）：几个主题、条目，向 AI 提问花了多少。
// 网页那边照同一份格式写（web/src/bridge），样例在 app/Tests/Samples/WindowMessages.json，三边的小测试照它核对。
public enum StatsAPI {
    /// GET 统计，回 Stats
    public static let stats = "/v1/stats"

    public static let paths: Set<String> = [stats]
    /// 最近几天：一天一根柱子
    public static let days = 30
    /// 收藏最多的作者列几位
    public static let topAuthors = 5

    public struct Stats: Codable, Sendable, Equatable {
        public var saved: Periods
        /// 最近 30 天每天几条，从早到晚，最后一个是今天
        public var days: [Int]
        /// 收着东西的来源（只剩废纸篓里有的不列），不排顺序（网页照来源名单排）
        public var sources: [SourceCounts]
        public var tidy: Tidy
        /// 收藏最多的几位作者，多的在前；一样多的，最近存过的在前
        public var topAuthors: [TopAuthor]
        public var media: Media
        public var ai: AI
        /// 一次都没拆过是 nil（不写），页上整组不出
        public var knowledge: Knowledge?
        public var service: Service

        public init(saved: Periods, days: [Int], sources: [SourceCounts], tidy: Tidy, topAuthors: [TopAuthor], media: Media, ai: AI,
                    knowledge: Knowledge? = nil, service: Service) {
            self.saved = saved
            self.days = days
            self.sources = sources
            self.tidy = tidy
            self.topAuthors = topAuthors
            self.media = media
            self.ai = ai
            self.knowledge = knowledge
            self.service = service
        }
    }

    /// 「后台与备份」的后台那一行：这次什么时候开起来的；最近 30 天（和柱子同一段，从 29 天前零点起）卡住了自己重启过几次（RestartLog）
    public struct Service: Codable, Sendable, Equatable {
        public var startedAt: Date
        public var restarts: Int

        public init(startedAt: Date, restarts: Int) {
            self.startedAt = startedAt
            self.restarts = restarts
        }
    }

    /// 「AI 处理」，都不算废纸篓里的：转好视频文字的视频几个、合起来多少秒（每个视频照最后一段的结束算）、排着和正在转的几个、没转成的几个
    /// （只算转文字那一步，校对、翻译没成的已经转好了）；有校对稿的视频几个；翻过的收藏几条（正文翻过，或视频文字翻过）；
    /// 语义搜索开着时建好索引的几条、还差几条，没开是 nil（不写）
    public struct AI: Codable, Sendable, Equatable {
        public var transcribed: Int
        public var seconds: Int
        public var waiting: Int
        public var failed: Int
        public var proofread: Int
        public var translated: Int
        public var semantic: Semantic?

        public init(transcribed: Int, seconds: Int, waiting: Int, failed: Int, proofread: Int, translated: Int, semantic: Semantic?) {
            self.transcribed = transcribed
            self.seconds = seconds
            self.waiting = waiting
            self.failed = failed
            self.proofread = proofread
            self.translated = translated
            self.semantic = semantic
        }
    }

    /// 「知识库」：知识树上几个主题、分在几个主干下（底下还没有主题的主干不算）；几个条目、从几条收藏里拆出来的；几项等着归类。
    /// 向 AI 提问（拆解、试跑、归进知识树）一共几回、最近 30 天（和柱子同一段）几回，发出去和收回来各多少字；
    /// 接口报了多少钱（美元），一回都没报过是 nil（不写）。重拆、彻底删掉收藏，这几样都不变少
    public struct Knowledge: Codable, Sendable, Equatable {
        public var topics: Int
        public var trunks: Int
        public var entries: Int
        public var items: Int
        public var waiting: Int
        public var asks: Int
        public var recentAsks: Int
        public var sent: Int
        public var got: Int
        public var cost: Double?

        public init(topics: Int, trunks: Int, entries: Int, items: Int, waiting: Int, asks: Int, recentAsks: Int, sent: Int, got: Int, cost: Double?) {
            self.topics = topics
            self.trunks = trunks
            self.entries = entries
            self.items = items
            self.waiting = waiting
            self.asks = asks
            self.recentAsks = recentAsks
            self.sent = sent
            self.got = got
            self.cost = cost
        }
    }

    public struct Semantic: Codable, Sendable, Equatable {
        public var indexed: Int
        public var remaining: Int

        public init(indexed: Int, remaining: Int) {
            self.indexed = indexed
            self.remaining = remaining
        }
    }

    /// 「媒体」：每种一个，照 SettingsAPI.storageMedia 的顺序（图片、动图、视频、头像）；本月存好的视频几个
    public struct Media: Codable, Sendable, Equatable {
        public var kinds: [MediaCounts]
        public var videosThisMonth: Int

        public init(kinds: [MediaCounts], videosThisMonth: Int) {
            self.kinds = kinds
            self.videosThisMonth = videosThisMonth
        }
    }

    /// 一种媒体：下好了、在这台 Mac 上的几个；还没下的几个（只记了原地址的，和排着下的）；没下成的几个
    public struct MediaCounts: Codable, Sendable, Equatable {
        public var name: String
        public var stored: Int
        public var remote: Int
        public var failed: Int

        public init(name: String, stored: Int, remote: Int, failed: Int) {
            self.name = name
            self.stored = stored
            self.remote = remote
            self.failed = failed
        }
    }

    /// 今天、本周（周一起）、本月、今年、全部各几条
    public struct Periods: Codable, Sendable, Equatable {
        public var today: Int
        public var week: Int
        public var month: Int
        public var year: Int
        public var all: Int

        public init(today: Int, week: Int, month: Int, year: Int, all: Int) {
            self.today = today
            self.week = week
            self.month = month
            self.year = year
            self.all = all
        }
    }

    public struct SourceCounts: Codable, Sendable, Equatable {
        public var source: String
        public var saved: Periods

        public init(source: String, saved: Periods) {
            self.source = source
            self.saved = saved
        }
    }

    /// 未读、标星、尚未归类、废纸篓各几条，分类几个、作者几位（作者编号是空的不算）
    public struct Tidy: Codable, Sendable, Equatable {
        public var unread: Int
        public var starred: Int
        public var unsorted: Int
        public var trashed: Int
        public var categories: Int
        public var authors: Int

        public init(unread: Int, starred: Int, unsorted: Int, trashed: Int, categories: Int, authors: Int) {
            self.unread = unread
            self.starred = starred
            self.unsorted = unsorted
            self.trashed = trashed
            self.categories = categories
            self.authors = authors
        }
    }

    /// 一位作者：哪个来源的，和作者目录里的一样（count 是存了他几条）
    public struct TopAuthor: Codable, Sendable, Equatable {
        public var source: String
        public var author: AuthorAPI.Author

        public init(source: String, author: AuthorAPI.Author) {
            self.source = source
            self.author = author
        }
    }
}
