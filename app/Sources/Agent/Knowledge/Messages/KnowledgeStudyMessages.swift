import Foundation

// 「每存一条，自己读一遍」问的答的（/v1/knowledge/study…，知识库第 39 张）：开没开、读到哪了、花了多少，一次进来太多等着问的，以前收的还有多少。
extension Knowledge {
    /// 花了多少，单位是美元。paid 是接口报的、真要付的；worth 是用订阅里的额度问的，照接口价折合多少。没有的不写
    struct StudyMoney: Codable, Sendable, Equatable {
        var paid: Double?
        var worth: Double?
    }

    struct StudyState: Codable, Sendable, Equatable {
        struct Month: Codable, Sendable, Equatable {
            /// 这个月读了几条
            var items: Int
            var money: StudyMoney?
        }

        /// 订阅这一周的额度用到几成（0～1），什么时候重新算
        struct Week: Codable, Sendable, Equatable {
            var used: Double
            var resets: Date
        }

        var on: Bool
        /// 设置里列不列这一组：真的模型考过以前先不列（Library.studyOffered），已经开着的照列
        var offered: Bool
        /// 今天读了几条
        var today: Int
        /// 排着的几条，其中用户点了要补读的几条
        var waiting: Int
        var filling: Int
        /// 一次进来太多，等用户点头的几条，不算在排着的里
        var held: Int
        /// 试过几回都没读成的
        var failed: Int
        /// 以前收的、还没读过的
        var older: Int
        var month: Month
        /// 读一条大约多少，照最近读过的；一条都没读过、没报过花费的不写
        var each: StudyMoney?
        var week: Week?
        /// 整队停在这里要用户去改（密钥不对、余额不足……）
        var stopped: String?
        /// 自己会好的（模型忙、额度用完了等恢复）：在等什么，知道的话等到几点
        var paused: String?
        var until: Date?
    }

    /// 窗口、用户点的：开、关；进来太多的那一批读不读；补读以前的、停下；点名读几条；没读成的再来
    struct StudyAct: Codable, Sendable, Equatable {
        enum Action: String, Codable, Sendable, CaseIterable { case on, off, start, skip, fill, stop, read, retry }

        var action: Action
        /// fill：只要这几个来源、这几个分类的（分类带着它的子分类）；空的、不写是都要
        var sources: [String]?
        var categories: [Int64]?
        /// read：哪几条收藏（来源/平台编号）
        var keys: [String]?
    }

    /// 以前收的、还没读过的（GET /v1/knowledge/study/older）：照挑的来源、分类一共几条，每个来源、分类各几条
    struct StudyOlder: Codable, Sendable, Equatable {
        struct Source: Codable, Sendable, Equatable {
            var id: String
            var count: Int
        }

        struct Category: Codable, Sendable, Equatable {
            var id: Int64
            var count: Int
        }

        /// 上回补读时挑的：这回打开先照它勾着
        struct Pick: Codable, Sendable, Equatable {
            var sources: [String]
            var categories: [Int64]
        }

        var count: Int
        var sources: [Source]
        var categories: [Category]
        var picked: Pick?
    }
}
