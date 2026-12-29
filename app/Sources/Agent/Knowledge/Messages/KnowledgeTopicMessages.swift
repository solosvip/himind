import Foundation

// 一个主题的一页（样例 topic）：一行里那几样，加上段落、说法、撑着它们的条目、还缺的、相关、更新记录。
extension Knowledge {
    typealias Topic = Joined<TopicRowHead, TopicPage>

    /// 页上要的那几样和列表里一样，方面另带着号（段落、说法照它归）
    struct TopicRowHead: Codable, Sendable, Equatable {
        var id: String
        var name: String
        var line: String?
        var items: Int
        var written: Bool
        var starred: Bool
        var marks: TopicRow.Marks
        var updatedAt: Date
    }

    struct TopicPage: Codable, Sendable, Equatable {
        var path: [Ref]
        var facets: [Facet]
        /// 来自哪几条收藏
        var sources: [Item]
        /// 几处来源，数的是几个人：同一个人写的几条算一处，几条转的是同一处也算一处
        var voices: Int
        /// 其中查证过的，各能信多少
        var verdicts: [Verdict]?
        var claims: [Claim]
        var paragraphs: [Paragraph]
        /// 能直接拿去用的条目（相关资源）；一个都没有的不写
        var uses: [Uses]?
        var gaps: [Gap]
        var related: [Related]
        var history: [History]
        /// 用户定过的几栏（name、line），AI 不改
        var editedFields: [String]
        /// 用户改过的那几栏，AI 原来写的是什么
        var ai: [String: String]?
        /// 上回更新正文没写成：为什么、会不会自己再来
        var trouble: String?
    }

    struct Facet: Codable, Sendable, Equatable {
        var id: String
        var name: String
        var updatedAt: Date
    }

    /// 树上的一句说法
    struct Claim: Codable, Sendable, Equatable {
        var id: String
        var facet: String
        var kind: Kind
        var text: String
        var mark: Mark
        /// 凭什么这么标
        var why: String
        /// 哪几个条目撑着它。查证时改对的一句，可能没有哪条收藏这么说：这里空着，出处在 checked
        var supports: [Support]
        /// 查证时翻过哪几处
        var checked: [Check]
        var editedFields: [String]
        var ai: [String: String]?
        /// 没写进正文：为什么
        var unused: String?
    }

    /// 撑着一句说法的一处：哪个条目里的哪一句
    struct Support: Codable, Sendable, Equatable {
        /// 条目附带的那句说法的号
        var claim: String
        var entry: String
        var title: String
        /// 哪条收藏（Item.key，页上的 sources 里有）
        var item: String
        var relation: Relation
        /// 他当时是怎么说的
        var text: String
        var from: Origin?
        var who: String?
        /// 利害关系
        var stake: String?
        var quotes: [Quote]
        /// 查证下来，他这句差在哪；对得上的、没查过的没有
        var fault: Fault?
        var note: String?
        /// 用户把这个条目移出知识库了
        var removed: Bool?
        /// 这个条目没有自己的一页，它的话都长在知识树上：要看它，看那条收藏的原文
        var onTree: Bool?
    }

    struct Paragraph: Codable, Sendable, Equatable {
        var id: String
        /// 写的是哪一面；用户自己加的可以不归哪一面
        var facet: String?
        var by: Hand
        /// 标准 MD，[^s…] 放在那句说法撑着的话后面
        var text: String
        /// 它说的那几句后来变了，等着重写
        var stale: Bool?
        /// 用户改过的段：AI 原来写的是什么（自己添的段没有）
        var ai: [String: String]?
    }

    /// 相关资源里的一组：同一个拆解方向的几个条目
    struct Uses: Codable, Sendable, Equatable {
        struct One: Codable, Sendable, Equatable {
            var id: String
            var title: String
            var summary: String
            /// 当场能拿走的：能照着填的一段（text），或者一个网址（url）；没有的不写
            var take: Take?
        }

        var direction: DirectionRef
        var use: Direction.Use
        var rows: [One]
    }

    struct Gap: Codable, Sendable, Equatable {
        var id: String
        var text: String
        var why: String
    }

    struct Related: Codable, Sendable, Equatable {
        var topic: Ref
        var why: String
        var by: Hand
    }

    struct History: Codable, Sendable, Equatable {
        /// 哪一回（拿它就能退）
        var turn: String
        var at: Date
        var text: String
    }
}
