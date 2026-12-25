import Foundation

// 分类（第 1 段第 13 张工单，CONTEXT.md「分类」）：用户给收藏划的类；一条可以同时在几个分类里。
// 图片、GitHub 各有自己的一套（own，图片页第 02 张），别的来源共用一套：一条收藏只能放进它的来源用的那一套，用哪一套照来源认、不另外记。
// 网页经外框转过来（docs/adr/0007），后台只收不带 Origin 的。按分类看列表、时间轴是 WindowAPI.items 的 ?category=，
// 各来源每个分类几条在 MarkAPI.tallies 里。分类只记在核心库，不写进 内容.md（规格「资料库」），插件重新抓取也不碰。
// 分类能再分一层（快速决策和技能第 09 张）：子分类写着 parent，排在上一层后面；看上一层、数它几条时连它的子分类一起算。
// 网页那边照同一份格式写（web/src/bridge），样例在 app/Tests/Samples/WindowMessages.json，三边的小测试照它核对。
public enum CategoryAPI {
    /// GET 全部分类，照侧栏的顺序（子分类紧跟在上一层后面），回 Categories；
    /// POST 新建一个（排在同一层的最后）：正文 Naming（不写 id，写 parent 是建在它下面，写 source 是建在这个来源用的那一套里），回 Category
    public static let categories = "/v1/categories"
    /// POST 改名：正文 Naming，回 Category
    public static let rename = "/v1/categories/rename"
    /// POST 换图标（待定第 32 张）：正文 Icon，回 Category。不能撤（和改名一样）
    public static let icon = "/v1/categories/icon"
    /// POST 改说明（快速决策和技能第 05 张）：正文 Note，回 Category。不能撤（和改名一样）
    public static let note = "/v1/categories/note"
    /// POST 删掉一个：正文 Removing；里面的收藏不删，只是不在这个分类里了。回 Removed，原来在里面的几条推给窗口
    public static let remove = "/v1/categories/delete"
    /// POST 排顺序：正文 Order（一套里全部分类的编号，照新的顺序；子分类还得跟在自己的上一层后面），回 Categories（各套都在）
    public static let order = "/v1/categories/order"
    /// POST 挪到别的分类下面、挪回最上层：正文 Move，回 Categories。不能撤（和改名、排顺序一样，再挪回去就行）
    public static let move = "/v1/categories/move"
    /// POST 几条放进、移出一个分类：正文 Filing，回 MarkAPI.Marked（真的变了的那几条，推给窗口）
    public static let file = "/v1/items/file"

    /// POST 停用一个（GitHub这条线第 17 张）：正文 Shelving，从名单里拿下来、AI 不再往里放，里面的搬到别的分类；子分类一起停。回 Removed（能撤）
    public static let shelve = "/v1/categories/shelve"
    /// GET 停用着的，回 Shelf；POST 重新启用一个：正文 Shelving（只写 id，是 Shelf 里的编号），放回原来的位置、里面是空的，回 Category
    public static let shelf = "/v1/categories/shelf"

    public static let paths: Set<String> = [categories, rename, icon, note, remove, order, move, file, shelve, shelf]
    /// 名字最多几个字（侧栏、工具栏放不下的截掉，这里只防贴进来一大段）
    public static let maxName = 40
    /// 图标名：工具/分类图标名单.tsv 的「名字」那一栏，英文字母、数字，最多几个字。后台不认名单（名单在网页里），
    /// 名单里没有了的（删掉、改名了）网页当作没挑过、照名字自动配
    public static let maxIcon = 40
    /// 有自己一套分类的来源。加一个要同时加进网页的 bridge/lib/categoryProtocol.ts（样例 categorySets 核对两边一样）
    public static let own = ["image", "github"]
    /// 这个来源的收藏用哪一套：有自己一套的写来源的编号，共用的是 nil
    public static func set(of source: String) -> String? { own.contains(source) ? source : nil }
    /// 说明最多几个字：每判断一条收藏，每个分类的说明都要发一遍，长了又慢又贵
    public static let maxNote = 300

