import Foundation

/// 一份拆解方向的 MD：头上几行「栏名: 值」（headings），下面整段是给 AI 的说明。用户能直接打开改：冒号写成中文的也认，
/// 少哪一行照没写算，不认得的行留着不动。「填写项」写着有哪几格，填的字也在头上，一格一行，不写进说明里——说明换成新的，填过的还在。
struct DirectionFile {
    /// 认得的几行和它们在文件里的写法，照这个先后写
    static let headings: [(key: String, title: String)] = [
        ("id", "编号"), ("name", "名称"), ("icon", "图标"), ("when", "适用内容"), ("when_not", "不适用"), ("use", "使用方式"), ("group", "分组依据"),
        ("blanks", "填写项"), ("on", "启用"), ("preset", "默认选中"), ("settles", "沉淀到知识树"),
    ]
    static let uses: [Knowledge.Direction.Use: String] = [.look: "查阅", .copy: "复制", .read: "阅读", .pick: "挑选", .open: "打开"]
    /// 填的那一格在一回里叫 blank.写给谁看
    static let blank = "blank."

    var url: URL
    private var header: [String]
    var body: String

    /// 读不出来是 nil
    init?(_ url: URL) {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        self.init(text: text, url: url)
    }

    init?(text: String, url: URL) {
        let parts = FrontMatter.split(text.replacingOccurrences(of: "\r\n", with: "\n"))
        self.url = url
        header = parts.lines
        body = parts.body.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var text: String { "---\n" + header.joined(separator: "\n") + "\n---\n\n" + body + "\n" }

    // MARK: - 头上的几行

    /// 照 headings 的英文名取一行的值；没有这一行、空着的是 nil
    subscript(_ key: String) -> String? {
        get { line(Self.headings.first { $0.key == key }?.title ?? key) }
        set { set(Self.headings.first { $0.key == key }?.title ?? key, newValue ?? "") }
    }

    private func line(_ title: String) -> String? {
        header.lazy.compactMap(Self.parted).first { $0.title == title }.flatMap { $0.value.isEmpty ? nil : $0.value }
    }

    private mutating func set(_ title: String, _ value: String) {
        let line = title + ": " + value.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        if let index = header.firstIndex(where: { Self.parted($0)?.title == title }) { return header[index] = line }
        // 没有这一行：插在照先后该在它后面的那一行前面
        let titles = Self.headings.map(\.title)
        let later = titles.firstIndex(of: title).map { Set(titles[($0 + 1)...]) } ?? []
        header.insert(line, at: header.firstIndex { Self.parted($0).map { later.contains($0.title) } ?? false } ?? header.endIndex)
    }

    /// 「名称: 知识点」拆开；中文冒号也认
    static func parted(_ line: String) -> (title: String, value: String)? {
        guard let colon = line.firstIndex(where: { $0 == ":" || $0 == "：" }) else { return nil }
        let title = line[..<colon].trimmingCharacters(in: .whitespaces)
        return title.isEmpty ? nil : (title, line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces))
    }

    // MARK: - 认出来的几样

    var id: String? {
        get { self["id"].flatMap { KnowledgeID.isValid($0, .direction) ? $0 : nil } }
        set { self["id"] = newValue }
    }
    var name: String { self["name"] ?? url.deletingPathExtension().lastPathComponent }
    var icon: String { self["icon"] ?? "list" }
    var use: Knowledge.Direction.Use { Self.uses.first { $0.value == self["use"] }?.key ?? .read }
    /// 没写算开着：用户拖一份进来就是想用它
    var on: Bool { self["on"].map(Self.yes) ?? true }
    var preset: Bool { self["preset"].map(Self.yes) ?? false }
    var settles: Bool { self["settles"].map(Self.yes) ?? false }
    /// 拆出来的都长到知识树上、不单独列一页：自带的「知识点」。用户把它的沉淀关了，拆出来的没处看，照旧列
    var onTree: Bool { id == BuiltInDirections.points.id && settles }
    /// 窗口里的叫法：勾上它，内容会长到知识树上。用户改过名字的照他的
    var label: String? { onTree && name == BuiltInDirections.points.name ? "长到知识树" : nil }
    var ref: Knowledge.DirectionRef { .init(id: id ?? "", name: name, icon: icon, onTree: onTree ? true : nil) }
    /// 说明的指纹；头上那几行、词表改了不算改版
    var version: String { String(KnowledgeTable.digest(body).prefix(12)) }

    /// 要用户填的几格，和填了什么
    var blanks: [Knowledge.Direction.Blank] {
        (self["blanks"] ?? "").components(separatedBy: "、").map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { name in !name.isEmpty && !Self.headings.contains { $0.title == name } }
            .map { .init(name: $0, text: line($0)) }
    }

    private static func yes(_ text: String) -> Bool { ["是", "对", "开", "开着", "yes", "true", "1"].contains(text.lowercased()) }

