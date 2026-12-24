import Foundation
import Shared

// 哪个来源用哪一套分类（图片页第 02 张，用户 2026-12-23 定）：图片、GitHub 各有自己的一套，别的来源共用一套（CategoryAPI.own）。
// 分类记着它是哪一套（categories.source，共用的空着）；收藏不另外记，照它的来源认，所以放进、自动归类、恢复、并入旧 Mac 的都照同一条规矩。
extension ItemCategories {
    /// source 那一栏写的来源用哪一套；共用的是 NULL
    static func setSQL(_ source: String) -> String {
        "CASE WHEN \(source) IN (\(CategoryAPI.own.map { "'\($0)'" }.joined(separator: ", "))) THEN \(source) END"
    }

    /// 这一条收藏用哪一套；共用的（和已经没有了的）是 nil
    func set(of item: Int64) throws -> String? {
        try database.rows("SELECT \(Self.setSQL("source")) FROM items WHERE id = ?", [.integer(item)]).first?[0].text
    }

    /// 这几条用的都是这个分类那一套；有一条不是就一条都不放
    func requireSame(_ category: CategoryAPI.Category, _ items: [Int64]) throws {
        let marks = Array(repeating: "?", count: items.count).joined(separator: ",")
        let other = try database.rows("SELECT 1 FROM items WHERE id IN (\(marks)) AND \(Self.setSQL("source")) IS NOT ? LIMIT 1",
                                      items.map { .integer($0) } + [category.source.map { .text($0) } ?? .null])
        guard other.isEmpty else { throw Problem.otherSet }
    }
}
