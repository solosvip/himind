import Foundation
import Shared

/// 整理一条收藏时要摆在手边的（知识库第 42 张）：那一条的全文、原因表和分类表、他最近存了什么、他自己写的整理办法。都从资料库里现取，不问 AI
struct KeepDesk: Sendable {
    /// 最近存的一条：猜他为什么收，只凭它
    struct Recent: Sendable {
        let key: String, title: String
        /// 照用户的时区
        let day: String
        let reasons: [String]
    }

    /// 他自己写的一份整理办法（拆解方向）：自己加的，或者自带的、正文改过的
    struct Guide: Sendable { let id: String, name: String, text: String }

    var heads: [ReportMaterial]
    /// 原因表；现在标着哪几个；是不是他自己动过的（动过的不改）
    var reasons: [(id: Int64, name: String)] = []
    var marked: [Int64] = [], isMarkedByUser = false
    /// 分类表，和这一条用的是哪一套；现在放在哪几类，其中哪几类是 AI 放的
    var names = CategoryNames([])
    var shelf: String?
    var placed: [Int64] = [], placedByAI: Set<Int64> = []
    var recent: [Recent] = []
    var guides: [Guide] = []

    /// 分类是他自己放的：不改
    var isPlacedByUser: Bool { !placed.isEmpty && !placed.allSatisfy(placedByAI.contains) }
}

extension Library {
    /// 最近几条拿来猜他为什么收
    static let recentForKeep = 60

    /// 整理得了的才回：没有的、在废纸篓里的、标了「不给其他 AI 看」的说一声
    func keepable(_ items: [Int64]) throws {
        let marks = try database.marks.states(items), here = Set(try lookup(items).map(\.id))
        for id in items {
            guard here.contains(id), try database.trash.isTrashed(id) == false else { throw Rejection(status: 404, message: "找不到这条收藏，可能已被删除") }
            guard marks[id]?.withheld == false else { throw Rejection(status: 409, message: "这条收藏标了「不给其他 AI 看」，不拿去整理") }
        }
    }

    func keepHeads(_ items: [Int64]) throws -> [ReportMaterial] {
        let rows = Dictionary(uniqueKeysWithValues: try lookup(items).map { ($0.id, $0) })
        return try items.compactMap { id in try rows[id].flatMap(reference).flatMap { try reportItem($0, studied: true) } }
    }

    private func reference(_ item: WindowAPI.Item) -> ReportRecords.Source? {
        item.sourceId.map {
            .init(key: "\(item.source)/\($0)", kind: .item, title: KnowledgeStore.title(item.lead), author: item.authorName, source: item.source)
        }
    }

    /// 几条一起整理的、补进旧页的，原因和分类不改：一条一个样
    func keepDesk(_ items: [Int64], labels: Bool) throws -> KeepDesk {
        var desk = KeepDesk(heads: try keepHeads(items))
        desk.guides = try knowledge.directions.list().filter { file in
            guard let id = file.id, file.on, !file.body.isEmpty else { return false }
            return BuiltInDirections.all.first { $0.id == id }.map { $0.version != file.version } ?? true
        }.map { .init(id: $0.id ?? "", name: $0["name"] ?? "", text: $0.body) }
        guard labels, let item = items.first else { return desk }
        desk.reasons = try database.reasons.all().map { ($0.id, $0.name) }
        desk.marked = try database.reasons.of([item])[item] ?? []
        desk.isMarkedByUser = try database.reasons.touched(item)
        desk.names = CategoryNames(try database.categories.all())
        desk.shelf = try database.categories.set(of: item)
        desk.placed = try database.categories.of([item])[item] ?? []
        desk.placedByAI = Set(try lookup([item]).first?.aiCategories ?? [])
        desk.recent = try recentlySaved(besides: items)
        return desk
    }

    private func recentlySaved(besides items: [Int64]) throws -> [KeepDesk.Recent] {
        let ids = try database.keeps.recent(Self.recentForKeep + items.count).filter { !items.contains($0) }
        let reasons = try database.reasons.of(ids), names = Dictionary(uniqueKeysWithValues: try database.reasons.all().map { ($0.id, $0.name) })
        return try lookup(ids).compactMap { item in
            item.sourceId.map { .init(key: "\(item.source)/\($0)", title: KnowledgeStore.title(item.lead), day: LocalTime.day(item.savedAt, timeZone),
                                      reasons: (reasons[item.id] ?? []).compactMap { names[$0] }) }
        }
    }
}
