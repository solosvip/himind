import Foundation
import Shared

/// 写过的报告（核心库的 assistant_reports，助手第 06 张）：正文是 ReportText 写回去的那份，每句凭哪一条、哪句原话的记号都在里面。
struct ReportRecords {
    typealias State = ReportAPI.State

    struct Row: Sendable, Equatable {
        let id: Int64
        /// 为聊天里哪一句写的；那段聊天没有了是 nil
        let line: Int64?
        let title: String, asked: String
        var state: State
        var body: String
        let sources: [Source]
        /// 另存的那份 MD 在「报告」文件夹里叫什么；没存、删了的是 nil
        var file: String?
        let beganAt: Date
        var problem: String?
        var trashed = false
    }

    /// 交给模型写的一条，照那时候的样子记着：后来收藏删了，照它说这是哪一条
    struct Source: Codable, Equatable, Sendable {
        /// 原文里的一张图、一段视频；url 是下载地址，换了文件名也认得，cover 是视频的封面
        struct Medium: Codable, Equatable, Sendable {
            var kind: Knowledge.Media.Kind
            var n: Int
            var url: String
            var cover: String?
        }

        var key: String
        var kind: AssistantAPI.Ref.Kind
        var title: String
        var author: String?
        var source: String?
        /// 收藏在原网站的地址，网页的网址
        var url: String?
        var media: [Medium]?

        var group: ReportAPI.Source.Group {
            switch kind {
            case .topic, .entry, .report, .edit: .knowledge
            case .item: source == Agent.Source.github.id ? .github : .item
            case .prompt: .prompt
            case .web: .web
            }
        }
    }

    let database: SQLite

    /// 开始写一份。还记着「正在写」的是上回写到一半 himind 关了的；一个字都没写出来的，趁这时候清掉
    func begin(_ title: String, asked: String, line: Int64, model: String, _ sources: [Source], at time: Date) throws -> Int64 {
        try database.execute("UPDATE assistant_reports SET state = 'stopped', ended_at = ? WHERE state = 'writing'", [Self.stamp(time)])
        try database.execute("DELETE FROM assistant_reports WHERE body = ''")
        try database.execute("""
            INSERT INTO assistant_reports (line_id, title, asked, state, sources, model, began_at) VALUES (?, ?, ?, 'writing', ?, ?, ?)
            """, [.integer(line), .text(title), .text(asked), try KnowledgeStore.json(sources), .text(model), Self.stamp(time)])
        return try database.rows("SELECT last_insert_rowid()")[0][0].integer ?? 0
    }

    func end(_ id: Int64, _ state: State, body: String, problem: String?, at time: Date) throws {
        try database.execute("UPDATE assistant_reports SET state = ?, body = ?, problem = ?, ended_at = ? WHERE id = ?",
                             [.text(state.rawValue), .text(body), .optional(problem), Self.stamp(time), .integer(id)])
    }

    /// 改了一段：改以前的整份留一份
    func revise(_ id: Int64, body: String, sources: [Source], line: Int64, at time: Date) throws {
        try database.execute("""
            INSERT INTO assistant_report_edits (report_id, line_id, body, sources, at) SELECT id, ?, body, sources, ? FROM assistant_reports WHERE id = ?
            """, [.integer(line), Self.stamp(time), .integer(id)])
        try database.execute("UPDATE assistant_reports SET body = ?, sources = ? WHERE id = ?",
                             [.text(body), try KnowledgeStore.json(sources), .integer(id)])
    }

    /// 退回最近那次改以前的；没有可撤的回 false。撤过的那一行留着，只记是哪一句改的
    func undo(_ id: Int64, at time: Date) throws -> Bool {
        let last = "SELECT id FROM assistant_report_edits WHERE report_id = ? AND undone_at IS NULL ORDER BY id DESC LIMIT 1"
        guard let edit = try database.rows(last, [.integer(id)]).first else { return false }
        try database.execute("""
            UPDATE assistant_reports SET (body, sources) = (SELECT body, sources FROM assistant_report_edits WHERE id = ?) WHERE id = ?
            """, [edit[0], .integer(id)])
        try database.execute("UPDATE assistant_report_edits SET undone_at = ?, body = '', sources = '[]' WHERE id = ?", [Self.stamp(time), edit[0]])
        return true
    }

