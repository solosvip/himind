import Foundation

// 助手改过的（助手第 07 张，docs/adr/0028）：用户说一句，改的算一批；一批里一处一行，每处撤得回去、撤了能再改一次，过几天、重开以后也一样。
// 正在改的、撤了的，推送里说一声（WindowAPI.Events.assistant）。
public enum EditAPI {
    /// GET ?limit= 改过的，新的在前，回 List。limit 不写是最近 recent 批，最多 mostListed 批
    public static let list = "/v1/assistant/edits"
    /// GET ?id= 一批的每一处，回 Batch
    public static let one = "/v1/assistant/edit"
    /// POST Asked 撤掉一批，或者里面的几处；回 Done。后来又被用户改过的不撤，写在 kept 里。正在做的 409
    public static let undo = "/v1/assistant/edit/undo"
    /// POST Asked 撤了的再改一次，回 Done
    public static let redo = "/v1/assistant/edit/redo"
    /// POST Pick 拿不准的那一处，用户点了放哪一类；不写 category 是又不放了。回 Done
    public static let pick = "/v1/assistant/edit/pick"
    public static let paths: Set<String> = [list, one, undo, redo, pick]
    public static let recent = 50, mostListed = 2000

    /// sort 是把一片收藏归一遍类；change 是点名改的；check 是每日检查列的（CheckAPI）
    public enum Kind: String, Codable, Sendable { case sort, change, check }

    public struct Asked: Codable, Sendable, Equatable {
        public var batch: Int64
        /// 不写是整批
        public var rows: [Int64]?
        public init(batch: Int64, rows: [Int64]? = nil) { (self.batch, self.rows) = (batch, rows) }
    }

    public struct Pick: Codable, Sendable, Equatable {
        public var row: Int64
        public var category: Int64?
        public init(row: Int64, category: Int64? = nil) { (self.row, self.category) = (row, category) }
    }

    public struct Done: Codable, Sendable, Equatable {
        public var batch: Batch
        /// 没动的几处：后来又被改过，或者那一类没有了
        public var kept: [Int64]
        public init(batch: Batch, kept: [Int64] = []) { (self.batch, self.kept) = (batch, kept) }
    }

    public struct List: Codable, Sendable, Equatable {
        public var batches: [Summary]
        /// 一共改过几批
        public var total: Int
        public init(batches: [Summary], total: Int) { (self.batches, self.total) = (batches, total) }
    }

    public struct Summary: Codable, Sendable, Equatable {
        public var id: Int64
        public var kind: Kind
        public var title: String
        /// 用户说的哪一句叫它改的；每日检查的、那段聊天没有了的不写
        public var said: String?
        public var state: Batch.State
        public var beganAt: Date
        /// 改了几处；撤了几处；拿不准、没动的几处
        public var done: Int, undone: Int, unsure: Int
        /// 只改了知识库里的一处、东西还在的：直接去那一页那一句，不去这一批的页
        public var at: Spot?

        public init(id: Int64, kind: Kind, title: String, said: String? = nil, state: Batch.State, beganAt: Date, done: Int, undone: Int = 0,
                    unsure: Int = 0, at: Spot? = nil) {
            (self.id, self.kind, self.title, self.said, self.state, self.beganAt) = (id, kind, title, said, state, beganAt)
            (self.done, self.undone, self.unsure, self.at) = (done, undone, unsure, at)
        }
    }

    /// 知识库里的一处：哪一页、哪一句
    public struct Spot: Codable, Sendable, Equatable {
        public var topic: String
        public var claim: String?
        public init(topic: String, claim: String? = nil) { (self.topic, self.claim) = (topic, claim) }
    }

    public struct Batch: Codable, Sendable, Equatable {
        /// running 正在做；stopped 用户停下的，或者做到一半 himind 关了；failed 中途没问通，problem 写着为什么。后两样已经改了的照样算数
        public enum State: String, Codable, Sendable { case running, done, stopped, failed }

        public var id: Int64
        public var kind: Kind
        public var title: String
        public var state: State
        public var problem: String?
        public var beganAt: Date
        /// 整理的：一共几条、看了几条
        public var total: Int, seen: Int
        /// 整理的：开始的时候里面有几条没分类；每一类直接放着几条（不连小类），一条都没有的不写
        public var unsorted: Int
        public var counts: [Count]
        /// 每日检查的：这一回看了什么
        public var looked: Looked?
        public var rows: [Row]

        public init(id: Int64, kind: Kind, title: String, state: State, problem: String? = nil, beganAt: Date, total: Int = 0, seen: Int = 0,
                    unsorted: Int = 0, counts: [Count] = [], looked: Looked? = nil, rows: [Row]) {
            (self.id, self.kind, self.title, self.state, self.problem, self.beganAt) = (id, kind, title, state, problem, beganAt)
            (self.total, self.seen, self.unsorted, self.counts, self.looked, self.rows) = (total, seen, unsorted, counts, looked, rows)
        }
    }

