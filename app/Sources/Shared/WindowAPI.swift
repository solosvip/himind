import Foundation

// 窗口用的本地接口（规格「本地接口」）：网页不直接连后台，经外框转过来（docs/adr/0007）。
// 外框只认这里列的路；后台照这里的格式回话。网页那边照同一份格式写（web/src/bridge），两边的样例在检查里对着。
public enum WindowAPI {
    /// GET，按保存时间从新到旧取一段（规格「列表与规模」：几十万条也不一次全读出来），回 Page。
    /// ?limit=50（1～maxLimit）、?source=x（只要这个来源的；不写是全部）；位置最多写一个：
    ///   不写：最新的一段；before=<编号>：比这一条早的；after=<编号>：比这一条晚、挨着它的；
    ///   around=<编号>：以这一条为中心（两头不够时另一头多取）；until=<毫秒>：这一刻以前存的（时间轴跳到某一段）
    /// ?filter=unread|starred：只要未读的、标星的（Filter；不写是全部）；?category=<编号>：只要这个分类里的（CategoryAPI），?category=none：尚未归类，一个分类都没进的（待定第 31 张）；
    /// ?author=<作者编号>：只要这个作者的（AuthorAPI，要和 source 一起写），作者页按发布时间从新到旧排，until 也是发布时间
    /// ?trash=1：只要废纸篓里的（TrashAPI，第 15 张工单）；不写是不在废纸篓里的。?archived=1：只要归档的
    /// 搜索（第 18 张工单）：?q=<词>（几个词用空格隔开，都要有）、?from=<毫秒>&to=<毫秒>（收藏时间从 from 含、到 to 不含，可以只写一头）；
    /// 搜索结果照样按保存时间从新到旧（写了 author 也是）。写了 q 时回话里不写 total（一共几条另外用 counts 数，不挡第一屏）
    public static let items = "/v1/items"
    /// GET，按编号再要几条（后台说它们变了）：?ids=7,9。已经没有了的不在回话里，回 Items
    public static let lookup = "/v1/items/lookup"
    /// GET，时间轴用：一共几条、最早和最近存的是什么时候，和每段时间里各存了几条：
    /// ?edges=<毫秒>,<毫秒>,…（从早到晚，相邻两个夹一段，含前不含后；不写只回一共几条）、?source=x、?filter=、?category=、?author=、?q=、?from=、?to=（同 items），回 Counts；
    /// 作者页数的是发布时间（写了 q 是搜索结果，数的是保存时间）
    public static let counts = "/v1/items/counts"
    /// 一段最多几条：网页一次最多装 3000 条（规格「列表与规模」）
    public static let maxLimit = 3000
    /// 时间轴一次最多分几段
    public static let maxSegments = 1000
    /// GET，等后台有新东西：?after=<上次的 seq>&instance=<上次的 instance>。没有新东西时最多等 holdSeconds 再回一个空的
    public static let events = "/v1/events"
    public static let holdSeconds = 20.0

