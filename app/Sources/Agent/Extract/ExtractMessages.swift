import Foundation

// 「拆」那几个接口的消息（/v1/knowledge/extract…，样例 app/Tests/Samples/knowledge/extract.json）。字段用下划线，没有的不出现。
extension Knowledge {
    /// 一件「拆」现在的样子
    struct ExtractJob: Codable, Sendable, Equatable {
        enum State: String, Codable, Sendable {
            case queued, reading, splitting, settling, done, failed, canceled
        }

        /// 没拆成的方向；heard 是 AI 回了话、himind 读不懂，原话能点开看
        struct Missed: Codable, Sendable, Equatable {
            var direction: String
            var why: String
            var heard: Bool?
        }

        /// 归进了哪个主题、补了什么
        struct Grew: Codable, Sendable, Equatable {
            var topic: Ref
            var did: String
        }

        /// 没归进知识树的几份：为什么、几点自己再来（没有的等用户点重试）
        struct Unplaced: Codable, Sendable, Equatable {
            var entries: Int
            var why: String
            var until: Date?
        }

        /// 问了几回、送出去和收回来各多少字、接口报了多少美元
        struct Spent: Codable, Sendable, Equatable {
            var asks: Int
            var sent: Int
            var got: Int
            var cost: Double?
        }

        var id: String
        var key: String
        var title: String
        var directions: [String]
        var state: State
        /// 排着时前面还有几件
        var ahead: Int?
        var at: Date
        /// 正在拆哪个方向
        var doing: String?
        /// 在等什么（自己会好）、知道的话等到几点
        var waits: String?
        var until: Date?
        /// 排着时、在归进知识树时：整队停在这里要用户去改；没拆成时：为什么
        var why: String?
        var made: [ExtractReport.Made]?
        var nothing: [ExtractReport.Nothing]?
        var missed: [Missed]?
        var dropped: [ExtractReport.Dropped]?
        var unseen: Int?
        var unheard: Int?
        var grew: [Grew]?
        /// 归过的里头，还在待归类的几句
        var waiting: Int?
        var unplaced: Unplaced?
        var spent: Spent?
    }

    struct ExtractJobs: Codable, Sendable, Equatable {
        var jobs: [ExtractJob]
    }

    struct ExtractStarted: Codable, Sendable, Equatable {
        struct One: Codable, Sendable, Equatable {
            var id: String
            var key: String
        }

        var jobs: [One]
    }

    /// 打开「存到知识库」小窗要的几样
    struct ExtractPlan: Codable, Sendable, Equatable {
        /// 这条已经照哪个方向拆过、几份；拆出来的都长在树上的那个方向另写几句
        struct Had: Codable, Sendable, Equatable {
            var direction: String
            var entries: Int
            var says: Int?
        }

        /// 替用户勾上的方向
        var checked: [String]
        var why: String?
        /// 快速决策还没想好：带 wait 再问一回
        var thinking: Bool?
        var split: [Had]?
        /// 现在开不了始：为什么
        var cannot: String?
        /// 能开始，先让用户知道的一句
        var note: String?
        /// 开着「每存一条，自己读一遍」时：其中还没读过的几条，点「读进知识树」补读。没开、都读过的不写
        var unread: Int?
    }

    /// 试跑到哪了
    struct ExtractTry: Codable, Sendable, Equatable {
        enum State: String, Codable, Sendable {
            case running, done, failed
        }

        var state: State
        var entries: [Split.Entry]?
        var dropped: [SplitReply.Refused]?
        var none: String?
        var why: String?
    }
}
