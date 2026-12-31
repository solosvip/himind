import Foundation

/// 主题页下面那条时间线（知识库第 19 张）：不另写一份，照这一页放着的说法排。
/// 写着「时间线上那一句」的上，日子用事情发生的那天；不知道的用那一份发布的日子，写明是发布；都没有的不上。同一天、同一份带来的合成一条。
/// 那天不算数了的旧句挂在下面；有旧句、却没写那一句的，用换上来的那条的小名字和短句，没有换上来的写「某某」不再算数，为什么写在那一句自己下面。
/// 当时就说错了的不上。
struct KnowledgeTimeline {
    private struct Entry {
        var on: String
        var published: Bool
        var texts: [String] = []
        /// 没有哪句接替的几句，各叫什么
        var ended: [String] = []
        /// 照它写的几句（换过的还是原来那一句）
        var said: [String] = []
        var olds: [String] = []
        var item: String?

        var text: String { (texts + (ended.isEmpty ? [] : [ended.joined() + "不再算数"])).joined(separator: "；") }
    }

    private let placed: [KnowledgeStore.Placed]
    private let byId: [String: KnowledgeStore.Placed]
    private var entries: [Entry] = []

    init(_ placed: [KnowledgeStore.Placed]) {
        self.placed = placed
        byId = Dictionary(placed.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let kept = placed.filter { $0.state != "wrong" }
        for one in kept { if let event = one.event, let when = Self.day(of: one) { add(event, of: one, when) } }
        for old in kept where !old.isLive { hang(old) }
    }

    /// 最近的在前；只知道到月的，排在那个月写明了哪天的后面
    var moments: [Knowledge.Moment] {
        entries.enumerated().sorted { ($0.element.on, $1.offset) > ($1.element.on, $0.offset) }.map { _, one in
            let claims = one.said.compactMap(now).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
            return .init(on: one.on, published: one.published ? true : nil, text: one.text, claims: claims, olds: one.olds,
                         who: who(one.said), item: one.item)
        }
    }

    private static func day(of one: KnowledgeStore.Placed) -> (on: String, published: Bool)? {
        if let since = one.row["since"] { return (since, one.row["dated"] == "published") }
        return one.day.map { ($0, true) }
    }

    private mutating func add(_ text: String, of one: KnowledgeStore.Placed, _ when: (on: String, published: Bool)) {
        let item = one.supports.first?.item
        let at = entries.firstIndex { $0.on == when.on && $0.published == when.published && $0.item == item } ?? {
            entries.append(.init(on: when.on, published: when.published, item: item))
            return entries.count - 1
        }()
        if !entries[at].texts.contains(text) { entries[at].texts.append(text) }
        entries[at].said.append(one.id)
    }

    private mutating func hang(_ old: KnowledgeStore.Placed) {
        let next = old.row["became"].flatMap { byId[$0] }
        if let next, let at = entries.firstIndex(where: { $0.said.contains(next.id) }) { return entries[at].olds.append(old.id) }
        // 同一天同一份划掉的，已经有一条了
        let name = "「\(old.label ?? KnowledgeWording.head(of: old.short ?? old.row["text"] ?? ""))」"
        if let until = old.row["until"], let at = entries.firstIndex(where: { $0.on == until && !$0.published && ($0.item == old.over || old.over == nil) }) {
            entries[at].olds.append(old.id)
            // 那一条说的只是别的几句不再算数了，这一句也写上
            if !entries[at].ended.isEmpty, !entries[at].ended.contains(name) { entries[at].ended.append(name) }
            return
        }
        let short = next.map { [$0.label, $0.short ?? KnowledgeWording.head(of: $0.row["text"] ?? "")].compactMap { $0 }.joined(separator: "：") }
        guard let when = old.row["until"].map({ ($0, false) }) ?? next.flatMap(Self.day) else { return }
        entries.append(.init(on: when.0, published: when.1, texts: short.map { [$0] } ?? [], ended: short == nil ? [name] : [],
                             said: next.map { [$0.id] } ?? [], olds: [old.id], item: old.over))
    }

    /// 换过的一句，现在是页上哪一句
    private func now(_ id: String) -> String? {
        var one = byId[id]
        for _ in 0..<50 {
            guard let here = one, !here.isLive else { return one?.id }
            one = here.row["became"].flatMap { byId[$0] }.flatMap { here.turned(into: $0) ? $0 : nil }
        }
        return nil
    }

    private func who(_ said: [String]) -> [String] {
        said.compactMap { byId[$0] }.flatMap(\.who).reduce(into: []) { if !$0.contains($1), $0.count < 3 { $0.append($1) } }
    }
}