    /// 后台听的窗口的路
    public static let paths: Set<String> = Set([items, lookup, counts, events, ItemDetail.path, ContentPaths.path, SavedArticle.path, NoteAPI.path,
                                                MediaDetail.path, RelatedAPI.path])
        .union(SemanticAPI.paths)
    /// 网页经外框能要的：列表那几条（连同 内容.md 在哪，ContentPaths）、标记（MarkAPI）、分类（CategoryAPI）、作者（AuthorAPI）、
    /// 废纸篓和撤销（TrashAPI）、删评论（CommentAPI）、自动放分类没问通的（FilingAPI）、图里的字（PictureAPI），
    /// 和设置页的（SettingsAPI、AIModelAPI、PhoneAPI、TelegramAPI、BackupAPI、RestoreAPI、导入旧推文 ImportAPI、从 HiGitHub 导入 HiGitHubAPI、
    /// GitHub 项目介绍 ProjectIntroAPI、重新整理 ProjectReworkAPI、GitHub 首页 ProjectHomeAPI、补下载 BackfillAPI），
    /// 还有翻译（TranslateAPI）、视频另下一档（VideoAPI）、单独下载和删除（MediaAPI）、导出（ExportAPI）、视频转文字（TranscribeAPI）、本地模型（LocalModelAPI）
    /// 和给本机其他程序用（ModelSharingAPI）、给其他 AI 看（ReadingAPI）、「开始使用」清单（StartAPI）、按意思搜（SemanticAPI）、设置的「统计」（StatsAPI）。推送由外框自己去等，插件的收件网页碰不到
    public static let forwarded: Set<String> = Set([items, lookup, counts, ItemDetail.path, ContentPaths.path, SavedArticle.path, NoteAPI.path,
                                                    MediaDetail.path, RelatedAPI.path])
        .union(MarkAPI.paths).union(CategoryAPI.paths).union(KnowledgeAPI.paths).union(KnowledgeAPI.extracts)
        .union(AuthorAPI.paths).union(TrashAPI.paths).union(CommentAPI.paths).union(FilingAPI.paths).union(ReasonAPI.paths)
        .union(FindAPI.paths).union(PictureAPI.paths)
        .union(SettingsAPI.paths).union(AIModelAPI.paths).union(ChatGPTAPI.paths)
        .union(TranslateAPI.paths).union(PhoneAPI.paths).union(TelegramAPI.paths).union(GitHubStarsAPI.paths)
        .union(BackupAPI.paths).union(TidyAPI.paths).union(RestoreAPI.paths)
        .union(ImportAPI.paths).union(HiGitHubAPI.paths).union(ProjectIntroAPI.paths).union(ProjectReworkAPI.paths)
        .union(ProjectHomeAPI.paths).union(ProjectTagsAPI.paths).union(ProjectCoverAPI.paths)
        .union(BackfillAPI.paths).union(VideoAPI.paths).union(WechatVideoAPI.paths)
        .union(MediaAPI.paths).union(ExportAPI.paths).union(TranscribeAPI.paths)
        .union(LocalModelAPI.paths).union(ModelSharingAPI.paths).union(ReadingAPI.paths)
        .union(StartAPI.paths).union(SemanticAPI.paths).union(TypesetStyleAPI.paths)
        .union(StatsAPI.paths).union(YouTubeToolsAPI.paths).union(LocalFilesAPI.forwarded).union(PromptAPI.forwarded)
        .union(AssistantAPI.paths.subtracting([ReportAPI.place]))

    /// 列表、时间轴只要哪一类（MarkAPI）
    public enum Filter: String, Codable, Sendable, CaseIterable {
        case unread, starred
    }