    /// 看了几条新收藏、几条新提示词、知识库里新写的几句；more 是一回看不完，剩下的下回接着看
    public struct Looked: Codable, Sendable, Equatable {
        public var items: Int, prompts: Int, claims: Int
        public var more: Bool
        public init(items: Int = 0, prompts: Int = 0, claims: Int = 0, more: Bool = false) {
            (self.items, self.prompts, self.claims, self.more) = (items, prompts, claims, more)
        }
    }

    public struct Count: Codable, Sendable, Equatable {
        public var category: Int64
        public var count: Int
        public init(category: Int64, count: Int) { (self.category, self.count) = (category, count) }
    }

    /// 说到的一个分类：id 是它现在的编号，已经没有了的不写；name、up 是那时候叫什么、在哪个分类下面
    public struct Place: Codable, Sendable, Equatable {
        public var id: Int64?
        public var name: String
        public var up: String?
        public init(id: Int64?, name: String, up: String? = nil) { (self.id, self.name, self.up) = (id, name, up) }
    }

    /// 改的是知识库里的：在哪一页（topic 是它现在的编号，没有了的不写；name 是那时候叫什么）；说的是哪一句（claim、said），
    /// 或者整段的正文里换了几个字：哪一节（section）、哪一段（passage）
    public struct Known: Codable, Sendable, Equatable {
        public var topic: String?
        public var name: String
        public var claim: String?, said: String?
        public var section: String?, passage: String?
        public init(topic: String?, name: String, claim: String? = nil, said: String? = nil, section: String? = nil, passage: String? = nil) {
            (self.topic, self.name, self.claim, self.said, self.section, self.passage) = (topic, name, claim, said, section, passage)
        }
    }

    /// 改的是哪条提示词；id 是还在的才写
    public struct Prompt: Codable, Sendable, Equatable {
        public var id: Int64?
        public var title: String
        public init(id: Int64?, title: String) { (self.id, self.title) = (id, title) }
    }

    /// 凭哪条收藏的哪句原话。收藏已经不在了、后来设为不给看的，只剩那句话
    public struct Quote: Codable, Sendable, Equatable {
        public var item: AssistantAPI.Ref?
        public var text: String
        public init(item: AssistantAPI.Ref?, text: String) { (self.item, self.text) = (item, text) }
    }

    /// 一处
    public struct Row: Codable, Sendable, Equatable {
        /// filed 放在哪几类（from 拿出来的，to 放进去的）；starred、read、trashed 看 on；reason 收藏原因，text 是哪个原因，on 是记上了；
        /// 下面是改分类自己的，place 是哪一类：made 新建，renamed 改名（text 是新名字），noted 改说明（text 是新说明），moved 挪到 to 下面（空的是最上层），
        /// merged 并进 to，removed 删掉。
        /// 知识库的（known）、提示词的（prompt）也用这几种，字写在 was（原来）、text（现在）里：worded 改了一句或几个字，marked 改标记（confirmed 这样的），
        /// renamed 改名，noted 改简介，moved 挪地方，merged 并进 text 那一页，removed 从一页拿掉、整页删掉，made 新开一页，starred、trashed 看 on
        public enum Kind: String, Codable, Sendable {
            case filed, starred, read, trashed, reason, made, renamed, noted, moved, merged, removed, worded, marked
        }
        /// unsure 拿不准，没动：options 是像的那几类，等用户点。
        /// 每日检查列的：asked 等他点，还没改；declined 他点了不改
        public enum State: String, Codable, Sendable { case done, undone, unsure, asked, declined }

        public var id: Int64
        public var kind: Kind
        public var state: State
        public var item: Int64?
        public var place: Place?
        public var from: [Place], to: [Place]
        public var options: [Place]
        public var on: Bool?
        public var text: String?
        public var was: String?
        public var known: Known?
        public var prompt: Prompt?
        public var quote: Quote?
        /// 原来是用户自己放的、自己改的
        public var mine: Bool?
        public var why: String?
        /// 照他在这一处写的哪句标注改过，现在还是那样的
        public var note: String?

        public init(id: Int64, kind: Kind, state: State, item: Int64? = nil, place: Place? = nil, from: [Place] = [], to: [Place] = [],
                    options: [Place] = [], on: Bool? = nil, text: String? = nil, was: String? = nil, known: Known? = nil, prompt: Prompt? = nil,
                    quote: Quote? = nil, mine: Bool? = nil, why: String? = nil, note: String? = nil) {
            (self.id, self.kind, self.state, self.item, self.place) = (id, kind, state, item, place)
            (self.from, self.to, self.options, self.on, self.text, self.mine, self.why, self.note) = (from, to, options, on, text, mine, why, note)
            (self.was, self.known, self.prompt, self.quote) = (was, known, prompt, quote)
        }
    }
}
