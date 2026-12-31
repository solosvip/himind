import Foundation

// AI 自动放分类（快速决策和技能第 12 张，规格 .scratch/快速决策和技能/spec.md）：新收藏存好以后，后台拿设置里给「快速决策」选的模型
// 问它该放哪个分类，有把握的直接放进去，拿不准的写「可能是」。窗口这边有三件事：
// - 一直没问通的是哪几条（侧栏底部那一行），点了重试。
// - 哪个分类是 AI 放的：跟着列表的每一条来（WindowAPI.Item.aiCategories），点小标记确认就是再放进去一次（CategoryAPI 的放进）。
// - 拿不准的是哪几个：也跟着每一条来（maybeCategories，第 13 张）。点了就是放进去（CategoryAPI 的放进），点「不是」走 refuse。
// 网页那边照同一份格式写（web/src/bridge），样例在 app/Tests/Samples/WindowMessages.json，三边的小测试照它核对。
public enum FilingAPI {
    /// GET 一直没问通、不再自己试的：回 Stuck
    public static let stuck = "/v1/filing/stuck"
    /// POST 没问通的都从头再试：没有正文，回 Retried
    public static let retry = "/v1/filing/retry"

    /// POST「不是」：以后不再提这一条这个分类，AI 也不放。正文 Refusal，回 MarkAPI.Marked，能撤销
    public static let refuse = "/v1/filing/refuse"

    public static let paths: Set<String> = [stuck, retry, refuse]

    public struct Refusal: Codable, Sendable, Equatable {
        public var id: Int64
        public var category: Int64

        public init(id: Int64, category: Int64) {
            self.id = id
            self.category = category
        }
    }

    public struct Stuck: Codable, Sendable, Equatable {
        public var items: [WindowAPI.Item]
        /// 最近一条是为什么；一条都没有时不写
        public var problem: String?
        /// 整队停在这里的原因（额度用完、余额不足、密钥不对……）；没停的不写
        public var stopped: String?
        /// 停着的几点自己再试；正在试的不写
        public var until: Date?
        /// 停着的还剩几条没归
        public var waiting: Int?

        public init(items: [WindowAPI.Item], problem: String? = nil) {
            self.items = items
            self.problem = problem
        }
    }

    public struct Retried: Codable, Sendable, Equatable {
        public var retried: [Int64]

        public init(retried: [Int64]) { self.retried = retried }
    }
}