    /// 列表里的一条
    public struct Item: Codable, Sendable, Equatable {
        public var id: Int64
        public var source: String
        /// 来源里这一条的平台编号：知识库认收藏用「来源/编号」（拆、看拆出了什么）。没有时不写
        public var sourceId: String? = nil
        public var url: String
        /// 作者编号（AuthorAPI，点名字去作者页）；只存了链接、还不知道是谁的是空的
        public var authorId: String
        public var authorHandle: String
        public var authorName: String
        public var avatar: String?
        public var media: [Media]
        public var stats: Stats?
        /// 列表里显示的正文（X 是第一条的全文，长文是标题）
        public var lead: String
        public var savedAt: Date
        public var publishedAt: Date
        /// 只有链接、内容还没拿到；插件补全后为 false
        public var needsCompletion: Bool
        /// 读过没有、标没标星（MarkAPI）
        public var read: Bool
        public var starred: Bool
        /// 在哪几个分类里（编号，照侧栏的顺序；CategoryAPI）
        public var categories: [Int64]
        /// 上面这些里哪几个是 AI 放的（快速决策和技能第 12 张，FilingAPI）：详情的胶囊带小标记。没有时不写
        public var aiCategories: [Int64] = []
        /// 一个分类都没进、AI 又拿不准的（快速决策和技能第 13 张）：可能是哪几个分类，把握大的在前，最多两个。没有时不写
        public var maybeCategories: [Int64] = []
        /// 为什么收：记着哪几个原因，照原因表的顺序（快速决策和技能第 14 张，ReasonAPI）；没有时不写
        public var reasons: [Int64] = []
        /// 在废纸篓里（TrashAPI，第 15 张工单）：只在是的时候写（不在废纸篓里的一条和原来一字不差）
        public var trashed: Bool
        /// 归档了、为什么（TrashAPI.Why，GitHub这条线第 14 张）；这时 trashed 也是 true。没归档的不写
        public var archived: TrashAPI.Why? = nil
        /// 用户标了不给其他 AI 看（知识库第 07 张）：只在是的时候写
        public var withheld: Bool = false
        /// 第一条翻过了（第 23 张工单）：lead 是译文，行上标「译」；只在是的时候写
        public var translated: Bool
        /// 关键词搜索的结果里：搜到的那句（待定第 44 张，ItemSearch.snippet）；列表那一行上看不到搜到的词时，网页在行下面露出它。不搜、没有时不写
        public var snippet: String?
        /// 文章的摘要（公众号这条线第 02 张；列表那一行标题下的两行），标题是 lead、封面是 media 的第一张；推文没有，不写
        public var summary: String?
        /// 图文（公众号的小绿书，第 08 张）有几张图：窗口照它把这一条当图文画（详情要 NoteAPI）；别的不写
        public var noteCount: Int? = nil
        /// 视频笔记（小红书这条线第 06 张）多长：「0:15」，卡片右下角照它写；别的、不知道的不写
        public var duration: String? = nil
        /// 作者后面写的那一小格：Reddit 是版块（r/…，Reddit这条线第 02 张），GitHub 是项目用的编程语言（GitHub这条线第 02 张）；别的不写
        public var place: String? = nil
        /// 电脑上的文件（第 01 张）原来叫什么、什么类型、多大：卡片、行上写「MOV · 12 MB」；别的不写
        public var file: File? = nil

        public init(id: Int64, source: String, url: String, authorHandle: String, lead: String, savedAt: Date, publishedAt: Date,
                    authorId: String = "", authorName: String? = nil, avatar: String? = nil, media: [Media] = [], stats: Stats? = nil,
                    needsCompletion: Bool = false, read: Bool = false, starred: Bool = false, categories: [Int64] = [], trashed: Bool = false, translated: Bool = false,
                    snippet: String? = nil, summary: String? = nil) {
            self.id = id
            self.source = source
            self.url = url
            self.authorId = authorId
            self.authorHandle = authorHandle
            self.authorName = authorName ?? authorHandle
            self.avatar = avatar
            self.media = media
            self.stats = stats
            self.lead = lead
            self.savedAt = savedAt
            self.publishedAt = publishedAt
            self.needsCompletion = needsCompletion
            self.read = read
            self.starred = starred
            self.categories = categories
            self.trashed = trashed
            self.translated = translated
            self.snippet = snippet
            self.summary = summary
        }

        private enum CodingKeys: String, CodingKey {
            case id, source, url, authorId, authorHandle, authorName, avatar, media, stats, lead, savedAt, publishedAt, needsCompletion, read, starred, categories, trashed, translated
            case snippet, summary, aiCategories, maybeCategories, reasons, noteCount, duration, place, file, sourceId, archived, withheld
        }

        private enum EncodingKeys: String, CodingKey {
            case id, source, url, avatar, media, stats, lead, read, starred, categories, trashed, translated, snippet, summary, reasons
            case duration, place, file, archived, withheld
            case authorId = "author_id", authorHandle = "author_handle", authorName = "author_name"
            case savedAt = "saved_at", publishedAt = "published_at"
            case needsCompletion = "needs_completion", aiCategories = "ai_categories", maybeCategories = "maybe_categories"
            case noteCount = "note_count", sourceId = "source_id"
        }

