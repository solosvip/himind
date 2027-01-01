import Foundation

/// 知识库的消息（KnowledgeAPI 各条回什么、himind 自己几块之间递什么）。字段照 WindowAPI.encoder 转成下划线，没有的不写。
/// 样例在 app/Tests/Samples/knowledge/，KnowledgeSamplesTests 守着：每一份读得进、写回去一字不差。
/// 这个文件是几处都用的小件。
///
/// 号：一串不透明的字，生下来就定，改名、挪位置都不变。第一个字母只为人看着方便：
/// d 方向、e 条目、c 条目附带的说法、n 主干到主题、f 方面、s 树上的说法、p 段、g 还缺的、w 待归类、r 一回。
enum Knowledge {
    /// 一处：号和名字
    struct Ref: Codable, Sendable, Equatable {
        var id: String
        var name: String
    }

    /// 一处和它在树上的位置（上面几层的名字）
    struct Place: Codable, Sendable, Equatable {
        var id: String
        var name: String
        var path: [String]
    }

    /// 是哪条收藏。彻底删掉的没有 id（点不开），作者、标题、网址还在
    struct Item: Codable, Sendable, Equatable {
        enum State: String, Codable, Sendable { case here, trashed, archived, deleted }

        /// 多少人看过、多少人存了：拆的那一刻从原件里记下的，以后不跟着变。平台没给的那样不写
        struct Stats: Codable, Sendable, Equatable {
            var views: Int?
            var saves: Int?
        }

        /// 来源/平台编号：换了电脑也不变，几处之间都拿它认
        var key: String
        var id: Int64?
        var source: String
        var sourceId: String
        var author: String
        var title: String
        var savedAt: Date
        /// 原文哪天发的；原文没写日子的、彻底删掉的不写
        var publishedAt: Date?
        var url: String
        var state: State
        var stats: Stats?
    }

    /// 原文里照抄的一句。原文后来改了：changed 认得出、now 是现在的样子；missing 是原文里没有这句了
    struct Quote: Codable, Sendable, Equatable {
        enum State: String, Codable, Sendable { case found, changed, missing }

        var text: String
        var state: State
        var now: String?
        /// 外文的原话，中文意思；页上先写它，原话跟在下面
        var zh: String?
    }

    /// 说法的类别
    enum Kind: String, Codable, Sendable, CaseIterable {
        case method = "做法", fact = "事实", data = "数据", opinion = "观点"
    }

    /// 这句话作者从哪知道的：亲历、作者说、转述（转述的另写 who）。几条收藏转的是同一处，只算一个来源
    enum Origin: String, Codable, Sendable, CaseIterable {
        case lived = "self", author, relayed
    }

    /// 树上一句说法的标记：已证实、单一来源、有争议、有误、观点
    enum Mark: String, Codable, Sendable, CaseIterable {
        case confirmed, single, disputed, wrong, opinion

        /// 和它说得相反的那一句算什么：它对，那一句就不对
        var opposite: Mark { self == .confirmed ? .wrong : self == .wrong ? .confirmed : .disputed }
    }

    /// 条目里的一句怎么撑着树上的一句：同一句、补充、相反
    enum Relation: String, Codable, Sendable, CaseIterable {
        case same, adds, against
    }

    /// 谁写的、谁改的
    enum Hand: String, Codable, Sendable {
        case ai, user
    }

    /// 查证时翻过的一处：says 是那一页怎么说的，quote 是页上的原话（有就存），on 是哪天（2026-12-20）。
    /// role、name 是哪种、叫什么：v0.4.829 以前查的没记
    struct Check: Codable, Sendable, Equatable {
        /// 原始出处；不相干的人自己试过、核实过的（第三方）
        enum Role: String, Codable, Sendable { case origin, third }

        var url: String
        var says: String
        var quote: String?
        var on: String
        var role: Role?
        var name: String?
    }

    /// 收藏里原来那句和查到的差在哪：有遗漏、有误、已过时
    enum Fault: String, Codable, Sendable, CaseIterable { case missing, wrong, outdated }

    /// 一条收藏查证以后的总评：能信多少。text 是短短一句结论，why 是一两句话
    struct Verdict: Codable, Sendable, Equatable {
        /// 哪条收藏（Item.key）、哪个条目
        var item: String
        var entry: String
        var text: String
        var why: String
    }

    /// 两份字段并在一层里写（一页是「一行」加别的几样）
    @dynamicMemberLookup
    struct Joined<First: Codable & Sendable & Equatable, Rest: Codable & Sendable & Equatable>: Codable, Sendable, Equatable {
        var first: First
        var rest: Rest

        init(_ first: First, _ rest: Rest) {
            self.first = first
            self.rest = rest
        }

        init(from decoder: Decoder) throws {
            first = try First(from: decoder)
            rest = try Rest(from: decoder)
        }

        func encode(to encoder: Encoder) throws {
            try first.encode(to: encoder)
            try rest.encode(to: encoder)
        }

        subscript<Value>(dynamicMember path: KeyPath<First, Value>) -> Value { first[keyPath: path] }
        subscript<Value>(dynamicMember path: KeyPath<Rest, Value>) -> Value { rest[keyPath: path] }
    }
}
