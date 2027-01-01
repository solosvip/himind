import Foundation

// 点「存到知识库」（知识库第 42 张、助手第 18 张）：助手读这一条、在全部收藏里找有关的，替用户想完，摆出一屏给他点；点好了一回交出来，照着写成几页。
// 说的、答的和别的话一样在那段聊天里；一屏跟着那一句（AssistantAPI.Line.form），交出去了、又来了一屏的，就没有它了。
public enum AssistantFormAPI {
    /// POST Keep 点了「存到知识库」，记下就回（Line，state 是 running），接着在后台想。没选模型 428，上一句还没答完 409
    public static let keep = "/v1/assistant/keep"
    /// POST Fill 点好了交出来，回新的一句 Line。交过了的、后来又来了一屏的 409
    public static let fill = "/v1/assistant/form"
    public static let paths: Set<String> = [keep, fill]
    /// 一回最多整理几条；另写的话最多几个字
    public static let mostItems = 20, longest = 4_000

    /// topic 是补进知识库里已经有的那一页（n 开头）；没写是从头想写成什么
    public struct Keep: Codable, Sendable, Equatable {
        public var items: [Int64]
        public var topic: String?
        public init(items: [Int64], topic: String? = nil) { (self.items, self.topic) = (items, topic) }
    }

    /// picks 是每一块最后点着哪几样；touched 是他自己动过的「块/哪一样」；text 是他另写的，没有是空的
    public struct Fill: Codable, Sendable, Equatable {
        public var id: Int64
        public var picks: [String: [String]]
        public var touched: [String]?
        public var text: String?
        public init(id: Int64, picks: [String: [String]], touched: [String]? = nil, text: String? = nil) {
            (self.id, self.picks, self.touched, self.text) = (id, picks, touched, text)
        }
    }

    /// 一屏：几块，照先后
    public struct Form: Codable, Sendable, Equatable {
        public var id: Int64
        /// 交出去那颗按钮写什么：点过的、一样都没点的
        public var send: String
        public var rest: String
        public var blocks: [Block]
        public init(id: Int64, send: String, rest: String, blocks: [Block]) { (self.id, self.send, self.rest, self.blocks) = (id, send, rest, blocks) }
    }

    /// 一块。kind 是哪一种，就只有那一种的格子：labels 是 labels、others、note；别的同名
    public struct Block: Codable, Sendable, Equatable {
        /// labels 标着的几颗（为什么收、分类）；choices 挑一件或几件；items 能一起写进来的收藏；gaps 都没讲到的；pages 会写成的几页
        public enum Kind: String, Codable, Sendable { case labels, choices, items, gaps, pages }
        public var kind: Kind
        public var id: String
        public var title: String
        public var note: String?
        public var labels: [Label]?
        /// 收在「＋」里的
        public var others: [Label]?
        public var choices: [Choice]?
        public var items: [Item]?
        public var gaps: [Gap]?
        public var pages: [Page]?

        public init(_ kind: Kind, id: String, title: String, note: String? = nil, labels: [Label]? = nil, others: [Label]? = nil,
                    choices: [Choice]? = nil, items: [Item]? = nil, gaps: [Gap]? = nil, pages: [Page]? = nil) {
            (self.kind, self.id, self.title, self.note, self.labels, self.others) = (kind, id, title, note, labels, others)
            (self.choices, self.items, self.gaps, self.pages) = (choices, items, gaps, pages)
        }
    }

    public struct Label: Codable, Sendable, Equatable {
        public var id: String
        public var text: String
        public var on: Bool
        public init(id: String, text: String, on: Bool) { (self.id, self.text, self.on) = (id, text, on) }
    }

    /// makes 是写成哪一种内容（做法、对比）；suggested 是助手觉得该选的；alone 有字的，选了它别的就不选，字是那时候按钮写什么
    public struct Choice: Codable, Sendable, Equatable {
        public var id: String
        public var text: String
        public var makes: String?
        public var note: String?
        public var suggested: Bool
        public var alone: String?
        public init(id: String, text: String, makes: String? = nil, note: String? = nil, suggested: Bool = false, alone: String? = nil) {
            (self.id, self.text, self.makes, self.note, self.suggested, self.alone) = (id, text, makes, note, suggested, alone)
        }
    }

    /// 和正在整理的那条什么关系：多讲了几样、说法相反、差不多、关系不大
    public enum Relation: String, Codable, Sendable { case adds, against, same, aside }

    /// when 是选了哪几件才摆出来；空的一直在
    public struct Item: Codable, Sendable, Equatable {
        public var id: String
        public var ref: AssistantAPI.Ref
        public var relation: Relation
        public var note: String
        public var on: Bool
        public var when: [String]
        public init(id: String, ref: AssistantAPI.Ref, relation: Relation, note: String, on: Bool, when: [String]) {
            (self.id, self.ref, self.relation, self.note, self.on, self.when) = (id, ref, relation, note, on, when)
        }
    }

    public struct Gap: Codable, Sendable, Equatable {
        public var text: String
        public var when: [String]
        public init(text: String, when: [String]) { (self.text, self.when) = (text, when) }
    }

    public struct Page: Codable, Sendable, Equatable {
        public var id: String
        public var title: String
        public var note: String
        public var when: [String]
        public init(id: String, title: String, note: String, when: [String]) { (self.id, self.title, self.note, self.when) = (id, title, note, when) }
    }

    /// 交出去的那一句里，选了什么。advised 是他没动过、照推荐的来
    public struct Chosen: Codable, Sendable, Equatable {
        public var title: String
        public var texts: [String]
        public var advised: Bool?
        public init(title: String, texts: [String], advised: Bool? = nil) { (self.title, self.texts, self.advised) = (title, texts, advised) }
    }
}
