import Foundation

/// 它交来的一页（知识库第 42 张）：「# 」是题目，底下一句话说到底怎么做，「## 」一节，一行一件事。行末 [1] 是哪几条收藏说的，[补] 是它自己补的；
/// 代码框里是能原样拿来用的。改一页旧的，只有动了的几行
struct KeepPage: Equatable, Sendable {
    struct Row: Equatable, Sendable {
        /// 行首的小名字
        var label = ""
        var text: String
        /// 行末写着哪几号
        var cites: [Int] = []
        /// 表里的一行：一格一格
        var cells: [String] = []
        /// 写着「小名字：删」
        var isGone: Bool { cells.isEmpty && ["删", "删除", "删掉", "删去"].contains(text) }
    }

    struct Section: Equatable, Sendable {
        var name: String
        var rows: [Row] = []
        /// 有表的：表头
        var head: [String] = []
    }

    /// 能原样拿来用的一份
    struct Handy: Equatable, Sendable {
        var title: String
        var note: String
        var text: String
    }

    var title = ""
    var line = ""
    var sections: [Section] = []
    var handy: [Handy] = []

    private static let longestTitle = 14

    var isEmpty: Bool { sections.allSatisfy(\.rows.isEmpty) && handy.isEmpty }

    // MARK: - 认

    private enum Piece {
        case row(Row, isListed: Bool)
        case code(String)
    }

    init(title: String = "", line: String = "", sections: [Section] = [], handy: [Handy] = []) {
        (self.title, self.line, self.sections, self.handy) = (title, line, sections, handy)
    }

