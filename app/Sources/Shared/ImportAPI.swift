import Foundation

// 导入旧推文数据库（第 1 段第 35 张工单，规格「迁移」）：设置「资料库」里点「导入旧推文」，选旧的推文保存服务的数据库（twitter.db）。
// 旧库从头到尾只读；一个对话导成一条收藏，和插件存的守同样的规矩（文件夹名、内容.md、图片在后台下到本地），收藏时间照旧库里第一次抓到的时间。
// 后台一批批导：每批做完记下导到哪个对话了，暂停、后台重开都从那里接着；himind 里已经有的对话（在废纸篓里的也算）不动。
// 网页经外框转过来（docs/adr/0007），后台只收不带 Origin 的。网页那边照同一份写（web/src/bridge），样例在 app/Tests/Samples/WindowMessages.json。
public enum ImportAPI {
    /// GET 导入现在怎样，回 State
    public static let state = "/v1/import/tweets"
    /// POST 开始导入：正文 {"path": "<旧库文件的完整路径>"}，回 State。不是旧推文数据库 400 说为什么；正在导 409。
    /// 导过同一个文件的接着上次导到的地方往后导（导完了再点，只导上次以后旧库里新添的对话）；换了文件从头导
    public static let start = "/v1/import/tweets/start"
    /// POST 暂停、接着：正文 {"paused": true|false}，回 State；没在导 409
    public static let pause = "/v1/import/tweets/pause"
    public static let paths: Set<String> = [state, start, pause]

    public struct State: Codable, Sendable, Equatable {
        public enum Phase: String, Codable, Sendable {
            /// 没导过
            case idle
            /// 正在导（paused 是暂停着）
            case running
            /// 导完了
            case done
            /// 导到一半停住了（message 说为什么，比如旧库文件不见了）：再点「导入旧推文」从停住的地方接着
            case failed
        }

        public var phase: Phase
        /// 导的是哪个文件
        public var path: String?
        /// 旧库里一共几个对话、过了几个（一个对话导成一条收藏）
        public var done: Int
        public var total: Int
        /// 新添进 himind 的、himind 里本来就有的（不动它）、读不懂没导的
        public var added: Int
        public var existing: Int
        public var unreadable: Int
        public var paused: Bool
        public var message: String?

        public init(phase: Phase, path: String? = nil, done: Int = 0, total: Int = 0, added: Int = 0, existing: Int = 0, unreadable: Int = 0,
                    paused: Bool = false, message: String? = nil) {
            self.phase = phase
            self.path = path
            self.done = done
            self.total = total
            self.added = added
            self.existing = existing
            self.unreadable = unreadable
            self.paused = paused
            self.message = message
        }
    }
}
