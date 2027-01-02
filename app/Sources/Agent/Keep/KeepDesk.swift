import Foundation
import Shared

// 聊着整理要摆在手边的收藏全文（知识库第 42 张）：都从资料库里现取。别人的评论不带，作者自己在评论里回的带着（KnowledgeText 的 studied）。
extension Library {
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

    /// 沾边的、说着说着提到的：后来删了的、标了不给看的跳过
    func keepNear(_ keys: [String]) throws -> [ReportMaterial] {
        let ids = try keys.compactMap(extractItem), marks = try database.marks.states(ids)
        return try keepHeads(ids.filter { marks[$0]?.withheld == false })
    }

    /// 来源/平台编号，照给的先后
    func keepKeys(_ items: [Int64]) throws -> [String] {
        let rows = Dictionary(uniqueKeysWithValues: try lookup(items).map { ($0.id, $0) })
        return items.compactMap { rows[$0].flatMap(reference)?.key }
    }

    /// 有几个视频还没转成文字
    func unheard(_ item: Int64) throws -> Int {
        switch try extractReady(item) {
        case .ready(let count), .untranscribed(let count): count
        case .transcribing: 1
        case .gone, .downloading: 0
        }
    }

    private func reference(_ item: WindowAPI.Item) -> ReportRecords.Source? {
        item.sourceId.map {
            .init(key: "\(item.source)/\($0)", kind: .item, title: KnowledgeStore.title(item.lead), author: item.authorName, source: item.source)
        }
    }
}
