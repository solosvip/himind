import Foundation

// 删除名单（第 1 段第 11 张工单，规格「资料库」）：删掉的评论只记「哪个平台的哪条编号」，不留内容。
// 插件重新抓取时名单里的直接跳过（Library.collect 交给适配器拿掉）；只管评论：收件时用户点保存的那一条（对话的第一条）不拦。
final class DeletedComments {
    private let database: SQLite
    /// 一句 SQL 里最多放几个编号（SQLite 默认最多 999 个参数）
    private static let chunk = 500

    init(_ database: SQLite) {
        self.database = database
    }

    /// ids 里哪些在名单里
    func listed(source: String, among ids: [String]) throws -> Set<String> {
        var found: Set<String> = []
        for start in stride(from: 0, to: ids.count, by: Self.chunk) {
            let part = Array(ids[start..<min(start + Self.chunk, ids.count)])
            let marks = Array(repeating: "?", count: part.count).joined(separator: ", ")
            let rows = try database.rows("SELECT comment_id FROM deleted_comments WHERE source = ? AND comment_id IN (\(marks))",
                                         [.text(source)] + part.map(SQLite.Value.text))
            found.formUnion(rows.compactMap { $0[0].text })
        }
        return found
    }

    /// 记进名单，这条收藏里不再算有它们（插件在 X 上给这几条打的蓝勾跟着没了）。在 CoreDatabase.removeComments 的事务里
    func record(source: String, ids: [String], item: Int64, at time: Date) throws {
        for id in ids {
            try database.execute("INSERT OR IGNORE INTO deleted_comments (source, comment_id, deleted_at) VALUES (?, ?, ?)",
                                 [.text(source), .text(id), .text(CoreDatabase.timestamp(time))])
            try database.execute("DELETE FROM item_members WHERE item_id = ? AND member_id = ?", [.integer(item), .text(id)])
        }
    }
}
