import Foundation

// 助手写的报告（助手第 06 张）：在聊天里说一句就开始写（AssistantAPI.Doing 的 write 带着是哪一份），写到哪了照 one 问。
// 写完记在资料库里，另存一份 MD 在「报告」文件夹。写好、停下、改了名、进出废纸篓，推送里说一声（WindowAPI.Events.assistant）。
public enum ReportAPI {
    /// GET 写过的报告，新的在前，回 List。一个字都没写出来的不在里面
    public static let list = "/v1/assistant/reports"
    /// GET ?id= 一份报告，回 Report；正在写的，回写到哪了
    public static let one = "/v1/assistant/report"
    /// POST Rename 改名，「报告」文件夹里的那份跟着改名，回 List
    public static let rename = "/v1/assistant/report/rename"
    /// POST Change 移到废纸篓，存在「报告」文件夹里的那份一起删。正在写的 409
    public static let remove = "/v1/assistant/report/remove"
    /// POST Change 从废纸篓放回来，「报告」文件夹里的那份重新写一份
    public static let restore = "/v1/assistant/report/restore"
    /// POST Purge 彻底删除：只删废纸篓里的，放不回来
    public static let purge = "/v1/assistant/report/purge"
    /// POST Change 撤掉最近改的一处，正文退回改以前的。没改过的 404，正在改的 409
    public static let undo = "/v1/assistant/report/undo"
    /// GET ?id= 另存的那份 MD 在哪，回 FilePlace；被挪走了的先重写一份
    public static let place = "/v1/assistant/report/place"
    public static let paths: Set<String> = [list, one, rename, remove, restore, purge, undo, place]

    /// 题目最多几个字
    public static let maxTitle = 60

    /// writing 正在写；stopped 用户停下的，或者写到一半 himind 关了；failed 没写成，problem 写着为什么。后两样留着已经写出来的
    public enum State: String, Codable, Sendable { case writing, done, stopped, failed }

    public struct Change: Codable, Sendable, Equatable {
        public var id: Int64
        public init(id: Int64) { self.id = id }
    }

    public struct Rename: Codable, Sendable, Equatable {
        public var id: Int64
        public var title: String
        public init(id: Int64, title: String) { (self.id, self.title) = (id, title) }
    }

    public struct Purge: Codable, Sendable, Equatable {
        public var ids: [Int64]
        public init(ids: [Int64]) { self.ids = ids }
    }

    public struct List: Codable, Sendable, Equatable {
        public var reports: [Summary]
        /// 废纸篓里的，刚移进去的在前
        public var trashed: [Summary]
        public init(reports: [Summary], trashed: [Summary] = []) { (self.reports, self.trashed) = (reports, trashed) }
    }

    public struct Summary: Codable, Sendable, Equatable {
        public var id: Int64
        public var title: String
        public var state: State
        public var beganAt: Date
        /// 开头那段答，去掉了记号；还没写出来的不写
        public var lead: String?
        /// 用了几条
        public var used: Int
        public init(id: Int64, title: String, state: State, beganAt: Date, lead: String? = nil, used: Int = 0) {
            (self.id, self.title, self.state, self.beganAt, self.lead, self.used) = (id, title, state, beganAt, lead, used)
        }
    }

    public struct Report: Codable, Sendable, Equatable {
        public var id: Int64
        public var title: String
        /// 用户当时说的那句
        public var asked: String
        public var state: State
        /// 写完了，正在回原文里逐句核对：出处的小数字等核对过了才算数
        public var checking: Bool?
        public var problem: String?
        public var beganAt: Date
        /// 让助手改过几处，都撤得回去
        public var edits: Int
        /// 正文：一块一块，从头到尾
        public var blocks: [Block]
        /// 凭哪几条写的，第几条就是正文里的几号；正在写的是交给模型的全部
        public var sources: [Source]

