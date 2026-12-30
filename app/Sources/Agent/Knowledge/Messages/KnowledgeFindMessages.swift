import Foundation

// 「找」回的消息（工单 知识库 06，样例 find.json）：主题、树上的说法、条目三串，各自最像的在最前。
extension Knowledge {
    struct Found: Codable, Sendable, Equatable {
        /// 按意思那一路还没算（向量模型还没起好）：这一回先给按字的，带 wait=1 再问一次
        var thinking: Bool?
        /// 这一回只按字找的：没开语义搜索、还一段向量都没算好、向量服务出了错
        var wordsOnly: Bool?
        /// 为了找，后台先停下让内存的那几件活（窗口弹提示条，和按意思搜收藏一样）
        var paused: String?
        /// 最像的也说不准是不是，又没有哪一样整句写着它：窗口在最前面说一声
        var near: Bool?
        var topics: [TopicHit]
        var claims: [ClaimHit]
        var entries: [EntryHit]

        struct TopicHit: Codable, Sendable, Equatable {
            var id: String
            var name: String
            var line: String?
            /// 上面几层，从主干往下
            var path: [Ref]
        }

        struct ClaimHit: Codable, Sendable, Equatable {
            var id: String
            var text: String
            var mark: Mark
            /// 长在哪个主题上
            var topic: Ref
            /// 不算数了的一句：别当成现在的说
            var struck: Struck?
        }

        /// 怎么不算数的，和 Past 里的几样一个意思
        struct Struck: Codable, Sendable, Equatable {
            var state: Past.State
            var until: String?
            var why: String
            /// 现在看哪一句；连着换过几回的是最后那一句
            var now: Now?
            /// 哪条收藏一来，它就不算数了（Item.key）
            var over: String?
        }

        struct Now: Codable, Sendable, Equatable {
            var id: String
            var text: String
            var mark: Mark
        }

        struct EntryHit: Codable, Sendable, Equatable {
            var id: String
            var title: String
            var summary: String
            var direction: DirectionRef
            /// 长进了哪几个主题
            var topics: [Ref]
        }
    }
}
