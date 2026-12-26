import Foundation

// 阅读状态和标星（第 1 段第 12 张工单，规格用户故事 37）：网页经外框转过来（docs/adr/0007），后台只收不带 Origin 的。
// 一条的几件事互不相干（照新原型）：读过没有、标没标星、在不在废纸篓（TrashAPI，第 15 张）；进了知识库（第 2 段起）以后另加。
// 标了能撤销（第 15 张）：回话里多一个撤销编号（Undoable）；打开一条自己算读过的写 quiet，不记撤销（不然翻几十条就把能撤的挤掉了）。
// 列表、时间轴按这几件事筛（WindowAPI.Filter）；侧栏和筛选旁边的条数问 tallies。
// 网页那边照同一份格式写（web/src/bridge），样例在 app/Tests/Samples/WindowMessages.json，三边的小测试照它核对。
public enum MarkAPI {
    /// POST 标几条：正文是 Mark（read、starred、withheld 至少写一样），回 Undoable<Marked>。插件重新抓取不碰这几样
    public static let mark = "/v1/items/mark"
    /// GET 各来源各几条：一共、未读、标星（都不算废纸篓里的）、废纸篓里几条，每个分类几条，回 Tallies（侧栏的数字、筛选旁的条数）
    public static let tallies = "/v1/items/tallies"

    public static let paths: Set<String> = [mark, tallies]
    /// 一次最多标几条（和列表一段一样多）
    public static let maxIds = WindowAPI.maxLimit

    public struct Mark: Codable, Sendable, Equatable {
        public var ids: [Int64]
        /// true 标为读过，false 标为未读；不写不改
        public var read: Bool?
        /// true 标星，false 取消；不写不改
        public var starred: Bool?
        /// true 不给其他 AI 看，false 给看（知识库第 07 张）；不写不改
        public var withheld: Bool?
        /// true：不记撤销（打开一条自己算读过的）；不写是记
        public var quiet: Bool?

        public init(ids: [Int64], read: Bool? = nil, starred: Bool? = nil, withheld: Bool? = nil, quiet: Bool? = nil) {
            self.ids = ids
            self.read = read
            self.starred = starred
            self.withheld = withheld
            self.quiet = quiet
        }
    }

    public struct Marked: Codable, Sendable, Equatable {
        /// 真的变了的那几条（本来就是这样的、已经没有了的不在里面），照问的顺序
        public var changed: [Int64]
        public init(changed: [Int64]) { self.changed = changed }
    }

    public struct Tallies: Codable, Sendable, Equatable {
        /// 收过东西的来源，按来源编号排
        public var sources: [Tally]
        /// 各来源每个分类几条（CategoryAPI，第 13 张工单）：一条都没有的不写；按分类编号、来源编号排
        public var categories: [CategoryTally]
        public init(sources: [Tally], categories: [CategoryTally] = []) {
            self.sources = sources
            self.categories = categories
        }
    }

    public struct CategoryTally: Codable, Sendable, Equatable {
        public var category: Int64
        public var source: String
        public var count: Int
        public init(category: Int64, source: String, count: Int) {
            self.category = category
            self.source = source
            self.count = count
        }
    }

    public struct Tally: Codable, Sendable, Equatable {
        public var source: String
        public var total: Int
        public var unread: Int
        public var starred: Int
        /// 废纸篓里几条（第 15 张工单）；total、unread、starred 都不算它们
        public var trashed: Int
        /// 尚未归类：一个分类都没进的几条（待定第 31 张，侧栏「尚未归类」那一行的数）；废纸篓里的不算
        public var unsorted: Int
        /// 归档的几条（GitHub这条线第 14 张）；别的几样都不算它们
        public var archived: Int
        public init(source: String, total: Int, unread: Int, starred: Int, trashed: Int = 0, unsorted: Int = 0, archived: Int = 0) {
            self.source = source
            self.total = total
            self.unread = unread
            self.starred = starred
            self.trashed = trashed
            self.unsorted = unsorted
            self.archived = archived
        }
    }
}