    public struct Category: Codable, Sendable, Equatable {
        public var id: Int64
        public var name: String
        /// 名字每个字（词）拼音的头一个字母，小写：搜索面板、⌘K 里打首字母能找到（第 19 张工单，和作者的 initials 一个算法）
        public var initials: String
        /// 用户自己挑的图标（待定第 32 张）；没挑过不写，网页照名字自动配
        public var icon: String?
        /// 它在哪个分类下面；最上层的不写
        public var parent: Int64?
        /// 这个分类收什么、不收什么，写给 AI 看的（自动放分类时带上）；没写过不写
        public var note: String?
        /// 是哪个来源自己那一套里的（own）；各来源共用的不写
        public var source: String?
        public init(id: Int64, name: String, initials: String, icon: String? = nil, parent: Int64? = nil, note: String? = nil, source: String? = nil) {
            self.id = id
            self.name = name
            self.initials = initials
            self.icon = icon
            self.parent = parent
            self.note = note
            self.source = source
        }
    }

    public struct Categories: Codable, Sendable, Equatable {
        /// 照侧栏的顺序
        public var categories: [Category]
        public init(categories: [Category]) { self.categories = categories }
    }

    /// 新建（不写 id，parent 是建在哪个分类下面，source 是正在看哪个来源：建在它用的那一套里，写了 parent 的跟着上一层）、改名（写 id）
    public struct Naming: Codable, Sendable, Equatable {
        public var id: Int64?
        public var name: String
        public var parent: Int64?
        public var source: String?
        public init(id: Int64? = nil, name: String, parent: Int64? = nil, source: String? = nil) {
            self.id = id
            self.name = name
            self.parent = parent
            self.source = source
        }
    }

    /// 挪到 parent 下面（排在最后）；写 null 是挪回最上层（排在原来那个上一层后面）
    public struct Move: Codable, Sendable, Equatable {
        public var id: Int64
        public var parent: Int64?
        public init(id: Int64, parent: Int64?) {
            self.id = id
            self.parent = parent
        }
    }

    /// 换图标：icon 写 null 是改回照名字自动配
    public struct Icon: Codable, Sendable, Equatable {
        public var id: Int64
        public var icon: String?
        public init(id: Int64, icon: String?) {
            self.id = id
            self.icon = icon
        }
    }

    /// 改说明；note 写 null 是删掉说明
    public struct Note: Codable, Sendable, Equatable {
        public var id: Int64
        public var note: String?
        public init(id: Int64, note: String?) {
            self.id = id
            self.note = note
        }
    }

    /// 删掉一个分类。children 写 true 是连子分类一起删；不写、false 是子分类升到最上层
    public struct Removing: Codable, Sendable, Equatable {
        public var id: Int64
        public var children: Bool?
        public init(id: Int64, children: Bool? = nil) {
            self.id = id
            self.children = children
        }
    }

    /// 停用一个分类；to 是里面的搬到哪个分类，不写是尚未归类
    public struct Shelving: Codable, Sendable, Equatable {
        public var id: Int64
        public var to: Int64?
        public init(id: Int64, to: Int64? = nil) {
            self.id = id
            self.to = to
        }
    }

    /// 停用着的，后停的在前
    public struct Shelf: Codable, Sendable, Equatable {
        public var shelved: [Shelved]
        public init(shelved: [Shelved]) { self.shelved = shelved }
    }

    public struct Shelved: Codable, Sendable, Equatable {
        /// 不是分类的编号
        public var id: Int64
        public var name: String
        public var icon: String?
        public var note: String?
        public var source: String?
        /// 一起停用的子分类叫什么
        public var children: [String]
        public var at: Date
        public init(id: Int64, name: String, icon: String? = nil, note: String? = nil, source: String? = nil, children: [String] = [], at: Date) {
            self.id = id
            self.name = name
            self.icon = icon
            self.note = note
            self.source = source
            self.children = children
            self.at = at
        }
    }

    public struct Removed: Codable, Sendable, Equatable {
        /// 原来在这个分类里的那几条（一起删的子分类里的也算；撤销时放回去用，第 15 张工单）
        public var items: [Int64]
        public init(items: [Int64]) { self.items = items }
    }

    public struct Order: Codable, Sendable, Equatable {
        public var ids: [Int64]
        public init(ids: [Int64]) { self.ids = ids }
    }

    public struct Filing: Codable, Sendable, Equatable {
        public var ids: [Int64]
        public var category: Int64
        /// true 放进去，false 移出来
        public var add: Bool
        public init(ids: [Int64], category: Int64, add: Bool) {
            self.ids = ids
            self.category = category
            self.add = add
        }
    }
}
