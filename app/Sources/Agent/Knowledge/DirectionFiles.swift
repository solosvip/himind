import Foundation

/// 拆解方向：资料库最外层「拆解方向」文件夹，一份一个 MD（DirectionFile），用户自己的东西，进备份。每回都现看文件夹，
/// 用户在访达里加的、改的、删的，下回就照新的。没写号的补一个写进文件；拷了一份出来、号重了的，新的那份换个号。
/// 自带的四份（BuiltInDirections）第一次有人要的时候才放进来，放过就不再放：删掉的不会自己回来，改过的不会被盖掉；
/// 说明一个字没改过的，应用更新以后跟着换成新的。先后、放过哪几份记在设置表里。
/// 改动都从 KnowledgeTurn 走，这里只管读写文件；一回没做成，动过的文件由 restore 放回原样。
final class DirectionFiles {
    typealias Row = KnowledgeTable.Row

    static let folderName = "拆解方向"
    /// 设置表里的那一项：{"order":[…],"installed":{"d0000000001":"说明的指纹"}}
    static let setting = "knowledge_directions"
    /// 词表在一回里也当一行，号就叫这个
    static let words = "words"
    static let columns = ["id", "name", "icon", "when", "when_not", "use", "group", "on", "preset", "settles", "body", "position"]
    /// 删掉一份时整个文件的字也记下，退回时一个字不差地放回去
    static let whole = "file"

    private struct Kept: Codable {
        var order: [String] = []
        var installed: [String: String] = [:]
    }

    private let database: SQLite
    let folder: URL
    private let files = FileManager.default
    /// 这一回动过的文件原来是什么样（没有的是 nil）
    private var touched: [URL: Data?] = [:]

    init(_ database: SQLite, root: URL) {
        self.database = database
        folder = root.appending(path: Self.folderName, directoryHint: .isDirectory)
    }

    // MARK: - 读

