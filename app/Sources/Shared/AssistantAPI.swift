import Foundation

// 助手（助手第 02 张起，docs/adr/0028、0029）：用户说一句，后台接着前面说过的问他给「助手」选的模型（AIModelAPI.Feature.assistant），
// 说的、答的都记在资料库里。答到哪了照 line 问；说完、停下、点了新对话，推送里说一声（WindowAPI.Events.assistant）。
public enum AssistantAPI {
    /// GET 现在这段聊天，回 Talk；还没说过话的 lines 是空的
    public static let talk = "/v1/assistant"
    /// GET ?id= 一句的编号，回 Line：正在答的那句写到哪了
    public static let line = "/v1/assistant/line"
    /// POST Saying 说一句，记下就回（Line，state 是 running），接着在后台答。没选模型 428，上一句还没答完 409
    public static let say = "/v1/assistant/say"
    /// POST 停下正在答的那一句（已经写出来的留着），回 Talk；没有在答的也照样回
    public static let stop = "/v1/assistant/stop"
    /// POST 新对话：现在这段收着，从头开始，回 Talk（空的）。正在答的先停下
    public static let fresh = "/v1/assistant/new"
    /// GET 收起来的那几段，最近说过的在前，回 Past
    public static let past = "/v1/assistant/past"
    /// POST One 接着收起来的那段说：现在这段收着，回那一段的 Talk。正在答的先停下；没有那一段 404
    public static let reopen = "/v1/assistant/reopen"
    /// POST One 撤掉这一句改的，回 Talk。后来又改过的、正在改的 409；改了好几处的，撤得了的都撤，一处都撤不了才 409
    public static let undo = "/v1/assistant/undo"
    /// POST Pick 点了它备好的一样：执行、取消、停下、撤销，回那一句 Line。撤不回去的、已经点过的 409
    public static let deed = "/v1/assistant/deed"
    public static let paths = Set([talk, line, say, stop, fresh, past, reopen, undo, deed]).union(AssistantFormAPI.paths)
        .union(ReportAPI.paths).union(EditAPI.paths).union(CheckAPI.paths)

    public static let noModelStatus = 428
    public static let noModel = "未选择模型，请在设置的「AI 功能」中为「助手」选择"
    /// 一句话最多几个字；一回最多带几处标注，一处最多几个字
    public static let longest = 20_000, mostNotes = 50, longestNote = 500

    public struct Saying: Codable, Sendable, Equatable {
        /// 带着标注的可以是空的
        public var text: String
        public var place: Place?
        /// 指着同一批改动里的几处，各写了一句，照着重做
        public var notes: [Note]?
        public init(text: String, place: Place? = nil, notes: [Note]? = nil) { (self.text, self.place, self.notes) = (text, place, notes) }
    }

    /// 一处标注：row 是一批改动里哪一处（EditAPI.Row），text 是他写的
    public struct Note: Codable, Sendable, Equatable {
        public var row: Int64
        /// 那一处说的是哪条收藏、哪个分类；窗口发过来的不用写
        public var title: String?
        public var text: String
        public init(row: Int64, title: String? = nil, text: String) { (self.row, self.title, self.text) = (row, title, text) }
    }

    /// 说的时候窗口里开着什么：他说的「这条」「这几条」「这句」照它认。没有的不写
    public struct Place: Codable, Sendable, Equatable {
        /// 哪一页，窗口上写的名字：「X」「提示词」「知识库」
        public var page: String?
        /// 打开着的收藏、知识库的主题或条目（n、e 开头）、提示词、报告、改过的一批
        public var item: Int64?
        public var topic: String?
        /// 在知识库的一页上点着的那一句（s 开头）
        public var claim: String?
        public var prompt: Int64?
        public var report: Int64?
        public var edit: Int64?
        /// 列表里选中的几条收藏
        public var picked: [Int64]?
        /// 选中的一段字
        public var quote: String?
        /// 选中的字在报告里的：那一段开头的几十个字。只选了两三个字时，别处也会有一样的
        public var passage: String?

