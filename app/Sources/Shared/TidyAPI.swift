import Foundation

// 「整理备份」（备份整理第 04、05 张，规格 .scratch/备份整理/spec.md、docs/adr/0014）：备份和本机哪里不一样、每一处怎么办。
// 一条收藏一行，用它的文件夹认（彻底删除的收藏没有编号了，文件夹不会给别的收藏用）。记的决定马上照做、在后面做，和备份一次只做一样；
// 硬盘没连上的等连上了接着做，后台重开了也接着做。
// 网页经外框转过来（docs/adr/0007），后台只收不带 Origin 的。
public enum TidyAPI {
    /// GET 列一类：?kind=only、broken、local、updated，回 List。不用连着备份位置
    public static let list = "/v1/backup/tidy"
    /// POST 记决定：正文 {"decisions": [{"kind": "only", "folder": "收藏/…", "choice": "restore"}]}，choice 写 null 是改回没决定；
    /// 回 Backup。只认要决定的两类（only、broken），已经没有的那几条跳过；选不了的 400，一条也不记
    public static let decide = "/v1/backup/tidy/decide"
    /// POST 立即删除：选了从备份删除的，不等期限。正文 {"folders": ["收藏/…"]}，没选删除的跳过；回 Backup
    public static let erase = "/v1/backup/tidy/erase"
    public static let paths: Set<String> = [list, decide, erase]
    /// 选了从备份删除，过这么多秒才真删：期间改主意就不删
    public static let regret: TimeInterval = 7 * 86_400
    /// 一回最多记几条
    public static let maxDecisions = 100_000

    public enum Kind: String, Codable, Sendable, CaseIterable {
        /// 仅在备份：在 himind 里删的，备份里还留着
        case only
        /// 本机异常：文件不见了、坏了，不是在 himind 里删的
        case broken
        /// 仅在本机：还没备份过的，下回备份自动存进去
        case local
        /// 本机已更新：备份以后换过的
        case updated
    }

    public enum Choice: String, Codable, Sendable {
        /// 恢复到本机
        case restore
        /// 只留在备份：长期保留，不再提醒
        case keep
        /// 从备份删除：过了 regret 才删
        case delete
    }

    /// 一条收藏在一类里的一行
    public struct Item: Codable, Sendable, Equatable {
        public var kind: Kind
        public var folder: String
        /// 收藏的编号；彻底删除的没有
        public var id: Int64?
        public var source: String
        public var title: String
        /// 几张图、几个视频（视频封面不算；一张图在对话里出现两次只算一张）
        public var images: Int
        public var videos: Int
        /// 几个文件（拖进「文件」的 PDF、MD）
        public var files: Int
        /// 整条收藏（已彻底删除）
        public var whole: Bool
        /// 多大；还没比出来的、仅在本机的不写
        public var bytes: Int64?
        /// 什么时候没的、存的、换的
        public var at: Date
        /// 原网站也没有了：备份里是最后一份
        public var lost: Bool
        /// 在哪几个备份位置里（编号）；删了还没备份过一回的是空的
        public var places: [String]
        public var choice: Choice?
        /// 选了从备份删除的：什么时候删
        public var due: Date?
        /// 没做成的原因
        public var problem: String?

        public init(kind: Kind, folder: String, id: Int64? = nil, source: String, title: String, images: Int = 0, videos: Int = 0, files: Int = 0,
                    whole: Bool = false, bytes: Int64? = nil, at: Date, lost: Bool = false, places: [String] = [], choice: Choice? = nil,
                    due: Date? = nil, problem: String? = nil) {
            self.kind = kind
            self.folder = folder
            self.id = id
            self.source = source
            self.title = title
            self.images = images
            self.videos = videos
            self.files = files
            self.whole = whole
            self.bytes = bytes
            self.at = at
            self.lost = lost
            self.places = places
            self.choice = choice
            self.due = due
            self.problem = problem
        }
    }

    public struct List: Codable, Sendable, Equatable {
        /// 后没的（后存的）在前
        public var items: [Item]

        public init(items: [Item]) { self.items = items }
    }

    /// 备份页那一行（BackupAPI.Backup 的 tidy）：各有几条收藏
    public struct Counts: Codable, Sendable, Equatable {
        /// 还没决定的：仅在备份、本机异常
        public var only: Int
        public var broken: Int
        /// 选了只留在备份的
        public var kept: Int
        /// 选了恢复、还没做到的；没做成的
        public var restoring: Int
        public var failed: Int
        /// 选了从备份删除、还没删的；里面最早的什么时候删
        public var deleting: Int
        public var due: Date?
        /// 从备份恢复做到一半停下的原因（没连上、本机空间不足），过一会儿自己接着做；没有要恢复的不写
        public var message: String?
        /// 从备份删除没删成的原因（备份没成、此位置不允许删除），过一会儿再来；没有等着删的不写。和 message 分开：窗口里两件事各写各的
        public var eraseMessage: String?

        public init(only: Int = 0, broken: Int = 0, kept: Int = 0, restoring: Int = 0, failed: Int = 0, deleting: Int = 0, due: Date? = nil,
                    message: String? = nil, eraseMessage: String? = nil) {
            self.only = only
            self.broken = broken
            self.kept = kept
            self.restoring = restoring
            self.failed = failed
            self.deleting = deleting
            self.due = due
            self.message = message
            self.eraseMessage = eraseMessage
        }
    }
}
