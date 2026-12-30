import Foundation

// 条目：一条收藏照一个拆解方向拆出来的一份（样例 directions、entries、entry、item）。
extension Knowledge {
    /// 拆解方向。用户自己的东西，一份一个 MD，放在资料库「拆解方向」文件夹里（DirectionFiles）
    struct Direction: Codable, Sendable, Equatable {
        /// 拆出来的主要拿来做什么：查、复制、读、挑、打开。列表照它排
        enum Use: String, Codable, Sendable, CaseIterable { case look, copy, read, pick, open }

        /// 要用户填的一格：拼说明时换进〔写给谁看〕；还没填的没有 text
        struct Blank: Codable, Sendable, Equatable {
            var name: String
            var text: String?
        }

        var id: String
        var name: String
        var icon: String
        /// 什么时候用：快速决策靠这一句替用户勾好
        var when: String
        var whenNot: String?
        var use: Use
        /// 列表照哪一栏分组
        var group: String?
        /// 开着没有：关了的存的时候不列出来，拆过的照旧看得到
        var on: Bool
        /// 默认勾上
        var preset: Bool
        /// 里面的说法沉淀到知识树上
        var settles: Bool
        /// 拆出来的都长到知识树上，不单独列一页：自带的「知识点」开着沉淀时。别的不带
        var onTree: Bool?
        /// 窗口里怎么叫它，和 name 不一样才带（name 拼进给 AI 的说明里，不能跟着改）
        var label: String?
        /// himind 自带的
        var builtin: Bool
        /// 自带的说明改过了（和现在内置的那一份不一样）；没改过、自己建的不带
        var edited: Bool?
        /// 说明的指纹；只改头上那几行不算改版
        var version: String
        /// 给 AI 的说明
        var body: String
        /// 要用户填的几格；没有的不写
        var blanks: [Blank]?
        /// 拆出了几个条目
        var entries: Int
        /// 其中照旧说明拆的几个
        var outdated: Int
        /// 用法是「挑」的方向（选题）：未写、已写、已过时各几个
        var ideas: Ideas?
    }

    struct Ideas: Codable, Sendable, Equatable {
        var unwritten: Int
        var written: Int
        var passed: Int
    }

    struct Directions: Codable, Sendable, Equatable {
        var directions: [Direction]
        /// 词表：几个方向共用的几张单子，说明里写着「照词表里的「内容类型」挑一个」
        var words: [Words]
        /// 开着「每存一条，自己读一遍」：长到知识树的那个方向存的时候不列了。没开不带
        var studies: Bool?

        /// 存的时候列出来的几个
        var offered: [Direction] { directions.filter { $0.on && !(studies == true && $0.onTree == true) } }
    }

    struct Words: Codable, Sendable, Equatable {
        var name: String
        var items: [String]
    }

    struct DirectionRef: Codable, Sendable, Equatable {
        var id: String
        var name: String
        var icon: String
        /// 拆出来的长在知识树上，没有自己的列表（Direction.onTree）
        var onTree: Bool?
    }

    /// 只有一行字的短栏（价格、用途……）
    struct Field: Codable, Sendable, Equatable {
        /// 多长算短栏
        static let limit = 40

        var name: String
        var text: String
    }

    /// 能直接拿去用的那一份：一段字，或者一个网址
    struct Take: Codable, Sendable, Equatable {
        /// 列表里先给这么多字
        static let brief = 300

        var text: String?
        /// 字没给完
        var more: Bool?
        var url: String?
        /// 视频提示词里写着的：整条多少秒、第几秒换镜头（不写开头的 0）
        var seconds: Double?
        var cuts: [Double]?
    }

    /// 讲的是收藏里第几张图、第几段视频（从 1 数）
    struct Media: Codable, Sendable, Equatable {
        enum Kind: String, Codable, Sendable { case image, video }

        var kind: Kind
        var n: Int
        var thumb: String?
    }

    /// 一条选题写没写过、还来不来得及
    struct Idea: Codable, Sendable, Equatable {
        /// 未写、已写、已过时。只由用户标：日子过了也不替他改成已过时
        enum State: String, Codable, Sendable, CaseIterable { case unwritten, written, passed }

        var state: State
        /// 哪天标的；未写的没有
        var at: Date?
        /// 发出去的网址，标已写时填的
        var url: String?
        /// 照它写着的时效，最晚写到哪天（含那天）：「2026-12-20」。没写日子的没有
        var due: String?
        /// 还没写，那天已经过了
        var late: Bool?
    }

