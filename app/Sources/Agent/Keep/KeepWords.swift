import Foundation
import Shared

/// 点「存到知识库」那一句和它的附注：接在「他」后面给 AI 看。窗口要的题目、再来一回要的是哪几条，都从它认回来
enum KeepWords {
    /// 点的那一下，聊天里写成他说的一句
    static let said = "存到知识库", more = "补进知识库的这一页"
    static let gone = Rejection(status: 404, message: "找不到这条收藏，可能已被删除")
    static let noPage = Rejection(status: 404, message: "知识库里没有这一页，可能已被删除")

    static func isClick(_ text: String) -> Bool { text == said || text == more }

    /// 接着聊的时候，他那会儿看着别的、选中了字、点着一句的，要告诉它
    static func beside(_ place: String?, _ items: [String]) -> String? {
        guard let place else { return nil }
        let others = place.matches(of: /([a-z]+\/[A-Za-z0-9_-]+)《/).contains { !items.contains(String($0.output.1)) }
        return others || [PickedWords.lead, KnownSpot.opened, KnownSpot.picked].contains(where: place.contains) ? place : nil
    }

    private static let lead = "点了「存到知识库」，要整理的是 ", page = "在知识库的 "
    /// 以前摆过一屏给他点，交出去的那一句没写话，点了什么只在附注里
    private static let filled = "把摆出来的一屏点好交了："

    static func chosen(in place: String?) -> String? { place.flatMap { $0.hasPrefix(filled) ? String($0.dropFirst(filled.count)) : nil } }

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
