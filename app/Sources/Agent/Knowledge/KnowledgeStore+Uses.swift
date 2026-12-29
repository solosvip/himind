import Foundation

// 一个主题的「相关资源」（工单 知识库 22）：能直接拿去用的条目，一个拆解方向一组。只列用法是「读」「打开」「挑」的：
// 知识点的话已经写在页上，提示词另有一页。多像才列在 KnowledgeFinder+Uses.swift。
extension KnowledgeStore {
    /// 列哪几种用法，几组照这个先后
    static let useful: [Knowledge.Direction.Use] = [.read, .open, .pick]

    /// 可能列在这一页的一个条目
    struct Useful: Sendable, Equatable {
        enum Tie: Sendable, Equatable {
            /// 有话长在这一页，头一句是页上的第几句
            case here(Int)
            /// 和这一页用到的某条收藏是同一条拆出来的
            case beside
            case apart
        }

        var entry: String
        var direction: String
        var tie: Tie
    }

    /// 可能列在这一页的几个。用户移除过的不算；这一页有它的话、句句都有误的也不算；选题写过了、过时了、日子过了的不算
    func useful(on page: Knowledge.Topic) throws -> [Useful] {
        let useful = try directions.list().filter { Self.useful.contains($0.use) }, files = useful.compactMap(\.id)
        guard !files.isEmpty else { return [] }
        let late = try late(useful.filter { $0.use == .pick }.compactMap(\.id))
        var here: [String: Int] = [:], wrong: Set<String> = []
        for (index, claim) in page.claims.enumerated() {
            for one in claim.supports {
                if claim.mark == .wrong { wrong.insert(one.entry) } else if here[one.entry] == nil { here[one.entry] = index }
            }
        }
        let dropped = try dropped(from: page.id), sources = Set(try shape[page.id]?.items ?? [])
        return try database.rows(Self.usefulEntries(files.count), files.map(SQLite.Value.text)).compactMap { row in
            guard let id = row[0].text, let direction = row[1].text, let item = row[2].integer, !dropped.contains(id), !late.contains(id) else { return nil }
            if let at = here[id] { return .init(entry: id, direction: direction, tie: .here(at)) }
            return wrong.contains(id) ? nil : .init(entry: id, direction: direction, tie: sources.contains(item) ? .beside : .apart)
        }
    }

    /// 这几个方向拆出来、还在知识库里的全部条目。标过已写、已过时的选题除外
    static func usefulEntries(_ directions: Int) -> String {
        """
        SELECT id, direction, item FROM kb_entries
        WHERE direction IN (\(marks(directions))) AND status IS NULL AND aside_at IS NULL AND removed_at IS NULL
        ORDER BY made_at, position, id
        """
    }

    /// 用户从这个主题移除的；并进来的主题原来移除的也算
    private func dropped(from topic: String) throws -> Set<String> {
        Set(try database.rows("""
            WITH RECURSIVE was(id) AS (SELECT ?1 UNION SELECT n.id FROM kb_nodes n JOIN was ON n.gone_to = was.id)
            SELECT entry FROM kb_dropped WHERE topic IN (SELECT id FROM was)
            """, [.text(topic)]).compactMap { $0[0].text })
    }

    /// 挑中的几个照方向分好组，组里照给的先后。一个都没有是 nil
    func uses(_ picked: [Useful]) throws -> [Knowledge.Uses]? {
        guard !picked.isEmpty else { return nil }
        var rows: [String: OwnedRow] = [:]
        for chunk in Self.chunks(picked.map(\.entry)) {
            for row in try self.rows(.entries, "WHERE id IN (\(Self.marks(chunk.count)))", chunk.map(SQLite.Value.text)) { row["id"].map { rows[$0] = row } }
        }
        let files = try directions.list()
        return Self.useful.flatMap { use in files.filter { $0.use == use } }.compactMap { file in
            let group = picked.filter { $0.direction == file.id }.compactMap { one in
                rows[one.entry].map { row in
                    Knowledge.Uses.One(id: one.entry, title: row["title"] ?? "", summary: row["summary"] ?? "", take: Self.handy(file.use, row))
                }
            }
            return group.isEmpty ? nil : .init(direction: file.ref, use: file.use, rows: group)
        }
    }

    /// 当场能拿走的那一份：读的给正文里第一个代码块（写作方法的模板），打开的给网址
    private static func handy(_ use: Knowledge.Direction.Use, _ row: OwnedRow) -> Knowledge.Take? {
        let body = row["body"] ?? ""
        return use == .read ? firstBlock(body).flatMap { $0.isEmpty ? nil : .init(text: $0) } : take(use, fields(row), body, whole: true)
    }
}
