import Foundation

// 从 HiGitHub 导入（GitHub这条线第 06 张）：用户在 HiGitHub 的「设置 › 备份与导出」下载完整导出，在 himind 的设置里选那个文件。
// 先看一眼（look）说清几个新的、几个已有、分类怎么对，用户点了才动（start）；介绍、标签、分类、封面、点星时间都从文件里来，不问 AI。
// 说明书 HiGitHub 没存，导完以后后台一个个去 GitHub 取（readmes），能暂停。导到一半后台停了，再开接着导。
// 网页经外框转过来，后台只收不带 Origin 的。网页那边照同一份写（web/src/bridge/lib/higithubProtocol.ts），样例在 app/Tests/Samples/WindowMessages.json。
public enum HiGitHubAPI {
    /// GET 导到哪了、说明书还剩几个，回 State
    public static let state = "/v1/import/higithub"
    /// POST 看一眼这个文件：正文 Pick，回 Look，什么都不动。不是 HiGitHub 的导出 400 说为什么
    public static let look = "/v1/import/higithub/look"
    /// POST 开始导：正文 Start，回 State。正在导 409
    public static let start = "/v1/import/higithub/start"
    /// POST 补说明书暂停、接着、没取到的再试：正文 Readmes，回 State
    public static let readmes = "/v1/import/higithub/readmes"
    public static let paths: Set<String> = [state, look, start, readmes]

    public struct Pick: Codable, Sendable, Equatable {
        /// 导出文件的完整路径
        public var path: String

        public init(path: String) { self.path = path }
    }

    public struct Start: Codable, Sendable, Equatable {
        public var path: String
        /// 在 HiGitHub 里已归档的也导
        public var archived: Bool

        public init(path: String, archived: Bool) {
            self.path = path
            self.archived = archived
        }
    }

    public struct Readmes: Codable, Sendable, Equatable {
        public enum Action: String, Codable, Sendable { case pause, resume, retry }

        public var action: Action

        public init(_ action: Action) { self.action = action }
    }

    /// 几个项目，其中几个 himind 里已经有了、几个带着中文介绍、几个带着封面图
    public struct Tally: Codable, Sendable, Equatable {
        public var total: Int
        public var had: Int
        public var intros: Int
        public var covers: Int

        public init(total: Int, had: Int, intros: Int, covers: Int) {
            self.total = total
            self.had = had
            self.intros = intros
            self.covers = covers
        }
    }

    /// 看一眼看到的
    public struct Look: Codable, Sendable, Equatable {
        public var path: String
        /// 什么时候导出的；文件里没写是 nil
        public var exportedAt: Date?
        /// 在 HiGitHub 墙上的
        public var active: Tally
        /// 在 HiGitHub 里已归档的，用户点了才一起导
        public var archived: Tally
        /// 分类：几个 himind 里有同名的，要新建的叫什么
        public var matched: Int
        public var fresh: [String]
        /// 读不懂、导不了的几个
        public var unreadable: Int

        public init(path: String, exportedAt: Date?, active: Tally, archived: Tally, matched: Int, fresh: [String], unreadable: Int) {
            self.path = path
            self.exportedAt = exportedAt
            self.active = active
            self.archived = archived
            self.matched = matched
            self.fresh = fresh
            self.unreadable = unreadable
        }
    }

    public struct State: Codable, Sendable, Equatable {
        public enum Phase: String, Codable, Sendable {
            /// 没导过
            case idle
            case running
            case done
            /// 停住了（message 说为什么，比如文件不见了）：再选一次同一个文件从停住的地方接着
            case failed
        }

        public var phase: Phase
        /// 一共几个、过了几个
        public var total: Int
        public var done: Int
        /// 新添的、himind 里已经有的（只补它缺的）、读不懂没导的
        public var added: Int
        public var had: Int
        public var unreadable: Int
        public var message: String?
        /// 说明书还没取的、取不到的各几个
        public var left: Int
        public var missing: Int
        /// 用户点了暂停
        public var paused: Bool
        /// 不是用户暂停、自己停着：为什么（GitHub 限制了访问频率、连不上），到几点接着
        public var held: String?
        public var until: Date?

        public init(phase: Phase = .idle, total: Int = 0, done: Int = 0, added: Int = 0, had: Int = 0, unreadable: Int = 0, message: String? = nil,
                    left: Int = 0, missing: Int = 0, paused: Bool = false, held: String? = nil, until: Date? = nil) {
            self.phase = phase
            self.total = total
            self.done = done
            self.added = added
            self.had = had
            self.unreadable = unreadable
            self.message = message
            self.left = left
            self.missing = missing
            self.paused = paused
            self.held = held
            self.until = until
        }
    }
}
