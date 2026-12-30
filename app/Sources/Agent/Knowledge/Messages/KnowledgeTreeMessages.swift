import Foundation

// 树：全景、左栏、一个分支的页、一段一段的主题（样例 tree、branch、topics）。
extension Knowledge {
    /// 主干 › 分支 › 下级分支 › 主题，主题底下是方面（线上不单说它是哪一层，在主题里）
    enum Level: String, Codable, Sendable, CaseIterable {
        case trunk, branch, twig, topic, facet
    }

    struct Tree: Codable, Sendable, Equatable {
        /// 主题不到这么多个时，树里直接挂着每个主题（画叶子用）；多了只给数
        static let listLimit = 400

        var totals: Totals
        /// 待归类几条
        var waiting: Int
        /// 最近动过的几个主题
        var recent: [TopicBrief]
        var trunks: [Node]
        var river: River
    }

    struct Totals: Codable, Sendable, Equatable {
        /// 拆过的收藏几条
        var items: Int
        var entries: Int
        var topics: Int
        /// 写好了的主题
        var written: Int
        /// 最近七天树更新了几次，撤回的不算
        var recent: Int
    }

    /// 主干、分支、下级分支里的一处。topics、items、updatedAt 是它底下全部加起来的
    struct Node: Codable, Sendable, Equatable {
        var id: String
        var kind: Level
        var name: String
        var takes: String?
        var excludes: String?
        var topics: Int
        /// 底下的主题来自几条收藏（一条收藏进了几个主题只算一条）
        var items: Int
        /// 底下的主题最近一次变是什么时候；还没有主题的没有
        var updatedAt: Date?
        /// 下一层；只在整棵树里给
        var children: [Node]?
        /// 直接挂在它底下的主题；只在整棵树里、主题不太多时给
        var list: [Leaf]?
    }

    struct TopicBrief: Codable, Sendable, Equatable {
        var id: String
        var name: String
        /// 来自几条收藏
        var items: Int
        /// 写好了没有；没有的只有说法，没有正文
        var written: Bool
        var updatedAt: Date
    }

    /// 树上的一片叶子
    struct Leaf: Codable, Sendable, Equatable {
        var id: String
        var name: String
        var items: Int
        /// 有几个方面
        var facets: Int
        var written: Bool
        var updatedAt: Date
        /// 从河里哪几组来、各几条：[第几组, 几条]
        var heaps: [[Int]]
    }

    /// 收藏流到树上：先按存下的时间分成几组（最多八组），再看每组流到哪几个分支。还一个主题都没有时排的是整个收藏
    struct River: Codable, Sendable, Equatable {
        enum Grain: String, Codable, Sendable, CaseIterable { case week, month, quarter, half, year }

        struct Heap: Codable, Sendable, Equatable {
            /// 这一组从哪天起（2026-12-07）
            var start: String
            /// 拆过的收藏几条；还一个主题都没有时是一共收了几条
            var items: Int
            /// 其中还没上树的；还一个主题都没有时是还没拆过的
            var loose: Int
        }

        struct Flow: Codable, Sendable, Equatable {
            /// 流到哪个分支；主题直接挂在主干上的写主干
            var node: String
            /// 第几组
            var heap: Int
            var items: Int
        }

        var grain: Grain
        var heaps: [Heap]
        var flows: [Flow]
    }

    // MARK: - 一个分支的页

    struct Branch: Codable, Sendable, Equatable {
        struct Group: Codable, Sendable, Equatable {
            /// 下一层的一处；直接挂在这一处底下的主题自成一组，node 是它自己
            var node: Node
            /// 这一组一共几个主题；归在别的主题下面的不另算，写在那一行的 below 里
            var topics: Int
            /// 先给前几个
            var rows: [TopicRow]
        }

        var node: Node
        var path: [Ref]
        var groups: [Group]
    }

    struct Topics: Codable, Sendable, Equatable {
        var node: Node
        var path: [Ref]
        var total: Int
        var offset: Int
        var rows: [TopicRow]
    }

    /// 主题列表里的一行
    struct TopicRow: Codable, Sendable, Equatable {
        struct Facet: Codable, Sendable, Equatable {
            var name: String
            var updatedAt: Date
        }

        /// 各种标记几句
        struct Marks: Codable, Sendable, Equatable {
            var confirmed = 0, single = 0, disputed = 0, wrong = 0, opinion = 0
        }

        var id: String
        var name: String
        /// 一句话说完；还没写的没有
        var line: String?
        /// 直接归在它下面的几页；没有的不写
        var below: [Below]?
        var items: Int
        var written: Bool
        var starred: Bool
        var marks: Marks
        /// 几句现在说不准；没有的不写
        var doubts: Int?
        var facets: [Facet]
        var updatedAt: Date
    }

    /// 归在一页下面的一页。short 是写在上面那一页里时的叫法：和它重的字不写（KnowledgeWording.shorts）
    struct Below: Codable, Sendable, Equatable {
        var id: String
        var name: String
        var short: String?
    }
}