    init(reading text: String) {
        var parts: [(name: String, pieces: [Piece], head: [String])] = [("", [], [])], fence: String?, code: [String] = [], above: [String] = []
        for raw in text.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces), last = parts.count - 1
            if let open = fence {
                if line == open {
                    parts[last].pieces.append(.code(code.joined(separator: "\n")))
                    (fence, code) = (nil, [])
                } else {
                    code.append(raw)
                }
                continue
            }
            if line.hasPrefix("```") {
                fence = String(line.prefix { $0 == "`" })
            } else if let found = line.wholeMatch(of: /(#+)\s*(.+)/) {
                let name = String(found.output.2)
                if found.output.1.count == 1, title.isEmpty, parts.count == 1 { title = Self.bare(Self.marks(name).text) } else { parts.append((name, [], [])) }
            } else if line.hasPrefix("|") {
                Self.read(row: line, above.last, into: &parts[last])
                above = line.contains(/[^|\-:\s]/) ? [line] : []
            } else if !line.isEmpty, !line.contains(/^[-*_]{3,}$/) {
                let listed = line.prefixMatch(of: /(?:[-*•]|[0-9]+[.、)])\s+/)
                parts[last].pieces.append(.row(Self.row(String(line[(listed?.range.upperBound ?? line.startIndex)...])), isListed: listed != nil))
            }
        }
        // 忘了收尾的代码框照样算
        if fence != nil, !code.isEmpty { parts[parts.count - 1].pieces.append(.code(code.joined(separator: "\n"))) }
        line = parts[0].pieces.compactMap { if case .row(let row, _) = $0 { row.whole } else { nil } }.joined()
        // 题目里带着一句话的：拆开，题目只留前半截
        if title.count > Self.longestTitle || line.isEmpty, let cut = title.firstIndex(of: "："), cut > title.startIndex {
            (title, line) = (String(title[..<cut]), line.orNil ?? String(title[title.index(after: cut)...]))
        }
        line = KnowledgeWording.ended(line.replacing(/^一句话[：:]\s*/, with: ""))
        for part in parts.dropFirst() { add(part.name, part.pieces, part.head) }
    }

    /// 一节：代码框放进「拿去用」，别的一行一件事
    private mutating func add(_ name: String, _ pieces: [Piece], _ head: [String]) {
        let name = Self.bare(Self.marks(name).text.replacing(/[（(][^（()）]*[)）]\s*$/, with: ""))
        let rows = pieces.compactMap { if case .row(let row, _) = $0 { row } else { nil } }
        guard !["出处", "来源", "参考", "参考来源"].contains(name) else { return }
        let codes = pieces.compactMap { if case .code(let text) = $0, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { text } else { nil } }
        // 整节就是一份拿去用的：那一两行是它的说明
        if !codes.isEmpty, rows.count <= 2, rows.allSatisfy(\.cells.isEmpty) {
            handy.append(.init(title: name, note: rows.map(\.told).joined(separator: "；"), text: codes.joined(separator: "\n\n")))
            return
        }
        var kept: [Row] = [], above: (row: Row, isListed: Bool)?, isOpen = false
        for piece in pieces {
            switch piece {
            case .row(let row, let isListed):
                kept.append(row)
                (above, isOpen) = ((row, isListed), false)
            case .code(let text):
                if isOpen { handy[handy.count - 1].text += "\n\n" + text } else {
                    let note = above.map { $0.isListed ? "" : $0.row.told } ?? ""
                    // 引着这一框的那句话是它的说明，不是一件事
                    if !note.isEmpty { kept.removeLast() }
                    let title = above.map { $0.isListed ? $0.row.label : Self.clause($0.row.whole) }?.orNil ?? name
                    handy.append(.init(title: title, note: note, text: text))
                }
                isOpen = true
            }
        }
        guard !kept.isEmpty else { return }
        let taken = name.isEmpty || KnowledgePage.sections.contains(name) || name == KnowledgePage.old || name == KnowledgePage.handy
        let home = taken ? StudyDraft.basics : name
        if let at = sections.firstIndex(where: { $0.name == home }) {
            sections[at].rows += kept
            if sections[at].head.isEmpty { sections[at].head = head }
        } else {
            sections.append(.init(name: home, rows: kept, head: head))
        }
    }

    /// 表里的一行分成几格：头尾那两根线去掉，空着的格子留着
    static func cells(_ line: String) -> [String] {
        var line = line.trimmingCharacters(in: .whitespaces)[...]
        if line.hasPrefix("|") { line = line.dropFirst() }
        if line.hasSuffix("|") { line = line.dropLast() }
        return line.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func read(row line: String, _ above: String?, into part: inout (name: String, pieces: [Piece], head: [String])) {
        // 表头下面那条线：上一行是表头
        guard line.contains(/[^|\-:\s]/) else {
            guard let above, part.head.isEmpty else { return }
            part.head = cells(above).map { marks($0).text }
            // 专门写出处的那一格不算一格
            if part.head.count > 1, let last = part.head.last, ["", "出处", "来源"].contains(last) { part.head.removeLast() }
            part.pieces.removeLast()
            return
        }
        var read = cells(line).map(marks)
        // 出处写在表外面的那一格不算一格
        if let last = read.last, last.text.isEmpty, !last.cites.isEmpty, read.count > 1, part.head.isEmpty || read.count > part.head.count {
            read.removeLast()
            read[read.count - 1].cites += last.cites
        }
        let cells = read.map(\.text)
        part.pieces.append(.row(.init(label: cells.first ?? "", text: cells.filter { !$0.isEmpty }.joined(separator: "，"),
                                      cites: read.flatMap(\.cites).reduce(into: []) { if !$0.contains($1) { $0.append($1) } }, cells: cells), isListed: true))
    }

    /// 「小名字：一句话[1][2]」，小名字前后有没有加粗都认
    private static func row(_ line: String) -> Row {
        let read = marks(line), plain = read.text.replacing("**", with: "")
        func made(_ label: some StringProtocol, _ text: some StringProtocol) -> Row {
            .init(label: bare(String(label)), text: KnowledgeWording.ended(curled(String(text))), cites: read.cites)
        }
        guard let found = plain.prefixMatch(of: /([^：:，。；！？]{1,16})(?:：|:(?=\s|\p{Han}))\s*(?=\S)/) else { return made("", plain) }
        return made(found.output.1, plain[found.range.upperBound...])
    }

    /// 行末的号和字分开。[补] 不是哪一条说的，去掉就好：没有号的就是它自己补的
    static func marks(_ text: String) -> (text: String, cites: [Int]) {
        let mark = /\s*\[\^?\s*((?:[0-9]+|补)(?:\s*[,，、]\s*(?:[0-9]+|补))*)\s*\]/
        var cites: [Int] = []
        for found in text.matches(of: mark) {
            for one in found.output.1.matches(of: /[0-9]+/) { if let n = Int(one.output), !cites.contains(n) { cites.append(n) } }
        }
        return (text.replacing(mark, with: "").trimmingCharacters(in: .whitespaces), cites)
    }

    /// 直引号换成弯的，和别的字一个样
    private static func curled(_ text: String) -> String {
        guard ChineseText.hasHan(text), text.count(where: { $0 == "\"" }).isMultiple(of: 2) else { return text }
        var isOpen = false
        return String(text.map { one in
            guard one == "\"" else { return one }
            isOpen.toggle()
            return isOpen ? "“" : "”"
        })
    }

    private static func clause(_ text: String) -> String { String(text.prefix { !"，。；：！？,;:".contains($0) }.prefix(20)) }
    private static func bare(_ text: String) -> String {
        text.replacing("**", with: "").trimmingCharacters(in: CharacterSet(charactersIn: "「」《》\"。，；： "))
    }
}

extension KeepPage.Row {
    var whole: String { label.isEmpty || !cells.isEmpty ? text : "\(label)：\(text)" }
    /// 当说明用：「用法：原文照抄」只要后面那半句
    fileprivate var told: String { ["用法", "说明", "怎么用"].contains(label) ? text : whole }
}