    /// 拼给 AI 的说明：「照词表里的「内容类型」挑一个」换成那张单子，〔写给谁看〕换成用户填的
    func instructions(_ words: WordLists) -> String {
        blanks.reduce(words.filled(into: body)) { $0.replacingOccurrences(of: "〔\($1.name)〕", with: $1.text ?? "还没填") }
    }

    // MARK: - 一回里当一行（KnowledgeTurn）

    var row: KnowledgeTable.Row {
        var row: KnowledgeTable.Row = [
            "id": .text(id ?? ""), "name": .text(name), "icon": .text(icon), "when": .text(self["when"] ?? ""), "use": .text(use.rawValue),
            "when_not": self["when_not"].map(SQLite.Value.text) ?? .null, "group": self["group"].map(SQLite.Value.text) ?? .null,
            "on": .integer(on ? 1 : 0), "preset": .integer(preset ? 1 : 0), "settles": .integer(settles ? 1 : 0), "body": .text(body),
        ]
        for blank in blanks { row[Self.blank + blank.name] = blank.text.map(SQLite.Value.text) ?? .null }
        return row
    }

    mutating func apply(_ values: KnowledgeTable.Row) {
        // 照固定的先后写，新开的文件头上几行才整齐
        for (key, _) in Self.headings {
            guard let value = values[key] else { continue }
            switch key {
            case "use": self["use"] = value.text.flatMap(Knowledge.Direction.Use.init).flatMap { Self.uses[$0] }
            case "on", "preset", "settles": self[key] = value.integer == 1 ? "是" : "否"
            default: self[key] = value.text
            }
        }
        if let text = values["body"]?.text { body = text.trimmingCharacters(in: .whitespacesAndNewlines) }
        for (key, value) in values where key.hasPrefix(Self.blank) { set(String(key.dropFirst(Self.blank.count)), value.text ?? "") }
    }

    // MARK: - 文件名

    /// 名字拿去当文件名：不能用的字换成「-」，太长的截掉
    static func fileName(_ name: String) -> String {
        var base = String(name.map { "/:\\".contains($0) || $0.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) ? "-" : $0 })
        while base.hasPrefix(".") { base.removeFirst() }
        base = String(base.trimmingCharacters(in: .whitespaces).prefix(60))
        while base.utf8.count > 200 { base.removeLast() }
        return base.isEmpty ? "新方向" : base
    }

    /// 这个文件是不是已经叫这个名字（Mac 的磁盘不分大小写）
    static func same(_ url: URL, _ name: String) -> Bool {
        url.deletingPathExtension().lastPathComponent.precomposedStringWithCanonicalMapping.lowercased()
            == fileName(name).precomposedStringWithCanonicalMapping.lowercased()
    }
}

extension DirectionFiles {
    /// 拆出来的都长在知识树上、没有自己那一页的是哪个方向；没有这样的是 nil
    func onTree() throws -> String? { try list().first(where: \.onTree)?.id }
}

/// 词表（「拆解方向/词表.md」）：几张单子，一行一张「内容类型: 清单、教程、其他」。几个方向共用，用户改一处，写着照它挑的都跟着变
struct WordLists {
    static let file = "词表.md"
    /// 一张单子在一回里叫 list.内容类型
    static let list = "list."

    private var lines: [String]

    init(_ text: String?) { lines = (text ?? "").replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") }

    var lists: [Knowledge.Words] {
        lines.filter { !$0.hasPrefix(">") && !$0.hasPrefix("#") }.compactMap(DirectionFile.parted).map { title, value in
            .init(name: title, items: value.components(separatedBy: "、").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
        }
    }

    func filled(into body: String) -> String {
        let named = lists.reduce(body) { $0.replacingOccurrences(of: "照词表里的「\($1.name)」挑一个", with: "挑一个：" + $1.items.joined(separator: "、")) }
        // 单子被用户删了：让 AI 自己起个短的，别留着一句它看不懂的话
        return named.replacingOccurrences(of: #"照词表里的「[^」]*」挑一个"#, with: "起一个短的叫法", options: .regularExpression)
    }

    var row: KnowledgeTable.Row {
        lists.reduce(into: ["id": .text(DirectionFiles.words)]) { $0[Self.list + $1.name] = .text($1.items.joined(separator: "、")) }
    }

    func applying(_ values: KnowledgeTable.Row) -> String {
        var lines = self.lines
        for (key, value) in values.sorted(by: { $0.key < $1.key }) where key.hasPrefix(Self.list) {
            let name = String(key.dropFirst(Self.list.count))
            let line = name + ": " + (value.text ?? "")
            if let index = lines.firstIndex(where: { !$0.hasPrefix(">") && DirectionFile.parted($0)?.title == name }) {
                lines[index] = line
            } else {
                lines.append(line)
            }
        }
        return lines.joined(separator: "\n")
    }
}