        public init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            self.init(id: try values.decode(Int64.self, forKey: .id), source: try values.decode(String.self, forKey: .source),
                      url: try values.decode(String.self, forKey: .url), authorHandle: try values.decode(String.self, forKey: .authorHandle),
                      lead: try values.decode(String.self, forKey: .lead), savedAt: try values.decode(Date.self, forKey: .savedAt),
                      publishedAt: try values.decode(Date.self, forKey: .publishedAt),
                      authorId: try values.decodeIfPresent(String.self, forKey: .authorId) ?? "",
                      authorName: try values.decodeIfPresent(String.self, forKey: .authorName),
                      avatar: try values.decodeIfPresent(String.self, forKey: .avatar),
                      media: try values.decodeIfPresent([Media].self, forKey: .media) ?? [],
                      stats: try values.decodeIfPresent(Stats.self, forKey: .stats),
                      needsCompletion: try values.decodeIfPresent(Bool.self, forKey: .needsCompletion) ?? false,
                      read: try values.decodeIfPresent(Bool.self, forKey: .read) ?? false,
                      starred: try values.decodeIfPresent(Bool.self, forKey: .starred) ?? false,
                      categories: try values.decodeIfPresent([Int64].self, forKey: .categories) ?? [],
                      trashed: try values.decodeIfPresent(Bool.self, forKey: .trashed) ?? false,
                      translated: try values.decodeIfPresent(Bool.self, forKey: .translated) ?? false,
                      snippet: try values.decodeIfPresent(String.self, forKey: .snippet),
                      summary: try values.decodeIfPresent(String.self, forKey: .summary))
            aiCategories = try values.decodeIfPresent([Int64].self, forKey: .aiCategories) ?? []
            maybeCategories = try values.decodeIfPresent([Int64].self, forKey: .maybeCategories) ?? []
            noteCount = try values.decodeIfPresent(Int.self, forKey: .noteCount)
            duration = try values.decodeIfPresent(String.self, forKey: .duration)
            place = try values.decodeIfPresent(String.self, forKey: .place)
            file = try values.decodeIfPresent(File.self, forKey: .file)
            reasons = try values.decodeIfPresent([Int64].self, forKey: .reasons) ?? []
            sourceId = try values.decodeIfPresent(String.self, forKey: .sourceId)
            archived = try values.decodeIfPresent(TrashAPI.Why.self, forKey: .archived)
            withheld = try values.decodeIfPresent(Bool.self, forKey: .withheld) ?? false
        }

