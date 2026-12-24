import Foundation

/// 一条收藏拆出来的那些，在它的收藏文件夹里也放一份（.拆解.json）：跟着收藏走，从旧 Mac 并过来的照它认回，不用再花钱拆。
/// 放的是库里现在的样子（照哪几个方向拆过、条目、附带的几句，连同用户改过的字）；树在核心库里，不进这份。
struct KnowledgeSplitFile: Codable, Equatable {
    static let name = ".拆解.json"

    var version = 1
    var splits: [[String: JSONValue]]
    var entries: [[String: JSONValue]]
    var sayings: [[String: JSONValue]]
}

extension KnowledgeStore {
    private static let splitColumns = ["direction", "direction_version", "text_version", "model", "at", "none"]

    /// 一批最多写几份：资料库一次只做一件事，几千份一口气写完，别的全得等着
    static let filingBatch = 50

    /// 又动过的那几条（filed 空着），收藏文件夹里那一份照现在的样子重写：从编号 after 往后写一批。写不进的下回再写，不连累刚做成的那一回。
    /// 后面还有没写的回这一批最后一个编号，没有了回 nil
    @discardableResult
    func fileSplits(after: Int64 = 0) -> Int64? {
        do {
            let found = try database.rows("""
                SELECT k.id, i.folder FROM kb_items k JOIN items i ON i.id = k.item_id
                WHERE k.filed IS NULL AND k.item_id IS NOT NULL AND k.id > ? ORDER BY k.id LIMIT ?
                """, [.integer(after), .integer(Int64(Self.filingBatch + 1))])
            for row in found.prefix(Self.filingBatch) {
                guard let kept = row[0].integer, let path = row[1].text, !path.isEmpty else { continue }
                let folder = root.appending(path: path, directoryHint: .isDirectory)
                // 文件夹不在了的不凭空建一个（「整理备份」会说）
                guard FileManager.default.fileExists(atPath: folder.path) else { continue }
                do {
                    let file = try splitFile(of: kept)
                    if !file.splits.isEmpty || !file.entries.isEmpty {
                        let encoder = JSONEncoder()
                        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
                        try encoder.encode(file).write(to: folder.appending(path: KnowledgeSplitFile.name), options: .atomic)
                    }
                    try database.execute("UPDATE kb_items SET filed = 1 WHERE id = ?", [.integer(kept)])
                } catch {
                    AgentLog.write("知识库：\(path) 的拆解结果没写进文件夹，下回再写：\(error)")
                }
            }
            return found.count > Self.filingBatch ? found[Self.filingBatch - 1][0].integer : nil
        } catch {
            AgentLog.write("知识库：找要重写的拆解结果时出错：\(error)")
            return nil
        }
    }

    func splitFile(of kept: Int64) throws -> KnowledgeSplitFile {
        func read(_ columns: [String], _ sql: String) throws -> [[String: JSONValue]] {
            try database.rows(sql, [.integer(kept)]).map { row in
                Dictionary(uniqueKeysWithValues: zip(columns, row.map(Self.value))).filter { $0.value != .null }
            }
        }
        let entries = KnowledgeTable.entries.columns.filter { $0 != "item" }, sayings = KnowledgeTable.sayings.columns
        return .init(splits: try read(Self.splitColumns,
                                      "SELECT \(Self.splitColumns.joined(separator: ", ")) FROM kb_splits WHERE item = ? ORDER BY direction"),
                     entries: try read(entries, """
                         SELECT \(entries.joined(separator: ", ")) FROM kb_entries WHERE item = ? ORDER BY direction, position, id
                         """),
                     sayings: try read(sayings, """
                         SELECT \(sayings.map { "s." + $0 }.joined(separator: ", ")) FROM kb_sayings s JOIN kb_entries e ON e.id = s.entry
                         WHERE e.item = ? ORDER BY s.entry, s.position, s.id
                         """))
    }

    /// 这条收藏的文件夹里带着拆解结果、库里却一份没有（旧 Mac 并过来的）：照它认回。树上的位置不在这份里，
    /// 长到过树上的、在待归类的几句退回「等着沉淀」
    func adopt(_ item: Int64, in folder: URL, at: Date) throws {
        guard let data = try? Data(contentsOf: folder.appending(path: KnowledgeSplitFile.name)),
              let file = try? JSONDecoder().decode(KnowledgeSplitFile.self, from: data), !file.splits.isEmpty else { return }
        if let kept = try enrolled(item), try !database.rows("SELECT 1 FROM kb_splits WHERE item = ?", [.integer(kept)]).isEmpty { return }
        _ = try turn(.user, at: at) { turn in
            let kept = try enroll(item)
            for split in file.splits {
                let row = Self.row(split, Self.splitColumns)
                let columns = ["item"] + Self.splitColumns
                try database.execute("INSERT INTO kb_splits (\(columns.joined(separator: ", "))) VALUES (\(Self.marks(columns.count)))",
                                     [.integer(kept)] + Self.splitColumns.map { row[$0] ?? .null })
            }
            var ids: [String: String] = [:]
            for one in file.entries {
                var row = Self.row(one, KnowledgeTable.entries.columns)
                guard let old = row["id"]?.text else { continue }
                let id = try keepable(old, .entry, in: .entries)
                ids[old] = id
                (row["id"], row["item"]) = (.text(id), .integer(kept))
                try turn.insert(.entries, row)
            }
            for one in file.sayings {
                var row = Self.row(one, KnowledgeTable.sayings.columns)
                guard let old = row["id"]?.text, let entry = row["entry"]?.text.flatMap({ ids[$0] }) else { continue }
                (row["id"], row["entry"]) = (.text(try keepable(old, .saying, in: .sayings)), .text(entry))
                if ["settled", "waiting"].contains(row["state"]?.text ?? "") { row["state"] = .text("pending") }
                row["waiting"] = nil
                try turn.insert(.sayings, row)
            }
            for id in ids.values { try turn.regroup(id) }
        }
    }

    /// 文件里带来的号能用就用原来的，不像个号、或这台已经有了的换一个
    private func keepable(_ id: String, _ kind: KnowledgeID.Kind, in table: KnowledgeTable) throws -> String {
        let taken = try !database.rows("SELECT 1 FROM \(table.rawValue) WHERE id = ?", [.text(id)]).isEmpty
        return KnowledgeID.isValid(id, kind) && !taken ? id : KnowledgeID.new(kind)
    }

    private static func value(_ value: SQLite.Value) -> JSONValue {
        switch value {
        case .integer(let number): .int(number)
        case .text(let text): .string(text)
        case .blob, .null: .null
        }
    }

    /// 只认表里有的几栏：文件是从别处来的，里面的键名不往语句里拼
    private static func row(_ object: [String: JSONValue], _ columns: [String]) -> KnowledgeTable.Row {
        var row: KnowledgeTable.Row = [:]
        for column in columns {
            switch object[column] {
            case .string(let text)?: row[column] = .text(text)
            case .int(let number)?: row[column] = .integer(number)
            default: break
            }
        }
        return row
    }
}