    /// 改过几处、都还撤得回去
    func edits(_ id: Int64) throws -> Int {
        Int(try database.rows("SELECT COUNT(*) FROM assistant_report_edits WHERE report_id = ? AND undone_at IS NULL", [.integer(id)])[0][0].integer ?? 0)
    }

    /// 聊天里的这一句改过哪份报告；撤没撤过，后来又改过没有。没改过的是 nil
    func edit(by line: Int64) throws -> (report: Int64, undone: Bool, last: Bool)? {
        try database.rows("""
            SELECT report_id, undone_at IS NOT NULL, NOT EXISTS (
              SELECT 1 FROM assistant_report_edits later WHERE later.report_id = edits.report_id AND later.id > edits.id AND later.undone_at IS NULL)
            FROM assistant_report_edits edits WHERE line_id = ? ORDER BY id DESC LIMIT 1
            """, [.integer(line)]).first.flatMap { row in row[0].integer.map { ($0, row[1].integer == 1, row[2].integer == 1) } }
    }

    func setFile(_ file: String?, of id: Int64) throws {
        try database.execute("UPDATE assistant_reports SET file = ? WHERE id = ?", [.optional(file), .integer(id)])
    }

    func setTitle(_ title: String, of id: Int64) throws {
        try database.execute("UPDATE assistant_reports SET title = ? WHERE id = ?", [.text(title), .integer(id)])
    }

    /// 只删废纸篓里的
    func purge(_ ids: [Int64]) throws {
        for id in ids { try database.execute("DELETE FROM assistant_reports WHERE id = ? AND trashed_at IS NOT NULL", [.integer(id)]) }
    }

    func setTrashed(_ time: Date?, _ id: Int64) throws {
        try database.execute("UPDATE assistant_reports SET trashed_at = ? WHERE id = ?", [.optional(time.map(CoreDatabase.timestamp)), .integer(id)])
    }

    /// 废纸篓里的也回，看 trashed
    func row(_ id: Int64) throws -> Row? { try rows("id = ?", [.integer(id)]).first }

    /// 列出来的：新的在前；废纸篓里的，刚移进去的在前。一个字都没写出来的不列，正在写的列
    func list() throws -> ReportAPI.List {
        func listed(_ which: String) throws -> [ReportAPI.Summary] {
            try rows(which, []).map { row in
                let text = ReportText(row.body)
                return .init(id: row.id, title: row.title, state: row.state, beganAt: row.beganAt, lead: text.lead, used: text.keys.count)
            }
        }
        return .init(reports: try listed("trashed_at IS NULL AND (body != '' OR state = 'writing') ORDER BY id DESC"),
                     trashed: try listed("trashed_at IS NOT NULL AND body != '' ORDER BY trashed_at DESC, id DESC"))
    }

    /// 这几份现在叫什么；废纸篓里的不在里面
    func titles(_ ids: [Int64]) throws -> [Int64: String] {
        try ids.reduce(into: [:]) { found, id in
            found[id] = try database.rows("SELECT title FROM assistant_reports WHERE id = ? AND trashed_at IS NULL", [.integer(id)]).first?[0].text
        }
    }

    private func rows(_ which: String, _ values: [SQLite.Value]) throws -> [Row] {
        let columns = "id, line_id, title, asked, state, body, sources, file, began_at, problem, trashed_at IS NOT NULL"
        return try database.rows("SELECT \(columns) FROM assistant_reports WHERE \(which)", values).compactMap { row in
            guard let id = row[0].integer, let state = row[4].text.flatMap(State.init) else { return nil }
            return Row(id: id, line: row[1].integer, title: row[2].text ?? "", asked: row[3].text ?? "", state: state, body: row[5].text ?? "",
                       sources: KnowledgeStore.read([Source].self, row[6]) ?? [], file: row[7].text,
                       beganAt: row[8].text.flatMap(CoreDatabase.date) ?? .distantPast, problem: row[9].text, trashed: row[10].integer == 1)
        }
    }

    private static func stamp(_ time: Date) -> SQLite.Value { .text(CoreDatabase.timestamp(time)) }
}
