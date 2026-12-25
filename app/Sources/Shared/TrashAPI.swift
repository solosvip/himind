import Foundation

// 废纸篓和撤销（第 1 段第 15 张工单，推特这条线第 15 张定的「后台本地接口和撤销、废纸篓怎么记」）：网页经外框转过来，后台只收不带 Origin 的。
// 废纸篓一直留，不自动清：用户点「彻底删除」或「清空」（网页先弹确认框）才删，核心库的记录和这条的文件夹一起删掉，删了就找不回来。
// 列表、时间轴默认不要废纸篓里的；要废纸篓里的是 WindowAPI.items 的 ?trash=1。各来源废纸篓里几条在 MarkAPI.tallies 里。
// 撤销由后台记：每做一个能撤的操作（标星、标读、放进移出分类、新建删除分类、放进废纸篓、放回），回话里多一个撤销编号（Undoable 的 undo），
// ⌘Z 和提示条上的「撤销」都拿这个编号来撤，撤过的就没了，不会撤第二遍。只记在后台的内存里、最多 100 步（maxUndo）；
// 「只管这次打开以来的」由网页管：它只拿这回打开以后自己拿到的编号来撤。删评论、彻底删除不能撤。
// 网页那边照同一份格式写（web/src/bridge），样例在 app/Tests/Samples/WindowMessages.json，三边的小测试照它核对。
public enum TrashAPI {
    /// POST 几条放进废纸篓、放回：正文 Trash，回 Undoable<MarkAPI.Marked>（真的变了的那几条，推给窗口）
    public static let trash = "/v1/items/trash"
    /// POST 彻底删除：正文 Purge（几条，或一个来源的整个废纸篓），只删废纸篓里的；回 Purged，不能撤销
    public static let purge = "/v1/items/purge"
    /// POST 撤销一步：正文 Undo，回 Undone；这一步撤过了、太早记不住了回 410（撤的时候分类名字被占了是 409，网页分得清：410 接着撤更早的一步，409 说为什么、这一步留着）
    public static let undo = "/v1/undo"

    /// POST 几个 GitHub 项目归档、恢复（GitHub这条线第 14 张）：正文 Archive，回 Undoable<MarkAPI.Marked>；别的来源的跳过。
    /// 归档的不在墙上、搜不到、不算进各种条数，内容都留着；清空废纸篓不动它们，purge 写编号能彻底删除。要归档的是 WindowAPI.items 的 ?archived=1
    public static let archive = "/v1/items/archive"

    public static let paths: Set<String> = [trash, purge, undo, archive]
    /// 一次最多几条（和列表一段一样多）
    public static let maxIds = WindowAPI.maxLimit
    /// 后台最多记几步撤销
    public static let maxUndo = 100

    public struct Trash: Codable, Sendable, Equatable {
        public var ids: [Int64]
        /// true 放进废纸篓，false 从废纸篓放回
        public var trashed: Bool
        public init(ids: [Int64], trashed: Bool) {
            self.ids = ids
            self.trashed = trashed
        }
    }

    public struct Archive: Codable, Sendable, Equatable {
        public var ids: [Int64]
        /// true 归档，false 恢复
        public var archived: Bool
        public init(ids: [Int64], archived: Bool) {
            self.ids = ids
            self.archived = archived
        }
    }

    /// 为什么归档的：用户自己归的，或者在 GitHub 上取消了星标，himind 归的
    public enum Why: String, Codable, Sendable { case user, unstarred }

    /// ids、source 写一样：彻底删除这几条（不在废纸篓里、也没归档的不删），或者清空这个来源的废纸篓
    public struct Purge: Codable, Sendable, Equatable {
        public var ids: [Int64]?
        public var source: String?
        public init(ids: [Int64]? = nil, source: String? = nil) {
            self.ids = ids
            self.source = source
        }
    }

    public struct Purged: Codable, Sendable, Equatable {
        /// 真删掉的那几条（不在废纸篓里的、已经没有了的不在里面），照列表的顺序
        public var purged: [Int64]
        public init(purged: [Int64]) { self.purged = purged }
    }

    public struct Undo: Codable, Sendable, Equatable {
        public var undo: Int64
        public init(undo: Int64) { self.undo = undo }
    }

    public struct Undone: Codable, Sendable, Equatable {
        /// 撤回来以后变了的那几条（已经彻底删掉的不在里面），推给窗口
        public var changed: [Int64]
        /// 分类变了（撤掉新建的、放回删掉的）：窗口重新要一遍分类
        public var categories: Bool
        public init(changed: [Int64], categories: Bool = false) {
            self.changed = changed
            self.categories = categories
        }
    }
}

/// 能撤的操作的回话：原来的回话（Value 的那几个字段）再多一个 undo（撤销编号）；什么都没变、不记撤销的没有 undo
public struct Undoable<Value: Codable & Sendable & Equatable>: Codable, Sendable, Equatable {
    public var value: Value
    public var undo: Int64?

    public init(_ value: Value, undo: Int64?) {
        self.value = value
        self.undo = undo
    }

    private enum Keys: String, CodingKey { case undo }

    public init(from decoder: Decoder) throws {
        value = try Value(from: decoder)
        undo = try decoder.container(keyedBy: Keys.self).decodeIfPresent(Int64.self, forKey: .undo)
    }

    public func encode(to encoder: Encoder) throws {
        try value.encode(to: encoder)
        var fields = encoder.container(keyedBy: Keys.self)
        try fields.encodeIfPresent(undo, forKey: .undo)
    }
}