    /// 条目里的每个样子都有的几样
    struct EntryHead: Codable, Sendable, Equatable {
        var id: String
        var title: String
        var summary: String
        /// 利害关系：讲的东西是作者自己做的、在卖的
        var stake: String?
        var fields: [Field]
        var take: Take?
        var cover: String?
        /// 封面的宽、高：图没到就先占好位子
        var coverSize: [Int]?
        var item: Item
        var madeAt: Date
        var updatedAt: Date
        /// 用户改过
        var edited: Bool
        var starred: Bool
        /// 照旧说明拆的
        var outdated: Bool
        /// 长进了哪几个主题
        var topics: [Ref]
        /// 用法是「挑」的方向（选题）才有
        var idea: Idea?
    }

    struct Entries: Codable, Sendable, Equatable {
        typealias Row = Joined<EntryHead, Brief>

        struct Brief: Codable, Sendable, Equatable {
            /// 只有「主要用来＝查」的方向给
            var claims: [SaidBrief]?
        }

        struct Group: Codable, Sendable, Equatable {
            var name: String
            var entries: Int
        }

        var direction: DirectionRef
        var total: Int
        var offset: Int
        var groups: [Group]?
        var rows: [Row]
    }

    // MARK: - 条目附带的说法

    /// 条目附带的一句到哪一步了：等着沉淀、长到树上了、在待归类、不沉淀
    enum SaidState: String, Codable, Sendable {
        case pending, settled, waiting, skipped
    }

    struct SaidBrief: Codable, Sendable, Equatable {
        var id: String
        var text: String
        var kind: Kind
        var from: Origin?
        var who: String?
        var state: SaidState
        /// 长进了哪个主题
        var topic: Ref?
    }

    struct SaidRest: Codable, Sendable, Equatable {
        struct Settled: Codable, Sendable, Equatable {
            /// 树上的哪一句
            var claim: String
            var relation: Relation
        }

        var quotes: [Quote]
        var settled: Settled?
        /// 在待归类里的哪一格
        var waiting: String?
        /// AI 没让它上树的：为什么
        var why: String?
    }

    typealias Said = Joined<SaidBrief, SaidRest>

    // MARK: - 一个条目的页

    typealias Entry = Joined<EntryHead, EntryPage>

    struct EntryPage: Codable, Sendable, Equatable {
        struct Made: Codable, Sendable, Equatable {
            var directionVersion: String
            /// 照的是不是现在这一版说明
            var current: Bool
            var model: String
            var at: Date
        }

        var direction: DirectionRef
        /// 短栏以外的几栏，标准 MD，一栏一个「## 栏名」
        var body: String
        var media: [Media]?
        var quotes: [Quote]
        var claims: [Said]
        var made: Made
        var editedFields: [String]
        var ai: [String: String]?
        /// 同一条收藏拆出来的别的
        var siblings: [Sibling]
        /// 相近的
        var near: [Near]
    }

    struct Sibling: Codable, Sendable, Equatable {
        var id: String
        var title: String
        var direction: DirectionRef
    }

    struct Near: Codable, Sendable, Equatable {
        var id: String
        var title: String
        var direction: DirectionRef
        var item: Item
    }

    // MARK: - 一条收藏拆出了什么

    struct ItemEntries: Codable, Sendable, Equatable {
        struct One: Codable, Sendable, Equatable {
            var id: String
            var title: String
            var direction: DirectionRef
            var madeAt: Date
            var outdated: Bool
        }

        /// 照这个方向拆过，没有可拆的
        struct Nothing: Codable, Sendable, Equatable {
            var direction: DirectionRef
            var why: String
            var at: Date
        }

        struct Grown: Codable, Sendable, Equatable {
            var id: String
            var name: String
            var path: [String]
            /// 有几句长在那儿
            var claims: Int
        }

        /// 拆出的一句：长到了哪；没长上去的，为什么
        struct Say: Codable, Sendable, Equatable {
            var id: String
            var text: String
            var state: SaidState
            /// 长进了哪个主题（topics 里的）
            var topic: String?
            /// 他这一句站不站得住，和原文页上标的一样。没长上去的没有
            var mark: Standing?
            /// 在待归类里的哪一格
            var waiting: String?
            /// 没上树：为什么。用户自己移除的没有
            var why: String?
        }

        var item: Item
        /// 查证以后的总评；几份各有各的，写最要紧的那一份的（Original.entries 排头的）。没查证过的没有
        var verdict: String?
        var entries: [One]
        var none: [Nothing]
        var topics: [Grown]
        /// 待归类里有它几条
        var waiting: Int
        /// 一句一句，照在条目里的先后。不沉淀的方向拆出的不在里面：它们在自己那一页
        var says: [Say]?
    }
}
