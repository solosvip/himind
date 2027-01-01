import Foundation
import Shared

/// 点「存到知识库」那一句的附注：接在「他」后面给 AI 看。窗口要的题目、再来一回要的是哪几条，都从它认回来
enum KeepWords {
    static let filled = Rejection(status: 409, message: "这一屏已经交过了")
    static let gone = Rejection(status: 404, message: "找不到这条收藏，可能已被删除")
    static let noPage = Rejection(status: 404, message: "知识库里没有这一页，可能已被删除")

    private static let lead = "点了「存到知识库」，要整理的是 ", page = "在知识库的 "

    static func place(_ items: [(key: String, title: String)], page topic: (key: String, title: String)?) -> String {
        (topic.map { "\(page)\($0.key)《\($0.title)》这一页，" } ?? "") + lead + items.map { "\($0.key)《\($0.title)》" }.joined(separator: "、")
    }

    /// 头一条的题目；几条一起的写一共几条
    static func title(in place: String?) -> String? {
        let items = items(in: place)
        return items.first.map { brief($0.title) + (items.count > 1 ? " 等 \(items.count) 条" : "") }
    }

    /// 推文的题目就是开头一大段：写在聊天里、页底的截短，尽量断在标点上
    static func brief(_ title: String) -> String {
        guard title.count > 24 else { return title }
        let start = title.prefix(24), stop = start.lastIndex { "，。！？；：,.!?;: ".contains($0) }
        return (stop.map { start.distance(from: start.startIndex, to: $0) >= 8 ? start[..<$0] : start } ?? start) + "…"
    }

    /// 单独站成一段的话：末尾要有句号
    static func sentence(_ text: String) -> String {
        let text = KnowledgeWording.ended(text)
        return text.isEmpty || text.last.map { "。！？…".contains($0) } == true ? text : text + "。"
    }

    static func keys(in place: String?) -> (items: [String], topic: String?)? {
        let items = items(in: place).map(\.key)
        guard let place, !items.isEmpty else { return nil }
        let topic = place.hasPrefix(page) ? place.dropFirst(page.count).prefix { $0 != "《" } : ""
        return (items, String(topic).orNil)
    }

    private static func items(in place: String?) -> [(key: String, title: String)] {
        guard let place, let lead = place.range(of: lead) else { return [] }
        return place[lead.upperBound...].matches(of: /([a-z]+\/[^《》]+?)《(.*?)》(?=、[a-z]+\/[^《》]+?《|$)/).map { (String($0.output.1), String($0.output.2)) }
    }
}
