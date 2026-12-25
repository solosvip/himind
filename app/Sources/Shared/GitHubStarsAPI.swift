import Foundation

// 跟着 GitHub 星标（GitHub这条线第 07 张，docs/adr/0023）：设置「收集」里填一次 GitHub 用户名，himind 先数一遍点过多少个星、已经收了多少，
// 用户选「剩下的也收进来」还是「只收以后点的」；之后每十五分钟看一眼星标列表，新点的自己收进来。
// 网页经外框转过来（docs/adr/0007），后台只收不带 Origin 的。网页那边照同一份格式写（web/src/bridge），样例在 app/Tests/Samples/WindowMessages.json。
public enum GitHubStarsAPI {
    /// GET 现在怎样，回 Status；PUT 打开、关掉：正文 {"on": true}，回 Status。下面几个也都回 Status
    public static let stars = "/v1/github/stars"
    /// POST 填用户名、换一个：正文 {"user": "…"}，主页地址也认。没有这个人、连不上的当场回错，不记下
    public static let user = "/v1/github/stars/user"
    /// POST 数完以后选：正文 {"all": true} 把剩下的也收进来，false 只收以后点的；选过只收以后的，再写 true 就把当时没收的收进来
    public static let start = "/v1/github/stars/start"
    /// POST 现在看一次：正文 {}
    public static let look = "/v1/github/stars/look"
    /// POST 填只读钥匙：正文 {"key": "…"}，写空字是删掉。钥匙不对的当场回错，不记下；钥匙只进不出
    public static let key = "/v1/github/stars/key"
    /// POST 不跟了：忘掉用户名、删掉钥匙，收进来的都留着：正文 {}
    public static let remove = "/v1/github/stars/remove"
    /// GET 最近收了、归档了哪几个，没收成的为什么（第 17 张），回 Log
    public static let log = "/v1/github/stars/log"
    public static let paths: Set<String> = [stars, user, start, look, key, remove, log]

    public struct Log: Codable, Sendable, Equatable {
        /// 最近的在前
        public var entries: [LogEntry]
        public init(entries: [LogEntry]) { self.entries = entries }
    }

    public struct LogEntry: Codable, Sendable, Equatable {
        public enum Kind: String, Codable, Sendable {
            case saved
            /// 在 GitHub 上取消了星标，移到「归档」
            case archived
            case failed
        }

        public var kind: Kind
        /// 「作者/项目」
        public var name: String
        public var at: Date
        /// 为什么没收成
        public var problem: String?
        public init(kind: Kind, name: String, at: Date, problem: String? = nil) {
            self.kind = kind
            self.name = name
            self.at = at
            self.problem = problem
        }
    }

    /// 去 GitHub 建只读钥匙的那一页：名字、权限（只有「看点了哪些星」这一样）、不过期先填好
    public static let newKey = "https://github.com/settings/personal-access-tokens/new"
        + "?name=himind&description=Read+my+starred+repositories&expires_in=none&starring=read"
    /// GitHub 设置里「主页设为私密」那个勾在的一页
    public static let profileSettings = "https://github.com/settings/profile"

    public enum Stage: String, Codable, Sendable {
        /// 没填用户名
        case off
        /// 头一回从头数一遍
        case counting
        /// 数完了，等用户选剩下的收不收
        case choosing
        /// 跟着
        case following
    }

    /// 最近一回没看成，为什么
    public enum Trouble: String, Codable, Sendable {
        /// GitHub 上没有这个用户
        case noUser = "no_user"
        /// 看不到星标：主页设成了私密
        case hidden
        /// 钥匙过期、作废了，或者没有看星标的权限
        case badKey = "bad_key"
        /// 接口的次数用完了，网页也说太快了
        case tooFast = "too_fast"
        case offline
        /// GitHub 自己出错、页面读不出来
        case down
    }

    public struct Status: Codable, Sendable, Equatable {
        public var stage: Stage
        public var on: Bool
        public var user: String?
        public var hasKey: Bool
        /// 正在数：数到第几个
        public var counted: Int?
        /// 点过几个星（上回从头看的，加上之后新点的）
        public var total: Int?
        /// 数的时候，其中几个 himind 里已经有了
        public var kept: Int?
        /// 还排着几个没收
        public var left: Int
        /// 选了「只收以后点的」，当时没收的还有几个
        public var skipped: Int
        /// 跟着星标收了几个
        public var got: Int
        /// 正在看
        public var looking: Bool
        /// 上次看成的时间
        public var lookedAt: Date?
        public var trouble: Trouble?
        /// 什么时候再看一次；只在出了问题、知道等到几点时写
        public var until: Date?
        /// 排着的停着没收：为什么、到几点接着
        public var paused: String?
        public var pausedUntil: Date?

        public init(stage: Stage = .off, on: Bool = false, user: String? = nil, hasKey: Bool = false, counted: Int? = nil, total: Int? = nil,
                    kept: Int? = nil, left: Int = 0, skipped: Int = 0, got: Int = 0, looking: Bool = false, lookedAt: Date? = nil,
                    trouble: Trouble? = nil, until: Date? = nil, paused: String? = nil, pausedUntil: Date? = nil) {
            self.stage = stage
            self.on = on
            self.user = user
            self.hasKey = hasKey
            self.counted = counted
            self.total = total
            self.kept = kept
            self.left = left
            self.skipped = skipped
            self.got = got
            self.looking = looking
            self.lookedAt = lookedAt
            self.trouble = trouble
            self.until = until
            self.paused = paused
            self.pausedUntil = pausedUntil
        }
    }
}
