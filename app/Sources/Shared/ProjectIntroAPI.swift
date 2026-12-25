import Foundation

// AI 写 GitHub 项目的中文介绍（GitHub这条线第 08 张）：设置「功能分配」给「GitHub 项目介绍」选了模型以后，新收的项目自己排上，一个个写；
// 以前存的先说有几个，用户点了才补（fill）。写好的介绍跟着「存下了什么」（SavedArticle.Project）交给窗口，这里只管写到哪了。
// 网页经外框转过来，后台只收不带 Origin 的。网页那边照同一份写（web/src/bridge/lib/introsProtocol.ts），样例在 app/Tests/Samples/WindowMessages.json。
public enum ProjectIntroAPI {
    /// GET 写到哪了，回 State；POST 补写、停下、重试：正文 Act，回 State。没选模型就要写的回 428（和翻译一样，窗口照它给「选择模型」）
    public static let intros = "/v1/github/intros"
    /// POST 给这一个写一份，排到最前：正文 Pick，回 State。没有这一条、不是 GitHub 的项目 404。
    /// 有了的重新写：写好的先存成草稿（SavedArticle.Project.draft），用户看过说换才换（draft 那条）
    public static let write = "/v1/github/intros/write"
    /// POST 用户自己改介绍和标签（第 13 张）：正文 Edit，回 {"ok":true}。写得不对 400，没有这一条、不是 GitHub 的项目 404
    public static let edit = "/v1/github/intros/edit"
    /// POST 重写好的那一份换不换：正文 Decide，回 {"ok":true}。已经没有草稿的照样算办成了
    public static let draft = "/v1/github/intros/draft"
    public static let paths: Set<String> = [intros, write, edit, draft]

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

    /// 整份都带着；和原来不一样的几样记成用户改的
    public struct Edit: Codable, Sendable, Equatable {
        public var id: Int64
        public var line: String
        public var about: String
        public var abilities: [String]
        public var scenes: [String]
        public var tags: [String]
        public var tech: [String]
        /// 以前自己改过、这回不再留住的：AI 重写时可以换。没有不写
        public var release: [ProjectIntro.Part]?

        public init(id: Int64, line: String, about: String, abilities: [String], scenes: [String], tags: [String], tech: [String],
                    release: [ProjectIntro.Part]? = nil) {
            self.id = id
            self.line = line
            self.about = about
            self.abilities = abilities
            self.scenes = scenes
            self.tags = tags
            self.tech = tech
            self.release = release
        }
    }

    public struct Decide: Codable, Sendable, Equatable {
        /// accept 换成重写的那一份，discard 不要它
        public enum Action: String, Codable, Sendable { case accept, discard }

        public var id: Int64
        public var action: Action

        public init(id: Int64, action: Action) {
            self.id = id
            self.action = action
        }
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
