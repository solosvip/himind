import Foundation

// 复制路径给 AI（第 1 段第 17 张工单，规格用户故事 51、52）：网页要几条收藏的 内容.md 在哪，拼好字交给外框放进剪贴板
// （BridgeMessage 的 copy）。给完整路径（资料库在哪就是哪），AI 照着读 md，顺着里面的相对路径就能看图。
// 文件不在的（只存了链接、还没补全）不给，网页照回话说有几条没复制。网页那边照同一份格式写（web/src/bridge），样例在
// app/Tests/Samples/WindowMessages.json。
public enum ContentPaths {
    /// GET ?ids=7,9（1～WindowAPI.maxLimit 个收藏的编号，逗号隔开），回 Paths
    public static let path = "/v1/items/paths"

    public struct Paths: Codable, Sendable, Equatable {
        /// 按问的先后，重复的只给一次；没有这一条了、内容.md 不在的不在里面
        public var paths: [Entry]
        public init(paths: [Entry]) { self.paths = paths }
    }

    public struct Entry: Codable, Sendable, Equatable {
        public var id: Int64
        /// 内容.md 的完整路径
        public var path: String
        public init(id: Int64, path: String) {
            self.id = id
            self.path = path
        }
    }
}
