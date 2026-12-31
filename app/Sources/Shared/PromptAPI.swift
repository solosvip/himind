import Foundation

// 提示词（提示词第 01 张，docs/adr/0027）：从收藏里圈出来的，一条自己存一份，收藏删了也在。窗口打开这一页时一次全要走，搜索、条数都在窗口里算。
// 网页经外框转过来，后台只收不带 Origin 的。网页那边照同一份写（web/src/bridge/lib/promptsProtocol.ts），样例在 app/Tests/Samples/WindowMessages.json。
// 字里的位置（at、length）从 0 数、按 UTF-16 算，和网页里字符串的下标一样。
public enum PromptAPI {
    /// GET 全部提示词和分类，回 Reply。写了 ?ids=1,2 只给这几条的（已经没有了的不在里面），空着就一条都不给；分类、在来的每回都给
    public static let prompts = "/v1/prompts"
    /// POST 标星、去掉星：正文 Starring，回 Undoable<MarkAPI.Marked>。没有这一条的 404
    public static let star = "/v1/prompts/star"
    /// POST 改题目、换分类：正文 Edit，回 Undoable<MarkAPI.Marked>；用户改过的，重新整理时不盖。没有这一条、没有这个分类 404
    public static let edit = "/v1/prompts/edit"
    /// POST 几条移到废纸篓、放回：正文 TrashAPI.Trash（写提示词的编号），回 Undoable<MarkAPI.Marked>。废纸篓不自动清
    public static let trash = "/v1/prompts/trash"
    /// POST 彻底删除废纸篓里的：正文 Purge，回 TrashAPI.Purged；文件夹一起删，不能撤
    public static let purge = "/v1/prompts/purge"
    /// POST 新建一个分类，排在「其他」前面：正文 NewCategory，回 Undoable<Category>。同一类里重名 409
    public static let addCategory = "/v1/prompts/categories"
    /// POST 给分类改名：正文 CategoryName，回 Category；不能撤（再改回去就行）。「其他」改不了，409
    public static let renameCategory = "/v1/prompts/categories/rename"
    /// POST 删掉一个分类，里面的归到「其他」：正文 Pick（分类的编号），回 Undoable<MarkAPI.Marked>（挪过去的那几条）。「其他」删不掉，409
    public static let removeCategory = "/v1/prompts/categories/delete"
    /// POST 把一条外文的翻成中文：正文 Pick，翻好、存好了才回 MarkAPI.Marked（已经有中文的 changed 是空的）。用「外文翻译」选的模型，
    /// 没选 428；没有这一条 404，本来就是中文、翻到一半原文换了 409，模型那边没成 502（翻好的几段留着，再点只翻剩下的）。
    /// GET ?id= 翻到几成，回 Translating；没在翻的 404
    public static let translate = "/v1/prompts/translate"
    /// GET ?id= 这条提示词能换成哪几张图，回 Pictures。POST 换上其中一张：正文 Swap，回 Undoable<MarkAPI.Marked>（文件拷好了才回）；
    /// 用户自己换过的，重新整理、重新配图都不动。没有这一条 404，原收藏彻底删除了 409，不是它能换的 400
    public static let pictures = "/v1/prompts/pictures"
    /// GET ?id= 这条提示词的 提示词.md 在哪，回 Place：外框在访达中选中它
    public static let place = "/v1/prompts/place"
    /// POST 没整理成的收藏都从头再来，停住的接着做，回 MarkAPI.Marked（哪几条收藏）
    public static let retry = "/v1/prompts/retry"
    /// POST 把这条收藏里的提示词圈出来（以前圈过的重来一遍）：正文 Pick，回 Gathering。没选模型 428，没有这一条、不能整理的来源 404
    public static let gather = "/v1/prompts/gather"
    /// GET ?id= 这条收藏圈到哪了，回 Gathering；没圈过的 404
    public static let gathering = "/v1/prompts/gathering"
    /// POST 试跑：拿一条收藏圈圈看，回它一路上说了什么；或者只问有没有提示词、拿圈出来的一条翻成中文看看。什么都不存。正文和回话见后台的 PromptTrial，窗口不用
    public static let trial = "/v1/prompts/try"
    public static let paths: Set<String> = forwarded.union([place, trial])
    /// 窗口用得到的，外框转给后台
    public static let forwarded: Set<String> = [
        prompts, star, edit, trash, purge, addCategory, renameCategory, removeCategory, retry, gather, gathering, translate,
        pictures,
    ]
    /// 题目最多几个字：墙上写不下更长的
    public static let maxTitle = 60

