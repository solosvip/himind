import Foundation

// AI 写 GitHub 项目的中文介绍（GitHub这条线第 08 张）：设置「功能分配」给「GitHub 项目介绍」选了模型以后，新收的项目自己排上，一个个写；
// 以前存的先说有几个，用户点了才补（fill）。写好的介绍跟着「存下了什么」（SavedArticle.Project）交给窗口，这里只管写到哪了。
// 网页经外框转过来，后台只收不带 Origin 的。网页那边照同一份写（web/src/bridge/lib/introsProtocol.ts），样例在 app/Tests/Samples/WindowMessages.json。
public enum ProjectIntroAPI {
    /// GET 写到哪了，回 State；POST 补写、停下、重试：正文 Act，回 State。没选模型就要写的回 428（和翻译一样，窗口照它给「选择模型」）
    public static let intros = "/v1/github/intros"
    /// POST 给这一个写一份（有了的重新写），排到最前：正文 Pick，回 State。没有这一条、不是 GitHub 的项目 404
    public static let write = "/v1/github/intros/write"
    public static let paths: Set<String> = [intros, write]

    public struct Act: Codable, Sendable, Equatable {
        /// fill 给还没有介绍的都写；stop 补写停下，新收的照旧写；retry 没写成的、停住的再来
        public enum Action: String, Codable, Sendable { case fill, stop, retry }

        public var action: Action

        public init(action: Action) { self.action = action }
    }

    public struct Pick: Codable, Sendable, Equatable {
        public var id: Int64

        public init(id: Int64) { self.id = id }
    }

    public struct State: Codable, Sendable, Equatable {
        /// 还没有介绍、也没排上的
        public var missing: Int
        /// 排着的，其中补写以前存的有几个
        public var waiting: Int
        public var filling: Int
        /// 没写成的
        public var failed: Int
        /// 整队停住了，要用户去改（密钥不对、余额不足……）；没停不写
        public var stopped: String?
        /// 自己会好的（模型忙、连不上）：在等什么、等到几点；没在等不写
        public var held: String?
        public var until: Date?

        public init(missing: Int = 0, waiting: Int = 0, filling: Int = 0, failed: Int = 0, stopped: String? = nil, held: String? = nil, until: Date? = nil) {
            self.missing = missing
            self.waiting = waiting
            self.filling = filling
            self.failed = failed
            self.stopped = stopped
            self.held = held
            self.until = until
        }
    }
}