        public init(id: Int64, title: String, asked: String, state: State, checking: Bool? = nil, problem: String? = nil, beganAt: Date, edits: Int = 0,
                    blocks: [Block], sources: [Source]) {
            (self.id, self.title, self.asked, self.state, self.checking) = (id, title, asked, state, checking)
            (self.problem, self.beganAt, self.edits, self.blocks, self.sources) = (problem, beganAt, edits, blocks, sources)
        }
    }

    /// 一块正文。字里指着哪一条写成 [[编号]]、[[编号|原话]]，编号在 sources 里查；加粗写成 **字**
    public struct Block: Codable, Sendable, Equatable {
        public enum Kind: String, Codable, Sendable { case heading, text, list, table, figures }

        public var kind: Kind
        /// 小标题、一段话
        public var text: String?
        /// 一步步的是 true，并排的几点是 false
        public var ordered: Bool?
        public var items: [Item]?
        /// 表头，和一行行：一行的格数和表头一样
        public var head: [String]?
        public var rows: [[String]]?
        /// 并排的几张图
        public var figures: [Figure]?
        /// 助手正在改这一整块；只改里面一步的写在那一步上，别的不写
        public var changing: Bool?

        public init(kind: Kind, text: String? = nil, ordered: Bool? = nil, items: [Item]? = nil, head: [String]? = nil, rows: [[String]]? = nil,
                    figures: [Figure]? = nil) {
            (self.kind, self.text, self.ordered, self.items) = (kind, text, ordered, items)
            (self.head, self.rows, self.figures) = (head, rows, figures)
        }
    }

    /// 一步、一点，和紧跟着它的图
    public struct Item: Codable, Sendable, Equatable {
        public var text: String
        public var figures: [Figure]?
        /// 助手正在改这一步；别的不写
        public var changing: Bool?
        public init(text: String, figures: [Figure]? = nil, changing: Bool? = nil) { (self.text, self.figures, self.changing) = (text, figures, changing) }
    }

    /// 从收藏、提示词里拿来的一张图、一段视频
    public struct Figure: Codable, Sendable, Equatable {
        /// 是哪一条的，在 sources 里查；n 是那条原文里的第几张图、第几段视频，提示词的不写
        public var key: String
        public var n: Int?
        /// 图下面的字
        public var text: String
        public var film: Bool
        /// 窗口从哪里读：图本身、能放的视频。视频没下到电脑上、只能去原网站看的不写
        public var src: String?
        /// 视频的封面
        public var poster: String?
        /// 图、封面多大；量不出来的不写
        public var width: Int?
        public var height: Int?

        public init(key: String, n: Int? = nil, text: String, film: Bool, src: String? = nil, poster: String? = nil, width: Int? = nil, height: Int? = nil) {
            (self.key, self.n, self.text, self.film) = (key, n, text, film)
            (self.src, self.poster, self.width, self.height) = (src, poster, width, height)
        }
    }

    /// 凭它写的一条
    public struct Source: Codable, Sendable, Equatable {
        /// 窗口照这几组排
        public enum Group: String, Codable, Sendable, CaseIterable { case knowledge, item, github, prompt, web }

        public var key: String
        public var group: Group
        public var kind: AssistantAPI.Ref.Kind
        /// 现在的标题；已经没有了的，是写报告时的
        public var title: String
        /// 标题下面那一行：主题在知识树的哪儿、提示词用在哪个模型；收藏的在 item 里
        public var note: String?
        /// 收藏、提示词的编号
        public var id: Int64?
        /// 收藏现在的样子，和列表里的一行一样
        public var item: WindowAPI.Item?
        /// 已经删了，点不开
        public var gone: Bool?
        /// 网页的网址
        public var url: String?

        public init(key: String, group: Group, kind: AssistantAPI.Ref.Kind, title: String, note: String? = nil, id: Int64? = nil,
                    item: WindowAPI.Item? = nil, gone: Bool? = nil, url: String? = nil) {
            (self.key, self.group, self.kind, self.title) = (key, group, kind, title)
            (self.note, self.id, self.item, self.gone, self.url) = (note, id, item, gone, url)
        }
    }
}
