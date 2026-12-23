import Foundation

// 删评论（第 1 段第 11 张工单，规格用户故事 34、36）：网页经外框转过来（docs/adr/0007），后台只收不带 Origin 的。
// 点了立即彻底删，不弹确认、不能撤销：评论同时从 内容.md 和 .原始数据.json 里删掉（它的图片也删），编号记进核心库的删除名单，
// 插件重新抓取时名单里的直接跳过、新评论照常补进。只删评论：第一条、作者接着发的推文串删不了（不在评论区里）。
// 删除名单只记「哪个平台的哪条编号」，不留内容；只管评论，用户在 X 上主动保存的那一条照常存。
// 网页那边照同一份格式写（web/src/bridge），样例在 app/Tests/Samples/WindowMessages.json，三边的小测试照它核对。
public enum CommentAPI {
    /// POST 删一条收藏里的几条评论，或者只留作者本人的：正文 Delete，回 Deleted；这一条推给窗口（详情跟着再要一次）
    public static let delete = "/v1/items/comments/delete"

    public static let paths: Set<String> = [delete]
    /// 一次最多删几条（几百条评论的对话「仅保留作者本人」走 keep，不用一条条列）
    public static let maxComments = 500

    public enum Keep: String, Codable, Sendable {
        /// 只留作者本人写的：别人的全删，作者在评论区回别人的留着
        case author
    }

    /// comments 和 keep 写一样
    public struct Delete: Codable, Sendable, Equatable {
        /// 哪条收藏
        public var id: Int64
        /// 要删的评论在平台上的编号（详情里每条评论的 id）
        public var comments: [String]?
        public var keep: Keep?

        public init(id: Int64, comments: [String]? = nil, keep: Keep? = nil) {
            self.id = id
            self.comments = comments
            self.keep = keep
        }
    }

    public struct Deleted: Codable, Sendable, Equatable {
        /// 真删掉的那几条（已经没有的、不是评论的不在里面），按编号先后
        public var deleted: [String]
        public init(deleted: [String]) { self.deleted = deleted }
    }
}
