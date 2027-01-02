import Foundation

// 点「存到知识库」（知识库第 42 张、助手第 18 张）：助手读这一条、翻全部收藏里有关的和知识库里已经有的那一页，先说它怎么看，接着聊；
// 聊定了写成一页。说的、答的和别的话一样在那段聊天里；它末尾给的几句回话在 AssistantAPI.Line.replies，点一句就是说那一句（AssistantAPI.say）。
public enum AssistantKeepAPI {
    /// POST Keep 点了「存到知识库」，记下就回（Line，state 是 running），接着在后台想。没选模型 428，上一句还没答完 409
    public static let keep = "/v1/assistant/keep"
    public static let paths: Set<String> = [keep]
    /// 一回最多整理几条
    public static let mostItems = 20

    /// topic 是补进知识库里已经有的那一页（n 开头）；没写是聊着定
    public struct Keep: Codable, Sendable, Equatable {
        public var items: [Int64]
        public var topic: String?
        public init(items: [Int64], topic: String? = nil) { (self.items, self.topic) = (items, topic) }
    }
}