    /// 全部方向，照用户排的先后；新来的排在最后
    func list() throws -> [DirectionFile] {
        var kept = try self.kept()
        try install(&kept)
        var seen: Set<String> = []
        var found: [DirectionFile] = []
        for url in try urls() {
            guard var file = DirectionFile(url) else { continue }
            if file.id == nil || seen.contains(file.id!) {
                file.id = KnowledgeID.new(.direction)
                try save(file)
            }
            seen.insert(file.id!)
            found.append(file)
        }
        let order = Dictionary(kept.order.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        return found.enumerated().sorted { a, b in
            (order[a.element.id!] ?? .max, a.offset) < (order[b.element.id!] ?? .max, b.offset)
        }.map(\.element)
    }

    func file(_ id: String) throws -> DirectionFile? { try list().first { $0.id == id } }

    /// 词表：几张单子，拆解方向里写着「照词表里的……挑一个」的照它挑
    func wordLists() throws -> WordLists {
        var kept = try self.kept()
        try install(&kept)
        return WordLists(try? String(contentsOf: wordsFile, encoding: .utf8))
    }

    private var wordsFile: URL { folder.appending(path: WordLists.file) }

    /// 文件夹里的 MD，先来的在前（两份同一个号时，先有的那份留着号）；词表、隐藏文件不算
    private func urls() throws -> [URL] {
        guard files.fileExists(atPath: folder.path) else { return [] }
        let keys: [URLResourceKey] = [.isRegularFileKey, .creationDateKey]
        return try files.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])
            .filter { $0.pathExtension.lowercased() == "md" && $0.lastPathComponent != WordLists.file }
            .compactMap { url in
                let values = try? url.resourceValues(forKeys: Set(keys))
                return values?.isRegularFile == true ? (url, values?.creationDate ?? .distantPast) : nil
            }
            .sorted { ($0.1, $0.0.lastPathComponent) < ($1.1, $1.0.lastPathComponent) }.map(\.0)
    }

    // MARK: - 自带的

    private func install(_ kept: inout Kept) throws {
        let missing = BuiltInDirections.all.filter { kept.installed[$0.id] != $0.version }
        let words = kept.installed[Self.words] != BuiltInDirections.wordsVersion
        guard !missing.isEmpty || words else { return }
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let present = try urls().compactMap { DirectionFile($0) }
        for direction in missing {
            let old = kept.installed[direction.id]
            kept.installed[direction.id] = direction.version
            if old == nil {
                guard !present.contains(where: { $0.id == direction.id }), var file = DirectionFile(text: direction.text, url: free(direction.name)) else {
                    continue
                }
                file.id = direction.id
                try save(file)
                kept.order.append(direction.id)
            } else if var file = present.first(where: { $0.id == direction.id }), file.version == old,
                let new = DirectionFile(text: direction.text, url: file.url) {
                file.body = new.body
                if file["blanks"] == nil, let blanks = new["blanks"] { file["blanks"] = blanks }
                try save(file)
            }
        }
        // 用户留着的那份「提示词」还照词表里的「提示词用途」挑：有它在，词表不换
        if words, !present.contains(where: { $0.id == OldPromptDirection.id }) {
            let old = kept.installed[Self.words]
            let now = (try? String(contentsOf: wordsFile, encoding: .utf8)).map(KnowledgeTable.digest)
            kept.installed[Self.words] = BuiltInDirections.wordsVersion
            if old == nil ? now == nil : now == old { try write(BuiltInDirections.words, to: wordsFile) }
        }
        try keep(kept)
    }

    // MARK: - 以前自带、现在不带了的

    /// 说明和头上几行是不是还和放进来时一样；heading 是那时头上写着的。没放过的、定过了的、用户已经删掉的是 nil
    func untouched(_ id: String, _ heading: Row) throws -> Bool? {
        guard let version = try kept().installed[id], let file = try file(id) else { return nil }
        let row = file.row
        return file.version == version && heading.allSatisfy { row[$0.key] == $0.value }
    }

    /// 定了：往后不当自带的看，还在的就是用户自己的
    func disown(_ id: String) throws {
        var kept = try self.kept()
        kept.installed[id] = nil
        try keep(kept)
    }

    private func kept() throws -> Kept {
        let json = try database.rows("SELECT value FROM settings WHERE key = ?", [.text(Self.setting)]).first?[0].text
        return json.flatMap { try? JSONDecoder().decode(Kept.self, from: Data($0.utf8)) } ?? Kept()
    }

    private func keep(_ kept: Kept) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try database.execute("INSERT INTO settings (key, value) VALUES (?, ?) ON CONFLICT (key) DO UPDATE SET value = excluded.value",
                             [.text(Self.setting), .text(String(decoding: try encoder.encode(kept), as: UTF8.self))])
    }

    // MARK: - 一回里当一行读写（KnowledgeTurn）

    func row(_ id: String) throws -> Row? {
        if id == Self.words { return try wordLists().row }
        let all = try list()
        guard let index = all.firstIndex(where: { $0.id == id }) else { return nil }
        var row = all[index].row
        row["position"] = .integer(Int64(index))
        return row
    }

    /// 删掉的那份整个文件的字
    func text(of id: String) throws -> String? { try file(id)?.text }

    func create(_ row: Row) throws {
        guard let id = row["id"]?.text else { return }
        let name = row["name"]?.text ?? "新方向"
        if let text = row[Self.whole]?.text, let file = DirectionFile(text: text, url: free(name)) {
            try save(file)
        } else {
            var file = DirectionFile(text: "", url: free(name))!
            file.id = id
            file.apply(row)
            try save(file)
        }
        try move(id, to: row["position"]?.integer.map(Int.init))
    }

    func update(_ id: String, _ values: Row) throws {
        if id == Self.words { return try save(try wordLists().applying(values), to: wordsFile) }
        guard var file = try file(id) else { return }
        let old = file.url
        file.apply(values)
        if let name = values["name"]?.text, !DirectionFile.same(old, name) { file.url = free(name, except: old) }
        try save(file)
        if file.url != old { try discard(old) }
        if let position = values["position"]?.integer { try move(id, to: Int(position)) }
    }

    func remove(_ id: String) throws {
        guard let file = try file(id) else { return }
        try discard(file.url)
        var kept = try self.kept()
        kept.order.removeAll { $0 == id }
        try keep(kept)
    }

    private func move(_ id: String, to position: Int?) throws {
        var kept = try self.kept()
        var order = try list().compactMap(\.id).filter { $0 != id }
        order.insert(id, at: min(position ?? order.count, order.count))
        kept.order = order
        try keep(kept)
    }

    // MARK: - 写文件

    private func save(_ file: DirectionFile) throws { try save(file.text, to: file.url) }

    private func save(_ text: String, to url: URL) throws {
        try remember(url)
        try write(text, to: url)
    }

    private func write(_ text: String, to url: URL) throws {
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url, options: .atomic)
    }

    private func discard(_ url: URL) throws {
        try remember(url)
        try files.removeItem(at: url)
    }

    private func remember(_ url: URL) throws {
        guard touched[url] == nil else { return }
        touched[url] = .some(files.fileExists(atPath: url.path) ? try Data(contentsOf: url) : nil)
    }

    /// 开一回：以前动过的不再记着
    func begin() { touched = [:] }

    /// 这一回没做成（库里已经撤回）：动过的文件放回原样
    func restore() {
        for (url, data) in touched {
            do {
                if let data { try data.write(to: url, options: .atomic) } else if files.fileExists(atPath: url.path) { try files.removeItem(at: url) }
            } catch { AgentLog.write("知识库：这一回没做成，「\(url.lastPathComponent)」没能放回原样：\(error)") }
        }
        touched = [:]
    }

    /// 没人用的文件名：名字 .md，重了加「 2」「 3」
    private func free(_ name: String, except: URL? = nil) -> URL {
        let base = DirectionFile.fileName(name)
        var url = folder.appending(path: base + ".md"), number = 2
        while files.fileExists(atPath: url.path), url != except {
            url = folder.appending(path: "\(base) \(number).md")
            number += 1
        }
        return url
    }
}