    /// 拿去做什么。web 是前端：让 AI 做出一样看得见的东西，网页、三维场景、小游戏、界面
    public enum Kind: String, Codable, Sendable, CaseIterable { case image, video, web, text }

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
        /// 用户关掉了「保存后自动识别提示词」（待定第 302 张）；开着的不写
        public var off: Bool?

        public init(categories: [Category], prompts: [Prompt], coming: [Coming] = [], stopped: String? = nil, unset: Bool? = nil, manual: Bool? = nil,
                    off: Bool? = nil) {
            self.categories = categories
            self.prompts = prompts
            self.coming = coming
            self.stopped = stopped
            self.unset = unset
            self.manual = manual
            self.off = off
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
        /// 「其他」：都放不下的归它，改不了名、删不掉；别的不写
        public var rest: Bool?
        /// 用户自己建的：里面空着也列出来；自带的不写
        public var own: Bool?

        public init(id: Int64, kind: Kind, name: String, rest: Bool? = nil, own: Bool? = nil) {
            self.id = id
            self.kind = kind
            self.name = name
            self.rest = rest
            self.own = own
        }
    }

    public struct Prompt: Codable, Sendable, Equatable {
        public var id: Int64
        public var kind: Kind
        public var category: Int64
        /// 用户自己放进这个分类的：不排在「最近」里，直接在这一组；AI 分的不写
        public var filed: Bool?
        public var title: String
        /// 它做什么，一句话；前端、文字类才有
        public var line: String?
        /// 原文，一字不改
        public var text: String
        /// 原文不是中文：能看中文；是中文的不写
        public var foreign: Bool?
        /// 中文的那份：作者自己给的，或者翻好的；还没有的不写
        public var chinese: Chinese?
        /// 作者自己给的另一种文字的那份；没给的、给的就是中文那份的不写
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
        /// 它在哪个合集里：一条收藏同一类有十条以上的收成一格，写合集的名字；不在的不写
        public var collection: String?
        /// 一套里最后做成的那条：做它以前要先用哪几条把图做出来，照先后；不是的不写
        public var steps: [Int64]?
        /// 什么时候移到废纸篓的；不在里面的不写
        public var trashed: Date?

        public init(id: Int64, kind: Kind, category: Int64, filed: Bool? = nil, title: String, line: String? = nil, text: String,
                    foreign: Bool? = nil, chinese: Chinese? = nil, translation: String? = nil, model: String? = nil,
                    references: Int = 0, slots: [Span] = [], segments: [Segment] = [], media: [Medium] = [], item: Int64? = nil, source: String,
                    author: String, handle: String? = nil, url: String, published: Date? = nil, saved: Date, starred: Bool = false,
                    heard: Heard? = nil, folder: String, collection: String? = nil, steps: [Int64]? = nil, trashed: Date? = nil) {
            self.id = id
            self.kind = kind
            self.category = category
            self.filed = filed
            self.title = title
            self.line = line
            self.text = text
            self.foreign = foreign
            self.chinese = chinese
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
            self.collection = collection
            self.steps = steps
            self.trashed = trashed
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
        /// 这一段在演什么，一句中文，整理时写的；以前整理的没有
        public var line: String?

        public init(start: Double, end: Double, at: Int, length: Int, line: String? = nil) {
            self.start = start
            self.end = end
            self.at = at
            self.length = length
            self.line = line
        }
    }

    /// 中文的那份：字，和原文里那几处可替换的、那几段时间在这份字里是哪里。对不上的不写在里面
    public struct Chinese: Codable, Sendable, Equatable {
        /// of 是原文里的第几处（从 0 数）；一处在中文里说了两遍的，两处都是它
        public struct Slot: Codable, Sendable, Equatable {
            public var at: Int
            public var length: Int
            public var of: Int

            public init(at: Int, length: Int, of: Int) {
                self.at = at
                self.length = length
                self.of = of
            }
        }

        public var text: String
        public var slots: [Slot]
        /// 和原文一样多、秒数一样；一段都没有的是对不上
        public var segments: [Segment]

