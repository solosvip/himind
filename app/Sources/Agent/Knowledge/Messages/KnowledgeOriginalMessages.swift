import Foundation

// 一条收藏的原文，长在树上的几句标在字上（样例 original）。
extension Knowledge {
    /// 收藏里他的那一句站不站得住：查出来差在哪的照那个写，别的照树上那一句的标记
    enum Standing: String, Codable, Sendable, CaseIterable {
        case confirmed, single, disputed, wrong, missing, outdated, opinion
    }

    struct Original: Codable, Sendable, Equatable {
        /// 拆出来的一份，各有各的总评；没查证过的没有 verdict、why
        struct One: Codable, Sendable, Equatable {
            var id: String
            var title: String
            var summary: String
            var verdict: String?
            var why: String?
            /// 它的话都长在知识树上，没有自己的一页
            var onTree: Bool?
        }

        /// 在原文的第几段、第几个字到第几个字（从 0 数，照 UTF-16，和网页里的字串一样数）
        struct Place: Codable, Sendable, Equatable {
            var block: Int
            var from: Int
            var to: Int
        }

        /// 他的一句，长成了树上的哪一句。同一条收藏的几份说的是同一回事，合成一处
        struct Note: Codable, Sendable, Equatable {
            /// 树上的哪一句
            var claim: String
            var entry: String
            var mark: Standing
            /// 他当时是怎么说的
            var text: String
            var why: String
            /// 查证时翻过哪几处
            var checked: [Check]
            var topic: Ref
            var facet: String
            /// 没写进正文：为什么
            var unused: String?
            /// 当时的原话
            var quotes: [String]
            /// 现在在原文哪儿；原文没了、改得找不到了是空的
            var at: [Place]
        }

        var item: Item
        /// 总评写在最前的那份排头
        var entries: [One]
        /// 现在的原文，一段一段：标题自己一段、前面带「# 」，代码块整块一段，别的照空行分。彻底删掉的、读不出来的没有
        var text: [String]?
        /// 〔图 1〕〔视频 1〕的小图，只写有小图的
        var media: [Media]?
        /// 照在原文里的先后，找不到的在最后
        var notes: [Note]
    }
}
