import Foundation

// 后台自己几块之间递的（样例 split、settle）：拆好了、沉淀好了，都交给「存」。交的只写要存什么，对不对由「存」把关：
// 原话回全文里逐句核对，用户定过的那一栏不动。没收下的写在回话的 refused 里，为什么也写清楚。
extension Knowledge {
    /// 一条收藏给 AI 看的全文（Library.knowledgeText）
    struct FullText: Sendable, Equatable {
        /// 哪条收藏（Item.key）
        var key: String
        /// 开头几行：来源、作者、发于、标题、网址、himind 记下的；空一行，接原文
        var text: String
        /// 原文的指纹，交回来时写进 Split.textVersion
        var version: String
    }

    /// 等着沉淀的一个条目和它附带的几句（Library.knowledgePending）
    struct Pending: Sendable, Equatable {
        struct Said: Sendable, Equatable {
            var id: String
            var text: String
            var kind: Kind
            var from: Origin?
            var who: String?
            var quotes: [String]
        }

        var entry: String
        var title: String
        var summary: String
        /// 利害关系：只有这样的人撑着的一句，标「单一来源」
        var stake: String?
        var direction: DirectionRef
        var item: Item
        var claims: [Said]
    }

    /// 一条收藏照一个方向拆完了
    struct Split: Codable, Sendable, Equatable {
        struct Claim: Codable, Sendable, Equatable {
            var text: String
            var kind: Kind
            var from: Origin?
            var who: String?
            var quotes: [String]
        }

        struct Entry: Codable, Sendable, Equatable {
            var title: String
            var summary: String
            var stake: String?
            var fields: [Field]
            var body: String
            var media: [Media]?
            var quotes: [String]
            var claims: [Claim]
        }

        /// 哪条收藏（Item.key）
        var item: String
        /// 照哪一版全文拆的（Library.knowledgeText 给的 version）
        var textVersion: String
        var direction: String
        var directionVersion: String
        var model: String
        var entries: [Entry]
        /// 没有可拆的：一句为什么
        var none: String?
    }

    struct SplitReply: Codable, Sendable, Equatable {
        struct Refused: Codable, Sendable, Equatable {
            var text: String
            var why: String
        }

        /// 条目的号，和交来的一样多、一样的先后
        var entries: [String]
        /// 收下的说法的号
        var claims: [String]
        var refused: [Refused]
    }

    /// 沉淀了一回：几步要么全成，要么全不成。ref 给这一步建的东西起个临时的名（$1），后面几步拿它指
    struct Settle: Codable, Sendable, Equatable {
        struct Step: Codable, Sendable, Equatable {
            enum Action: String, Codable, Sendable, CaseIterable {
                /// 新建分支、下级分支：to 是上一层，name、takes、excludes
                case branch
                /// 新建主题：to、name
                case topic
                /// 主题里添一面：topic、name。first 是排在最前头。「从哪开始」「结论」「常见误解」「有争议」这几面不装说法，用户删掉了的不再添
                case facet
                /// 添一句说法：facet、said（条目里的哪一句）、text、kind。mark、why、checked 可以不写：观点记 opinion，别的记 single。
                /// 查证时改对的一句没有哪条收藏这么说：不写 said，这时 text、checked 不能空
                case claim
                /// 又有一条这么说（或者说得相反）：claim、said、relation。那一句的字不改
                case support
                /// 查证过了，换标记：claim、mark、why、checked。大意对、数旧了的带上 text，把字改准
                case check
                /// 收藏里原来那句和查到的差在哪：said、fault、why。没写 fault 的是对得上了，以前记的去掉
                case remark
                /// 这个条目的总评，能信多少：text 是短短一句，why 是一两句话
                case review
                /// 写一面的那一段（有了就重写）：facet、text。引到的几句记成写进正文了
                case write
                /// 不装说法的一面（「有争议」）没有要写的了：facet，收掉 AI 写的那段，面留着
                case clear
                /// 一句没写进正文：claim、why，topic 是哪一页的正文（不写的是它头一处那一页）
                case unused
                /// 写主题的一句话：topic、text
                case line
                /// 一节收着时写的那一句：facet、text
                case brief
                /// 一行的小名字、短句，只补没有的：claim、topic、name、text
                case label
                /// 一页换成一行一件事：topic。几节里 AI 写的一段段收掉，用户改过的留着
                case rows
                /// 用户在一页上改过一行，整句跟着他改成一样的意思：claim、text；写了 topic 的是那一页上的短句。没在等的不收
                case reword
                /// 还缺什么：topic、text、why
                case gap
                /// 不缺了：gap
                case filled
                /// 两个主题有关：topics、why
                case relate
                /// 一句挪到同一个主题的另一面：claim、facet
                case move
                /// 一句也放到另一页上：claim、facet（那一页的一面）。改这一句，几页都变；那一页上已经有它的不动
                case place
                /// 一个主题里几面换先后：topic、facets。没写到的几面留在原来的位置
                case order
                /// 放不准的进待归类：claims、name、why、near。放进已有的一格写 to（name 写了就是改名）；哪根主干都不收的写 trunk
                case wait
                /// 不上树，留在知识库里：claims、why
                case skip
            }

            /// 想添的主干。同名的已经提过就算同一根，收什么、不收什么认头一回写的
            struct Trunk: Codable, Sendable, Equatable {
                var name: String
                var takes: String?
                var excludes: String?
            }

            var op: Action
            var to: String?
            var topic: String?
            var facet: String?
            var claim: String?
            var gap: String?
            var said: String?
            var claims: [String]?
            var facets: [String]?
            var topics: [String]?
            var near: [String]?
            var name: String?
            var text: String?
            var kind: Kind?
            var mark: Mark?
            var relation: Relation?
            var fault: Fault?
            var why: String?
            var checked: [Check]?
            var takes: String?
            var excludes: String?
            var trunk: Trunk?
            var ref: String?
            var first: Bool?
        }

        /// 从哪个条目来；没写的是照树上的说法写正文，这一回不进「最近更新」，只在那个主题的更新记录里
        var entry: String?
        var model: String
        /// 更新记录里那几句由「存」照这几步写。一句说法正在待归类里、又被 claim 或 support 指着的，自己离开那一格
        var ops: [Step]
    }

    struct SettleReply: Codable, Sendable, Equatable {
        struct Refused: Codable, Sendable, Equatable {
            /// 第几步（从 0 数）
            var at: Int
            var why: String
        }

        var turn: String
        /// 临时的名 → 真的号
        var made: [String: String]
        var refused: [Refused]
    }
}
