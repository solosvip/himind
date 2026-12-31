import Foundation
import Shared

/// 每日检查看到哪了（设置里的一项）。时间照库里那样写成字：换成日期再换回来会差一毫秒
struct CheckMarks: Codable, Equatable, Sendable {
    /// 看过的最后一行：什么时候的、哪一行
    struct Spot: Codable, Equatable, Sendable {
        var at: String
        var key = ""
    }

    static let setting = "assistant.check"

    /// 上回看完、上回没看成是什么时候
    var last: String?, failed: String?
    /// 正看着；后台关了、断了还留着它，下回打开马上接着看
    var open: Bool?
    var items: Spot, prompts: Spot, claims: Spot

    /// 头一回只看最近一天的
    init(from time: Date) {
        let start = Spot(at: CoreDatabase.timestamp(time.addingTimeInterval(-86_400)))
        (items, prompts, claims) = (start, start, start)
    }
}

/// 这一回要看的
struct CheckWork: Sendable {
    enum Part: Sendable { case items, prompts, claims }

    let groups: [Library.SortWork.Group]
    let prompts: [Int64], claims: [String]
    let looked: EditAPI.Looked
    /// 每一样看完以后记成看到了哪
    let until: CheckMarks
    var isEmpty: Bool { groups.isEmpty && prompts.isEmpty && claims.isEmpty }
}

// 每日检查的单子（助手第 09 张）：一张是一批改动（kind 是 check），等他点的一处 state 是 undone；眼下这张是最新的那一批。
extension EditRecords {
    /// 眼下这张单子是哪一批
    func sheet() throws -> Int64? { try database.rows("SELECT MAX(id) FROM assistant_batches WHERE kind = 'check'")[0][0].integer }

    /// 没点过的带到新的一张
    func carry(_ rows: [Int64], to batch: Int64) throws {
        for id in rows { try database.execute("UPDATE assistant_changes SET batch_id = ? WHERE id = ?", [.integer(batch), .integer(id)]) }
    }

    func drop(_ rows: [Int64]) throws {
        for id in rows { try database.execute("DELETE FROM assistant_changes WHERE id = ?", [.integer(id)]) }
    }

    /// 不改；time 是 nil 的又放回单子
    func decline(_ rows: [Int64], at time: Date?) throws {
        for id in rows {
            try database.execute("UPDATE assistant_changes SET declined_at = ? WHERE id = ?", [.optional(time.map(CoreDatabase.timestamp)), .integer(id)])
        }
    }

    /// 以前列过、他没照着改的，不再列：点了不改的，改了又撤的，还等着他点的
    func isListed(item: Int64) throws -> Bool { try isListed("c.item_id = ?", .integer(item)) }
    func isListed(prompt: Int64) throws -> Bool { try isListed("json_extract(c.change, '$.edit.prompted._0.id') = ?", .integer(prompt)) }
    func isListed(claim: String) throws -> Bool { try isListed("json_extract(c.change, '$.edit.known._0.spot') = ?", .text(claim)) }

    private func isListed(_ which: String, _ value: SQLite.Value) throws -> Bool {
        try !database.rows("""
            SELECT 1 \(Self.changes) JOIN assistant_batches b ON b.id = c.batch_id AND b.kind = 'check' WHERE \(which) AND \(Self.state) != 'done' LIMIT 1
            """, [value]).isEmpty
    }
}
