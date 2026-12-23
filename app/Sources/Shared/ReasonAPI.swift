import Foundation

// 为什么收（快速决策和技能第 14 张，CONTEXT.md「收藏原因」）：一张原因表，一条收藏可以记上几个；AI 有把握的先记上，用户能加、能去掉。
// 每一条记着哪几个跟着收藏走（WindowAPI.Item.reasons），这里是原因表和让不让 AI 填。
// 网页那边照同一份格式写（web/src/bridge/lib/reasonProtocol.ts），样例在 app/Tests/Samples/WindowMessages.json。
public enum ReasonAPI {
    /// GET 原因表，回 Reasons；POST 加一个（排在最后）：正文 Naming（不写 id），回 Reason，能撤销
    public static let reasons = "/v1/reasons"
    /// POST 改名：正文 Naming，回 Reason
    public static let rename = "/v1/reasons/rename"
    /// POST 删掉一个：正文 Removing；记着它的收藏不删，只是不再写它。回 MarkAPI.Marked（原来记着它的几条），能撤销
    public static let remove = "/v1/reasons/remove"
    /// POST 排顺序：正文 Order（正好是现在的全部），回 Reasons
    public static let order = "/v1/reasons/order"
    /// POST 给一条记上、去掉一个：正文 Marking，回 MarkAPI.Marked，能撤销。用户动过的那一条 AI 不再改
    public static let mark = "/v1/reasons/mark"
    /// POST 让不让 AI 填：正文 Filling，回 Reasons。原因表上的名字会发给「快速决策」选的那一家，没同意过的要写 agree，不写回 409
    public static let filling = "/v1/reasons/filling"

    public static let paths: Set<String> = [reasons, rename, remove, order, mark, filling]

    /// 一个原因的名字最多几个字
    public static let maxName = 12

    public struct Reason: Codable, Sendable, Equatable {
        public var id: Int64
        public var name: String
        /// 几条收藏记着它（废纸篓里的不算）
        public var items: Int

        public init(id: Int64, name: String, items: Int = 0) {
            self.id = id
            self.name = name
            self.items = items
        }
    }

    public struct Reasons: Codable, Sendable, Equatable {
        public var reasons: [Reason]
        /// AI 在填（选了「快速决策」、开着、同意过）
        public var filling: Bool
        /// 打开之前还要同意发给它，是「快速决策」选的那个的编号；不用问的不写
        public var toAgree: String?

        public init(reasons: [Reason], filling: Bool, toAgree: String? = nil) {
            self.reasons = reasons
            self.filling = filling
            self.toAgree = toAgree
        }
    }

    public struct Naming: Codable, Sendable, Equatable {
        public var id: Int64?
        public var name: String
        public init(id: Int64? = nil, name: String) {
            self.id = id
            self.name = name
        }
    }

    public struct Removing: Codable, Sendable, Equatable {
        public var id: Int64
        public init(id: Int64) { self.id = id }
    }

    public struct Order: Codable, Sendable, Equatable {
        public var ids: [Int64]
        public init(ids: [Int64]) { self.ids = ids }
    }

    public struct Marking: Codable, Sendable, Equatable {
        public var id: Int64
        public var reason: Int64
        /// true 记上，false 去掉
        public var add: Bool
        public init(id: Int64, reason: Int64, add: Bool) {
            self.id = id
            self.reason = reason
            self.add = add
        }
    }

    public struct Filling: Codable, Sendable, Equatable {
        public var on: Bool
        /// 用户刚点了同意
        public var agree: Bool
        public init(on: Bool, agree: Bool = false) {
            self.on = on
            self.agree = agree
        }
    }
}
