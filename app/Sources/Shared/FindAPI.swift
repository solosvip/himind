import Foundation

// 新建分类以后在「尚未归类」里找一遍（快速决策和技能第 15 张，规格 .scratch/快速决策和技能/spec.md「什么时候问」）。
// 新建一个分类，「尚未归类」那一页顶上出来一行问要不要找；用户点了「查找」，后台拿设置里给「快速决策」选的模型，
// 把尚未归类的一条条只拿新分类这一道题问一遍，能停；找到的列在那一行里，用户点了才放进去（放进去走 CategoryAPI 的放进，能撤销）。
// 改了分类说明也能从头再找一遍（again）。网页那边照同一份格式写（web/src/bridge），样例在 app/Tests/Samples/WindowMessages.json。
public enum FindAPI {
    /// GET 还没关掉的那几行：回 Finds
    public static let finds = "/v1/finds"
    /// POST 开始找：正文 Start，回 Finds
    public static let start = "/v1/finds/start"
    /// POST 停下：正文 Pick，回 Finds
    public static let stop = "/v1/finds/stop"
    /// POST 那一行点了 ×：正文 Pick，回 Finds
    public static let close = "/v1/finds/close"

    public static let paths: Set<String> = [finds, start, stop, close]

    public enum State: String, Codable, Sendable, Equatable {
        /// 新建了分类，等用户点「查找」
        case offered
        case finding
        /// 用户停下了，或者没问通停下了（problem 写着为什么）
        case stopped
        /// 找完了
        case done
    }

    public struct Find: Codable, Sendable, Equatable {
        public var category: Int64
        public var state: State
        /// 看过几条、一共要看几条；等着点的，total 是现在点了要看几条
        public var asked: Int
        public var total: Int
        /// 找到的：够有把握、现在还尚未归类、用户没说过不是的，新存的在前
        public var found: [WindowAPI.Item]
        /// 没问通停下的原因（包装过的一句，不带接口的原话）；用户自己停下的不写
        public var problem: String?
        /// 在找、可是接口暂时不通，正等着自己接着问（快速决策和技能第 18 张，2026-12-15 用户：到了限制解除自动续上，这时要有一句提示）
        public var waiting: Waiting?

        public init(category: Int64, state: State, asked: Int, total: Int, found: [WindowAPI.Item] = [], problem: String? = nil,
                    waiting: Waiting? = nil) {
            self.category = category
            self.state = state
            self.asked = asked
            self.total = total
            self.found = found
            self.problem = problem
            self.waiting = waiting
        }
    }

    public struct Waiting: Codable, Sendable, Equatable {
        /// 等到什么时候接着问
        public var until: Date
        public var why: Why

        /// 要用户去改的（refused）：包装过的一句；别的不写
        public var problem: String?

        /// busy：太频繁或额度满了（429）；server：服务出错（5xx）；offline：网断了、连不上；refused：密钥、余额不行，模型不在了
        public enum Why: String, Codable, Sendable, Equatable {
            case busy, server, offline, refused
        }

        public init(until: Date, why: Why, problem: String? = nil) {
            self.until = until
            self.why = why
            self.problem = problem
        }
    }

    /// 等着点的、在找的、停下的、找到了东西的那几行，照新建的先后。找完了、一条都没找到的不写（不打扰）
    public struct Finds: Codable, Sendable, Equatable {
        public var finds: [Find]

        public init(finds: [Find]) { self.finds = finds }
    }

    public struct Start: Codable, Sendable, Equatable {
        public var categories: [Int64]
        /// true：从头再找（改了分类说明）；不写是停下的接着找、别的从头找
        public var again: Bool?

        public init(categories: [Int64], again: Bool? = nil) {
            self.categories = categories
            self.again = again
        }
    }

    public struct Pick: Codable, Sendable, Equatable {
        public var categories: [Int64]

        public init(categories: [Int64]) { self.categories = categories }
    }
}