        public init(text: String, slots: [Slot] = [], segments: [Segment] = []) {
            self.text = text
            self.slots = slots
            self.segments = segments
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
        /// 整张拼图，前面那一张就是从它上面切下来的一格：它只是出处，墙上不翻出来，点开了才看。不是的不写
        public var sheet: Bool?

        public init(role: Role, file: String? = nil, url: String, width: Int? = nil, height: Int? = nil, seconds: Double? = nil,
                    src: String? = nil, small: Small? = nil, frames: [Frame]? = nil, sheet: Bool? = nil) {
            self.role = role
            self.file = file
            self.url = url
            self.width = width
            self.height = height
            self.seconds = seconds
            self.src = src
            self.small = small
            self.frames = frames
            self.sheet = sheet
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

    /// 一条提示词能换成的：它原来那条收藏里、已经在电脑上的。图片提示词只列图，视频提示词连视频也列
    public struct Pictures: Codable, Sendable, Equatable {
        /// 照原文的先后；一张拼图先是一格格，再是整张
        public var choices: [Choice]
        /// 另有几张不在电脑上，没列；都在的不写
        public var missing: Int?

        public init(choices: [Choice], missing: Int? = nil) {
            self.choices = choices
            self.missing = missing
        }
    }

    /// 能换成的一张：整张图、拼图上的一格，或者一段视频
    public struct Choice: Codable, Sendable, Equatable {
        /// 原网站的地址：换的时候照它说是哪张
        public var url: String
        /// 是整张上的哪一格；整张的、视频不写
        public var tile: Tile?
        /// 是视频，src 是它的封面；图不写
        public var film: Bool?
        /// 视频没有封面，src 是它自己：窗口画它开头那一帧
        public var bare: Bool?
        /// 窗口从哪个地址读整张（ListImage），整张多大：一格从整张上裁出来画
        public var src: String
        public var width: Int
        public var height: Int
        /// 墙上现在露着的就是它；别的不写
        public var current: Bool?

        public init(url: String, tile: Tile? = nil, film: Bool? = nil, bare: Bool? = nil, src: String, width: Int, height: Int, current: Bool? = nil) {
            self.url = url
            self.tile = tile
            self.film = film
            self.bare = bare
            self.src = src
            self.width = width
            self.height = height
            self.current = current
        }
    }

    /// 拼图上的一格是整张的哪一块，照转正以后的原图数
    public struct Tile: Codable, Sendable, Hashable {
        public var x: Int
        public var y: Int
        public var width: Int
        public var height: Int

        public init(x: Int, y: Int, width: Int, height: Int) {
            self.x = x
            self.y = y
            self.width = width
            self.height = height
        }
    }

    /// 换上哪张：照 Choice 里写的 url、tile
    public struct Swap: Codable, Sendable, Equatable {
        public var id: Int64
        public var url: String
        public var tile: Tile?

        public init(id: Int64, url: String, tile: Tile? = nil) {
            self.id = id
            self.url = url
            self.tile = tile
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
        /// 只有 gather 认：在收藏上点的，从它里面整理出来、移到废纸篓的也拿回来；在提示词那一页点「重新整理」的不写
        public var back: Bool?

        public init(id: Int64, back: Bool? = nil) {
            self.id = id
            self.back = back
        }
    }

    /// 改题目，或者换分类：一次写一样
    public struct Edit: Codable, Sendable, Equatable {
        public var id: Int64
        public var title: String?
        /// 换到哪个分类；它是哪一类的，这条就去哪一类
        public var category: Int64?

        public init(id: Int64, title: String? = nil, category: Int64? = nil) {
            self.id = id
            self.title = title
            self.category = category
        }
    }

    /// 写一样：这几条（不在废纸篓里的不删），或者整个废纸篓
    public struct Purge: Codable, Sendable, Equatable {
        public var ids: [Int64]?
        public var all: Bool?

        public init(ids: [Int64]? = nil, all: Bool? = nil) {
            self.ids = ids
            self.all = all
        }
    }

    public struct NewCategory: Codable, Sendable, Equatable {
        public var kind: Kind
        public var name: String

        public init(kind: Kind, name: String) {
            self.kind = kind
            self.name = name
        }
    }

    public struct CategoryName: Codable, Sendable, Equatable {
        public var id: Int64
        public var name: String

        public init(id: Int64, name: String) {
            self.id = id
            self.name = name
        }
    }

    /// 翻到几成：0～100
    public struct Translating: Codable, Sendable, Equatable {
        public var percent: Int

        public init(percent: Int) { self.percent = percent }
    }

    public typealias Place = FilePlace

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
