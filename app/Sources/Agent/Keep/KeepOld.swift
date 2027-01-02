import Foundation

/// 他的知识体系里已经有的一页（知识库第 42 张）：给它看的样子，和每一行在库里是哪一句
struct KeepOld: Sendable {
    /// 一节里的一截：一行，或者一整段（表、他自己写的、以前写成段落的），段落里的 [^s…] 是哪一句
    enum Piece: Sendable { case row(Row), text(String) }

    struct Row: Equatable, Sendable {
        let claim: String
        /// 在哪一节、小名字、右边那句话
        let section: String, label: String, text: String
        /// 引着哪几条收藏
        let keys: [String]
        /// 在表里的那一行
        var isCell = false
    }

    /// 能原样拿来用的一份
    struct Handy: Equatable, Sendable {
        let id: String
        var handy: KeepPage.Handy
        /// 他自己改过的不动
        let isHis: Bool
    }

    let id: String, name: String, line: String
    var rows: [Row] = []
    var handy: [Handy] = []
    /// 一节一节，照先后
    var sections: [(name: String, pieces: [Piece])] = []

    var keys: [String] { rows.flatMap(\.keys) }

    /// 一行后面标着是哪几条说的，没有的是补的
    static func marks(_ keys: [String], _ numbers: KeepNumbers) -> String { keys.isEmpty ? "[补]" : keys.map(numbers.mark).joined() }

    func told(_ numbers: KeepNumbers) -> String {
        let keys = Dictionary(rows.map { ($0.claim, $0.keys) }, uniquingKeysWith: { a, _ in a })
        func told(_ piece: Piece) -> String {
            switch piece {
            case .row(let row): "- " + (row.label.isEmpty ? "" : "\(row.label)：") + row.text + Self.marks(row.keys, numbers)
            case .text(let text): text.replacing(/\[\^([^\]\s]+)\]/) { Self.marks(keys[String($0.output.1)] ?? [], numbers) }
            }
        }
        return (["# \(name)", line] + sections.map { "## \($0.name)\n" + $0.pieces.map(told).joined(separator: "\n") } + handy.map { one in
            "## \(one.handy.title)\n" + [one.handy.note, "```\n\(one.handy.text)\n```"].filter { !$0.isEmpty }.joined(separator: "\n\n")
        }).filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    /// 比名字、比一句话用的：标点、空格、大小写不算
    static func bare(_ text: String) -> String { text.filter { $0.isLetter || $0.isNumber }.lowercased() }

    /// 交来的是不是这一页：题目一样、一个是另一个的一截，或者写着的小名字多半是这一页上的
    func isSame(as page: KeepPage) -> Bool {
        let title = Self.bare(page.title), name = Self.bare(name)
        if title.isEmpty || title == name || title.count > 1 && name.count > 1 && (title.contains(name) || name.contains(title)) { return true }
        let here = Set(rows.map { Self.bare($0.label) }.filter { !$0.isEmpty })
        let wrote = page.sections.flatMap(\.rows).map { Self.bare($0.label) }.filter { !$0.isEmpty }
        return !wrote.isEmpty && wrote.count(where: here.contains) * 2 > wrote.count
    }

    /// 前面又带上了小名字的，去掉
    static func unnamed(_ text: String, _ label: String) -> String {
        guard !label.isEmpty, text.hasPrefix(label), let mark = text.dropFirst(label.count).first, "：:".contains(mark) else { return text }
        return text.dropFirst(label.count + 1).trimmingCharacters(in: .whitespaces)
    }

    /// 这一行说的是页上哪一行：同一节里叫同一个名字的，没有再看别的节里唯一的那个
    func row(like one: KeepPage.Row, in section: String, besides taken: Set<String>) -> Row? {
        let name = Self.bare(one.label), text = Self.bare(one.text), left = rows.filter { !taken.contains($0.claim) }
        if name.isEmpty { return left.first { Self.bare($0.text) == text } }
        let named = left.filter { Self.bare($0.label) == name }, here = named.filter { Self.bare($0.section) == Self.bare(section) }
        return here.first { Self.bare($0.text) == text } ?? here.first ?? (named.count == 1 ? named[0] : nil)
    }
}

extension KeepOld {
    /// his 是他自己改过的几段
    init(_ page: Knowledge.Topic, his: Set<String>) {
        self.init(id: page.id, name: page.name, line: page.line ?? "")
        func keys(_ one: Knowledge.Claim) -> [String] {
            one.supports.filter { $0.removed != true && $0.was != true }.reduce(into: []) { if !$0.contains($1.item) { $0.append($1.item) } }
        }
        for facet in page.facets {
            let texts = page.paragraphs.filter { $0.facet == facet.id }.map(\.text), claims = page.claims.filter { $0.facet == facet.id }
            var pieces: [Piece] = [], told: Set<String> = []
            for text in texts {
                for line in text.components(separatedBy: "\n") {
                    let cells = line.hasPrefix("|") ? KeepPage.cells(line.replacing(/\[\^[^\]]+\]/, with: "")) : []
                    for one in claims where line.contains("[^\(one.id)]") && told.insert(one.id).inserted {
                        rows.append(.init(claim: one.id, section: facet.name, label: cells.first ?? "", text: one.short ?? one.text, keys: keys(one),
                                          isCell: !cells.isEmpty))
                    }
                }
                pieces.append(.text(text))
            }
            for one in claims where !told.contains(one.id) {
                // 他改过字的没有短句，整句前面带着小名字
                let label = one.label ?? "", isLed = !label.isEmpty && one.text.hasPrefix(label + "：")
                let text = one.short ?? (isLed ? String(one.text.dropFirst(label.count + 1)) : one.text)
                let row = Row(claim: one.id, section: facet.name, label: label, text: text, keys: keys(one))
                rows.append(row)
                pieces.append(.row(row))
            }
            if !pieces.isEmpty { sections.append((facet.name, pieces)) }
        }
        let own = page.paragraphs.filter { $0.facet == nil }.map { Piece.text($0.text) }
        if !own.isEmpty { sections.append(("他自己写的，留着不动", own)) }
        handy = (page.uses ?? []).filter { $0.direction.id == KnowledgePage.handy }.flatMap(\.rows).compactMap { one in
            (one.take?.text).map { .init(id: one.id, handy: .init(title: one.title, note: one.summary, text: $0), isHis: his.contains(one.id)) }
        }
    }
}
