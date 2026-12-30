import Foundation

// 助手改过的（助手第 07 张，docs/adr/0028）：用户说一句，改的算一批；一批里一处一行，每处撤得回去、撤了能再改一次，过几天、重开以后也一样。
// 正在改的、撤了的，推送里说一声（WindowAPI.Events.assistant）。
public enum EditAPI {
    /// GET 改过的，新的在前，回 List（最多 mostListed 批）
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
    public static let mostListed = 50

    /// sort 是把一片收藏归一遍类；change 是点名改的
    public enum Kind: String, Codable, Sendable { case sort, change }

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
        public init(batches: [Summary]) { self.batches = batches }
    }

    public struct Summary: Codable, Sendable, Equatable {
        public var id: Int64
        public var kind: Kind
        public var title: String
        public var state: Batch.State
        public var beganAt: Date
        /// 改了几处；撤了几处；拿不准、没动的几处
        public var done: Int, undone: Int, unsure: Int

        public init(id: Int64, kind: Kind, title: String, state: Batch.State, beganAt: Date, done: Int, undone: Int = 0, unsure: Int = 0) {
            (self.id, self.kind, self.title, self.state, self.beganAt) = (id, kind, title, state, beganAt)
            (self.done, self.undone, self.unsure) = (done, undone, unsure)
        }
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
        public var rows: [Row]

        public init(id: Int64, kind: Kind, title: String, state: State, problem: String? = nil, beganAt: Date, total: Int = 0, seen: Int = 0,
                    unsorted: Int = 0, counts: [Count] = [], rows: [Row]) {
            (self.id, self.kind, self.title, self.state, self.problem, self.beganAt) = (id, kind, title, state, problem, beganAt)
            (self.total, self.seen, self.unsorted, self.counts, self.rows) = (total, seen, unsorted, counts, rows)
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

    /// 一处
    public struct Row: Codable, Sendable, Equatable {
        /// filed 放在哪几类（from 拿出来的，to 放进去的）；starred、read、trashed 看 on；reason 收藏原因，text 是哪个原因，on 是记上了；
        /// 下面是改分类自己的，place 是哪一类：made 新建，renamed 改名（text 是新名字），noted 改说明（text 是新说明），moved 挪到 to 下面（空的是最上层），
        /// merged 并进 to，removed 删掉
        public enum Kind: String, Codable, Sendable { case filed, starred, read, trashed, reason, made, renamed, noted, moved, merged, removed }
        /// unsure 拿不准，没动：options 是像的那几类，等用户点
        public enum State: String, Codable, Sendable { case done, undone, unsure }

        public var id: Int64
        public var kind: Kind
        public var state: State
        public var item: Int64?
        public var place: Place?
        public var from: [Place], to: [Place]
        public var options: [Place]
        public var on: Bool?
        public var text: String?
        /// 原来是用户自己放的
        public var mine: Bool?
        public var why: String?
        /// 照他在这一处写的哪句标注改过，现在还是那样的
        public var note: String?

        public init(id: Int64, kind: Kind, state: State, item: Int64? = nil, place: Place? = nil, from: [Place] = [], to: [Place] = [],
                    options: [Place] = [], on: Bool? = nil, text: String? = nil, mine: Bool? = nil, why: String? = nil, note: String? = nil) {
            (self.id, self.kind, self.state, self.item, self.place) = (id, kind, state, item, place)
            (self.from, self.to, self.options, self.on, self.text, self.mine, self.why, self.note) = (from, to, options, on, text, mine, why, note)
        }
    }
}