        public func encode(to encoder: any Encoder) throws {
            var values = encoder.container(keyedBy: EncodingKeys.self)
            try values.encode(id, forKey: .id)
            try values.encode(source, forKey: .source)
            if let sourceId { try values.encode(sourceId, forKey: .sourceId) }
            try values.encode(url, forKey: .url)
            try values.encode(authorId, forKey: .authorId)
            try values.encode(authorHandle, forKey: .authorHandle)
            try values.encode(authorName, forKey: .authorName)
            try values.encode(avatar, forKey: .avatar)
            try values.encode(media, forKey: .media)
            try values.encode(stats, forKey: .stats)
            try values.encode(lead, forKey: .lead)
            try values.encode(savedAt, forKey: .savedAt)
            try values.encode(publishedAt, forKey: .publishedAt)
            try values.encode(needsCompletion, forKey: .needsCompletion)
            try values.encode(read, forKey: .read)
            try values.encode(starred, forKey: .starred)
            try values.encode(categories, forKey: .categories)
            if !aiCategories.isEmpty { try values.encode(aiCategories, forKey: .aiCategories) }
            if !maybeCategories.isEmpty { try values.encode(maybeCategories, forKey: .maybeCategories) }
            if !reasons.isEmpty { try values.encode(reasons, forKey: .reasons) }
            if trashed { try values.encode(true, forKey: .trashed) }
            if let archived { try values.encode(archived, forKey: .archived) }
            if withheld { try values.encode(true, forKey: .withheld) }
            if translated { try values.encode(true, forKey: .translated) }
            if let snippet { try values.encode(snippet, forKey: .snippet) }
            if let summary { try values.encode(summary, forKey: .summary) }
            if let noteCount { try values.encode(noteCount, forKey: .noteCount) }
            if let duration { try values.encode(duration, forKey: .duration) }
            if let place { try values.encode(place, forKey: .place) }
            if let file { try values.encode(file, forKey: .file) }
        }
    }

    /// 电脑上的文件那一条的原文件
    public struct File: Codable, Sendable, Equatable {
        public var name: String
        /// 「MOV」「PDF」
        public var ext: String
        /// 「12 MB」，和访达一样按 1000 进位
        public var size: String
        /// PDF 有几页；别的不写
        public var pages: Int?
        /// MD 正文第一句；别的不写
        public var summary: String?

        public init(name: String, ext: String, size: String, pages: Int? = nil, summary: String? = nil) {
            self.name = name
            self.ext = ext
            self.size = size
            self.pages = pages
            self.summary = summary
        }
    }

    public struct Items: Codable, Sendable, Equatable {
        public var items: [Item]
        public init(items: [Item]) { self.items = items }
    }

    /// 列表里的一段
    public struct Page: Codable, Sendable, Equatable {
        public var items: [Item]
        /// 这一段第一条在整张列表里排第几（从 0 数）；这一段是空的，是它该在的位置
        public var start: Int
        /// 整张列表一共几条；搜索时不数（nil，回话里不写），另外用 counts 数
        public var total: Int?

        public init(items: [Item], start: Int, total: Int?) {
            self.items = items
            self.start = start
            self.total = total
        }
    }

    /// 时间轴用的条数
    public struct Counts: Codable, Sendable, Equatable {
        public var total: Int
        /// 最近、最早存的那条是什么时候存的；一条都没有时不写
        public var newest: Date?
        public var oldest: Date?
        /// edges 夹出来的每一段里各几条，和 edges 的顺序一样（从早到晚）
        public var counts: [Int]

        public init(total: Int, newest: Date?, oldest: Date?, counts: [Int]) {
            self.total = total
            self.newest = newest
            self.oldest = oldest
            self.counts = counts
        }
    }

    /// 推送：后台这次开起来以后的第几回变化
    public struct Events: Codable, Sendable, Equatable {
        /// 后台这次开起来的编号。和上次的不一样，就是后台重启过，窗口全部重取
        public var instance: String
        public var seq: Int
        /// after 以后变了的收藏；nil 是记不全了（太久没来问、后台重启过），全部重取
        public var changed: [Int64]?
        /// 分类名单也变了，再要一遍；没变不写
        public var categories: Bool?
        /// 知识库动到的几页（主题、条目、方向各自的号）：开着知识库那几页的照它重取；没变不写
        public var knowledge: [String]?
        /// 提示词变了的几条（新的、改了的、没有了的）；空的是只有在来的那几条走到别处了。都没变不写
        public var prompts: [Int64]?
        /// 和助手说的话变了：说了一句、答完了、停下、新对话（AssistantAPI）；没变不写
        public var assistant: Bool?
        /// 后台的进程号：窗口一连上就知道，后台卡住时信号发给谁（旧后台不说）。只给外框用，不转给网页
        public var pid: Int32?

        public init(instance: String, seq: Int, changed: [Int64]?, categories: Bool? = nil, knowledge: [String]? = nil, prompts: [Int64]? = nil,
                    assistant: Bool? = nil, pid: Int32? = nil) {
            self.instance = instance
            self.seq = seq
            self.changed = changed
            self.categories = categories
            self.knowledge = knowledge
            self.prompts = prompts
            self.assistant = assistant
            self.pid = pid
        }
    }

    /// 字段名用下划线，时间是 ISO 8601（设置等窗口接口也复用，保留默认转换）。
    public static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    /// 列表字段名已由类型明写，避免 3000 条带多图的回话逐个转换字段名。
    public static var listEncoder: JSONEncoder {
        let encoder = self.encoder
        encoder.keyEncodingStrategy = .useDefaultKeys
        return encoder
    }

    public static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
