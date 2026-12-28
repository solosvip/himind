import Foundation

// 提示词（提示词第 01 张，docs/adr/0027）：从收藏里圈出来的，一条自己存一份，收藏删了也在。窗口打开这一页时一次全要走，搜索、条数都在窗口里算。
// 网页经外框转过来，后台只收不带 Origin 的。网页那边照同一份写（web/src/bridge/lib/promptsProtocol.ts），样例在 app/Tests/Samples/WindowMessages.json。
// 字里的位置（at、length）从 0 数、按 UTF-16 算，和网页里字符串的下标一样。
public enum PromptAPI {
    /// GET 全部提示词和分类，回 Reply。写了 ?ids=1,2 只给这几条的（已经没有了的不在里面），空着就一条都不给；分类、在来的每回都给
    public static let prompts = "/v1/prompts"
    /// POST 标星、去掉星：正文 Starring，回 MarkAPI.Marked。没有这一条的 404
    public static let star = "/v1/prompts/star"
    /// POST 没整理成的收藏都从头再来，停住的接着做，回 MarkAPI.Marked（哪几条收藏）
    public static let retry = "/v1/prompts/retry"
    /// POST 把这条收藏里的提示词圈出来（以前圈过的重来一遍）：正文 Pick，回 Gathering。没选模型 428，没有这一条、不能整理的来源 404
    public static let gather = "/v1/prompts/gather"
    /// GET ?id= 这条收藏圈到哪了，回 Gathering；没圈过的 404
    public static let gathering = "/v1/prompts/gathering"
    /// POST 试跑：拿一条收藏圈圈看，回它一路上说了什么；或者只问有没有提示词，回答了几成。什么都不存。正文和回话见后台的 PromptTrial，窗口不用
    public static let trial = "/v1/prompts/try"
    public static let paths: Set<String> = [prompts, star, retry, gather, gathering, trial]
    /// 窗口用得到的，外框转给后台
    public static let forwarded: Set<String> = [prompts, star, retry, gather, gathering]

    /// 拿去做什么
    public enum Kind: String, Codable, Sendable, CaseIterable { case image, video, text }

    public struct Reply: Codable, Sendable, Equatable {
        public var categories: [Category]
        /// 新存的在前；一条收藏里的几条照原文的先后
        public var prompts: [Prompt]
        /// 还没整理完的收藏，后排上的在前；做完的不在里面
        public var coming: [Coming]
        /// 整队停住了：为什么。没停不写
        public var stopped: String?
        /// 没给「整理提示词」选模型；选了的不写
        public var unset: Bool?
        /// 没给「自动归类」选模型：新存的不会自己认出来，要用户一条条点「整理提示词」；选了的不写
        public var manual: Bool?

        public init(categories: [Category], prompts: [Prompt], coming: [Coming] = [], stopped: String? = nil, unset: Bool? = nil, manual: Bool? = nil) {
            self.categories = categories
            self.prompts = prompts
            self.coming = coming
            self.stopped = stopped
            self.unset = unset
            self.manual = manual
        }
    }

    /// 一条还没整理完的收藏：标题、封面窗口照编号去收藏里要
    public struct Coming: Codable, Sendable, Equatable {
        public var item: Int64
        /// 不会是 done
        public var phase: Gathering.Phase
        public var problem: String?

        public init(item: Int64, phase: Gathering.Phase, problem: String? = nil) {
            self.item = item
            self.phase = phase
            self.problem = problem
        }
    }

    public struct Category: Codable, Sendable, Equatable {
        public var id: Int64
        public var kind: Kind
        public var name: String

        public init(id: Int64, kind: Kind, name: String) {
            self.id = id
            self.kind = kind
            self.name = name
        }
    }

    public struct Prompt: Codable, Sendable, Equatable {
        public var id: Int64
        public var kind: Kind
        public var category: Int64
        public var title: String
        /// 它做什么，一句话；只有文字类有
        public var line: String?
        /// 原文，一字不改
        public var text: String
        /// 作者自己给的另一种文字的那份；没给的不写
        public var translation: String?
        /// 原文写明的模型；没写明的不写
        public var model: String?
        /// 要自己配几张参考图：0 不用，-1 要、没说几张
        public var references: Int
        /// 原文里留给人换的那几处
        public var slots: [Span]
        /// 写明了时间段的
        public var segments: [Segment]
        public var media: [Medium]
        /// 从哪条收藏来；收藏删了的不写
        public var item: Int64?
        /// 来源的编号（x、wechat……）
        public var source: String
        public var author: String
        public var handle: String?
        public var url: String
        public var published: Date?
        public var saved: Date
        public var starred: Bool
        /// 字不是作者打的，是从图里认、从视频里听来的：可能有错字。作者打的不写
        public var heard: Heard?
        /// 在资料库「提示词」里的文件夹叫什么
        public var folder: String