        public init(page: String? = nil, item: Int64? = nil, topic: String? = nil, claim: String? = nil, prompt: Int64? = nil, report: Int64? = nil,
                    edit: Int64? = nil, picked: [Int64]? = nil, quote: String? = nil, passage: String? = nil) {
            (self.page, self.item, self.topic, self.claim, self.prompt, self.report, self.edit) = (page, item, topic, claim, prompt, report, edit)
            (self.picked, self.quote, self.passage) = (picked, quote, passage)
        }
    }

    public struct Talk: Codable, Sendable, Equatable {
        /// 从早到晚
        public var lines: [Line]
        public init(lines: [Line]) { self.lines = lines }
    }

    public struct Past: Codable, Sendable, Equatable {
        public var talks: [Closed]
        public init(talks: [Closed]) { self.talks = talks }
    }

    /// 收起来的一段
    public struct Closed: Codable, Sendable, Equatable {
        public var id: Int64
        /// 用户说的头一句，最多 longestOpener 个字
        public var said: String
        /// 最后一句是什么时候说的
        public var at: Date
        public init(id: Int64, said: String, at: Date) { (self.id, self.said, self.at) = (id, said, at) }
    }

    /// 哪一段、哪一句
    public struct One: Codable, Sendable, Equatable {
        public var id: Int64
        public init(id: Int64) { self.id = id }
    }

    /// 收起来的一段露多少字；最多列几段
    public static let longestOpener = 80, mostPast = 50

    /// 用户说的一句和它的答
    public struct Line: Codable, Sendable, Equatable {
        /// running 正在答；stopped 用户停下的，或者答到一半 himind 关了；failed 没答成，problem 写着为什么
        public enum State: String, Codable, Sendable { case running, done, stopped, failed }
        /// can 这一句改过东西，撤得回去；done 已经撤了
        public enum Undo: String, Codable, Sendable { case can, done }

        public var id: Int64
        public var said: String
        public var askedAt: Date
        public var state: State
        /// 写到哪了；停下的、没答成的留着已经写出来的。说到哪一条写着 [[编号]] 或 [[编号|原话]]，编号在 refs 里查
        public var answer: String
        public var problem: String?
        /// 说的时候选中的那段字
        public var quote: String?
        /// 带着的几处标注
        public var notes: [Note]?
        /// 正在做哪一步；正在写、答完了不写
        public var doing: Doing?
        public var refs: [Ref]
        /// 没改过东西、撤不了的不写
        public var undo: Undo?
        /// 改了收藏、分类的：是哪一批、几处
        public var edit: EditAPI.Summary?
        /// 替他点的几样，照先后；没有的不写
        public var deeds: [Deed]?
        /// 摆出来等他点的一屏；交出去了、作废了的不写
        public var form: AssistantFormAPI.Form?
        /// 这一句是把一屏点好了交出来：选了什么
        public var chosen: [AssistantFormAPI.Chosen]?
        /// 点了「存到知识库」没想成的：再来一回照这几条
        public var keep: AssistantFormAPI.Keep?

        public init(id: Int64, said: String, askedAt: Date, state: State, answer: String, problem: String? = nil, quote: String? = nil,
                    notes: [Note]? = nil, doing: Doing? = nil, refs: [Ref] = [], undo: Undo? = nil, edit: EditAPI.Summary? = nil, deeds: [Deed]? = nil,
                    form: AssistantFormAPI.Form? = nil, chosen: [AssistantFormAPI.Chosen]? = nil, keep: AssistantFormAPI.Keep? = nil) {
            (self.id, self.said, self.askedAt, self.state) = (id, said, askedAt, state)
            (self.answer, self.problem, self.quote, self.doing, self.refs, self.undo) = (answer, problem, quote, doing, refs, undo)
            (self.notes, self.edit, self.deeds, self.form, self.chosen, self.keep) = (notes, edit, deeds, form, chosen, keep)
        }
    }

    /// 替他点的一样（docs/adr/0031）
    public struct Deed: Codable, Sendable, Equatable {
        /// waiting 备好了，等他点「执行」；doing 在做；failed 没做成，problem 写着为什么；declined 他点了「取消」；undone 撤销了
        public enum State: String, Codable, Sendable { case waiting, doing, done, failed, declined, undone }

