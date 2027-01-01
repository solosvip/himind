import Foundation

// 一个主题的一页（样例 topic）：一行里那几样，加上段落、说法、撑着它们的条目、还缺的、相关、更新记录。
// 不算数了的旧说法、时间线在 KnowledgePastMessages。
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
        /// 主干、分支；上面还有主题的写在 above
        var path: [Ref]
        /// 归在哪几页下面，从上往下；自己下面又有哪几页
        var above: [Ref]?
        var below: [Below]?
        /// 别的叫法
        var aliases: [String]?
        var facets: [Facet]
        /// 来自哪几条收藏
        var sources: [Item]
        /// 几处来源，数的是几个人：同一个人写的几条算一处，几条转的是同一处也算一处
        var voices: Int
        /// 其中查证过的，各能信多少
        var verdicts: [Verdict]?
        var claims: [Claim]
        /// 以前写在这一页、现在不算数了的，新的在前（Claim.was、Moment.olds 指着这里）
        var past: [Past]?
        /// 这件事是怎么走到今天的，最近的在前；没有变化可写的不写
        var timeline: [Moment]?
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
        /// 和助手一起整理出来的：页上带着的原图；整理过的几回，新的在前；收藏里又有哪几条和它有关、还没写进来（收藏的编号）
        var shots: [Shot]?
        var together: [Together]?
        var more: [Int64]?
    }

    struct Facet: Codable, Sendable, Equatable {
        var id: String
        var name: String
        var updatedAt: Date
        /// 收着的时候写的那一句：这一节讲了什么。还没写的没有
        var line: String?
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
        /// 在自己那一节里照一行写，不等 AI 写成正文（知识库第 35 张）
        var row: Bool?
        /// 一行左边的小名字、右边的短句。整句改了、短句没跟着改的不给短句：页上写整句
        var label: String?
        var short: String?
        /// 只在什么条件下算数；从哪天起、到哪天为止（2026-08-15、2026-08）
        var holds: String?
        var since: String?
        var until: String?
        /// 现在说不准：为什么
        var doubt: String?
        /// 用户自己定过的一句，AI 不动它；后来有收藏说得不一样，写在旁边
        var newer: Newer?
        /// 哪条收藏一来说不准了、有了新的说法（Item.key）
        var over: String?
        /// 整份留着的（表、步骤、诗），原样看原文
        var whole: Bool?
        /// 原来是哪几句，新的在前
        var was: [String]?
        /// 还放在哪几页
        var also: [Ref]?
    }

    /// 有了新的说法：为什么，新的是页上哪一句
    struct Newer: Codable, Sendable, Equatable {
        var why: String
        var claim: String?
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
        /// 他说的是原来那句，改成现在这样时跟过来的：不算撑着现在这句
        var was: Bool?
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