        public init(id: Int64, kind: Kind, category: Int64, title: String, line: String? = nil, text: String, translation: String? = nil,
                    model: String? = nil, references: Int = 0, slots: [Span] = [], segments: [Segment] = [], media: [Medium] = [], item: Int64? = nil,
                    source: String, author: String, handle: String? = nil, url: String, published: Date? = nil, saved: Date, starred: Bool = false,
                    heard: Heard? = nil, folder: String) {
            self.id = id
            self.kind = kind
            self.category = category
            self.title = title
            self.line = line
            self.text = text
            self.translation = translation
            self.model = model
            self.references = references
            self.slots = slots
            self.segments = segments
            self.media = media
            self.item = item
            self.source = source
            self.author = author
            self.handle = handle
            self.url = url
            self.published = published
            self.saved = saved
            self.starred = starred
            self.heard = heard
            self.folder = folder
        }
    }

    public enum Heard: String, Codable, Sendable { case picture, video }

    public struct Span: Codable, Sendable, Hashable {
        public var at: Int
        public var length: Int

        public init(at: Int, length: Int) {
            self.at = at
            self.length = length
        }
    }

    /// 从第几秒到第几秒，写的是字里的哪一截
    public struct Segment: Codable, Sendable, Equatable {
        public var start: Double
        public var end: Double
        public var at: Int
        public var length: Int

        public init(start: Double, end: Double, at: Int, length: Int) {
            self.start = start
            self.end = end
            self.at = at
            self.length = length
        }
    }

    public struct Medium: Codable, Sendable, Equatable {
        /// cover 是视频的封面：紧跟在它那段视频后面，前面没有视频的是那段没拿到、只有封面；reference 是作者喂给 AI 的参考图
        public enum Role: String, Codable, Sendable { case image, video, cover, reference }

        public var role: Role
        /// 在这条提示词文件夹里的名字；还没下下来的不写
        public var file: String?
        /// 原网站的地址
        public var url: String
        public var width: Int?
        public var height: Int?
        public var seconds: Double?
        /// 窗口从哪个地址读它（ListImage.prompt）；还没下下来的不写
        public var src: String?
        /// 墙上用的小图；视频、还没下下来的没有
        public var small: Small?
        /// 视频摊成胶片要的一格格画面，从头到尾；还没下下来的、不是视频的没有
        public var frames: [Frame]?

        public init(role: Role, file: String? = nil, url: String, width: Int? = nil, height: Int? = nil, seconds: Double? = nil,
                    src: String? = nil, small: Small? = nil, frames: [Frame]? = nil) {
            self.role = role
            self.file = file
            self.url = url
            self.width = width
            self.height = height
            self.seconds = seconds
            self.src = src
            self.small = small
            self.frames = frames
        }
    }

    /// 视频里的一张画面：是第几秒左右的，从哪个地址读（ListImage.frame）
    public struct Frame: Codable, Sendable, Equatable {
        public var at: Double
        public var src: String

        public init(at: Double, src: String) {
            self.at = at
            self.src = src
        }
    }

    /// 缩小了的一张：图自己带的整圈白边裁掉了。宽、高是裁完以后的那块在原图里多大，墙照它的比例排
    public struct Small: Codable, Sendable, Equatable {
        public var src: String
        public var width: Int
        public var height: Int

        public init(src: String, width: Int, height: Int) {
            self.src = src
            self.width = width
            self.height = height
        }
    }

    public struct Starring: Codable, Sendable, Equatable {
        public var id: Int64
        public var starred: Bool

        public init(id: Int64, starred: Bool) {
            self.id = id
            self.starred = starred
        }
    }

    public struct Pick: Codable, Sendable, Equatable {
        public var id: Int64

        public init(id: Int64) { self.id = id }
    }

    /// 一条收藏圈到哪了
    public struct Gathering: Codable, Sendable, Equatable {
        /// waiting 排着；downloading 在等图片下到电脑上；finding 模型在找；done 做完了；failed 没成，等用户再点
        public enum Phase: String, Codable, Sendable { case waiting, downloading, finding, done, failed }

        public var phase: Phase
        /// 做完的：这一回圈出几条
        public var made: Int?
        /// 做完的：另有几条没能对上原文，没存
        public var missed: Int?
        /// 做完了、一条都没有：为什么
        public var none: String?
        /// 没成的、停在那儿等的：为什么。等的那种后面写明了还会自己再来
        public var problem: String?

        public init(phase: Phase, made: Int? = nil, missed: Int? = nil, none: String? = nil, problem: String? = nil) {
            self.phase = phase
            self.made = made
            self.missed = missed
            self.none = none
            self.problem = problem
        }
    }
}