        public var id: Int64
        /// 做什么：「导出：3 条收藏、Markdown」
        public var title: String
        /// 为什么要他点
        public var detail: String?
        public var state: State
        public var problem: String?
        /// 撤得回去
        public var undoable: Bool?
        /// 带窗口去的地方
        public var going: Going?

        public init(id: Int64, title: String, detail: String? = nil, state: State, problem: String? = nil, undoable: Bool? = nil, going: Going? = nil) {
            (self.id, self.title, self.detail, self.state, self.problem, self.undoable, self.going) = (id, title, detail, state, problem, undoable, going)
        }
    }

    /// 去窗口的哪儿：一页，或者一样东西
    public struct Going: Codable, Sendable, Equatable {
        /// 在窗口里打开；收藏还能在浏览器里打开原网页、在访达里显示
        public enum How: String, Codable, Sendable { case here, browser, finder }
        /// 窗口的一页，写法和 web/src/nav 的 Page 一样：第一格是来源（设置、知识库这些也算），后面是里面的哪一部分
        public var page: [String]?
        /// 来源那一页只看哪一类
        public var filter: WindowAPI.Filter?
        /// 提示词那一页看哪一类：image、video、web、text，bin 是废纸篓
        public var kind: String?
        public var ref: Ref?
        public var how: How
        public init(page: [String]? = nil, filter: WindowAPI.Filter? = nil, kind: String? = nil, ref: Ref? = nil, how: How = .here) {
            (self.page, self.filter, self.kind, self.ref, self.how) = (page, filter, kind, ref, how)
        }
    }

    /// 点了哪一样的什么
    public struct Pick: Codable, Sendable, Equatable {
        public enum Choice: String, Codable, Sendable { case run, cancel, stop, undo }
        public var id: Int64
        public var choice: Choice
        public init(id: Int64, choice: Choice) { (self.id, self.choice) = (id, choice) }
    }

    public struct Doing: Codable, Sendable, Equatable {
        /// think 等模型想；search 在找，what 是找什么；web 在上网搜，what 是搜什么；read 在读，what 是标题；tree 在看知识树；
        /// write 在写报告、check 在核对它、revise 在改它的一段，what 是报告的题目，report 是它的编号；
        /// change 在改收藏、分类；sort 在归一遍类，edit 是哪一批，一共 total 条看了 seen 条；act 在替他点，what 是哪一样；
        /// 存到知识库：alike 在全部收藏里找讲同一件事的，weigh 在一条条看找到的，what 是几条；page 在写那一页，what 是题目；proof 在逐句对原文
        public enum Kind: String, Codable, Sendable { case think, search, web, read, tree, write, check, revise, change, sort, act, alike, weigh, page, proof }
        public var kind: Kind
        public var what: String?
        public var report: Int64?
        public var edit: Int64?
        public var seen: Int?, total: Int?
        public init(kind: Kind, what: String? = nil, report: Int64? = nil, edit: Int64? = nil, seen: Int? = nil, total: Int? = nil) {
            (self.kind, self.what, self.report, self.edit, self.seen, self.total) = (kind, what, report, edit, seen, total)
        }
    }

    /// 答里指着的一样东西（edit 是改过的一批，web 是网上的一页）。后来删了的、标了不给 AI 看的，refs 里没有
    public struct Ref: Codable, Sendable, Equatable {
        public enum Kind: String, Codable, Sendable { case item, topic, entry, prompt, report, edit, web }
        public var key: String
        public var kind: Kind
        public var title: String
        /// 收藏的编号、作者、哪个平台；提示词、报告、改过的一批的编号也写在 id
        public var id: Int64?
        public var author: String?
        public var source: String?
        /// 网页的网址；网页的 author 是哪个网站
        public var url: String?

        public init(key: String, kind: Kind, title: String, id: Int64? = nil, author: String? = nil, source: String? = nil, url: String? = nil) {
            (self.key, self.kind, self.title, self.id, self.author, self.source, self.url) = (key, kind, title, id, author, source, url)
        }
    }
}
