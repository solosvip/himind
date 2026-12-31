import Foundation

/// 一份报告的正文（助手第 06 张）：AI 写的是 MD 里的几样——小标题、段落、一步步、并排的几点、表格，加上单独一行的图「[图 x/12 图3] 说明」。
/// 这里认成一块一块给窗口画、给程序逐句核对，核对完照样写得回去。字里指着哪一条的记号照 AssistantCites。
struct ReportText: Equatable, Sendable {
    /// 摆进来的一张图、一段视频。n 是那条收藏原文里标着的第几张；提示词的效果图不写
    struct Figure: Equatable, Sendable {
        enum Kind: String, Sendable { case image = "图", video = "视频", made = "" }

        let key: String
        var kind: Kind
        var n: Int
        /// 图下面的字
        var text: String

        /// 是哪一张：「x/12 图3」
        var spot: String { kind == .made ? key : "\(key) \(kind.rawValue)\(n)" }

        /// 原文里的这一张是不是它
        func shows(_ medium: ReportRecords.Source.Medium) -> Bool {
            medium.n == n && (medium.kind == .image && kind == .image || medium.kind == .video && kind == .video)
        }
    }

    /// 一步、一点：下面能带着图
    struct Item: Equatable, Sendable {
        var text: String
        var figures: [Figure] = []
    }

    enum Block: Equatable, Sendable {
        case heading(String)
        case text(String)
        case list([Item], ordered: Bool)
        case table(head: [String], rows: [[String]])
        case figures([Figure])
    }

    /// 这一节里写的是没弄清的：没有出处也留着
    static let unsettled = "没弄清的"

    var blocks: [Block]

    init(blocks: [Block]) { self.blocks = blocks }

    init(_ text: String) {
        var blocks: [Block] = []
        for part in Self.parts(of: text) { Self.add(part, to: &blocks) }
        self.blocks = blocks
    }

    /// 模型写的。whole 是写完了：没写完的，最后那一段、那一步、那一行不算。题目另外写着，正文前面又写了一遍的不要
    static func drafted(_ text: String, whole: Bool) -> ReportText {
        var blocks = ReportText(text).blocks
        if !whole, let last = blocks.popLast() {
            switch last {
            case .list(let items, let ordered) where items.count > 1: blocks.append(.list(items.dropLast(), ordered: ordered))
            case .table(let head, let rows) where rows.count > 1: blocks.append(.table(head: head, rows: rows.dropLast()))
            default: break
            }
        }
        if case .heading = blocks.first { blocks.removeFirst() }
        return .init(blocks: blocks)
    }

    // MARK: - 认

    private enum Line { case line(String), row([String]), blank }

    private static func parts(of text: String) -> [Line] {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines).replacing(/^```[a-z]*\n|\n```$/, with: "")
        return text.components(separatedBy: .newlines).map { line in
            let line = line.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { return .blank }
            return line.hasPrefix("|") ? .row(cells(line)) : .line(line)
        }
    }

    /// 一行表格的几格。原话里也有竖线：记号里面的不算分格
    private static func cells(_ line: String) -> [String] {
        var cells: [String] = [], cell = "", depth = 0, last: Character?
        for letter in line.dropFirst() {
            if letter == "[", last == "[" { depth += 1 } else if letter == "]", last == "]", depth > 0 { depth -= 1 }
            if letter == "|", depth == 0, last != "\\" {
                cells.append(cell)
                cell = ""
            } else {
                cell.append(letter)
            }
            last = letter
        }
        if !cell.allSatisfy(\.isWhitespace) { cells.append(cell) }
        return cells.map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func add(_ part: Line, to blocks: inout [Block]) {
        switch part {
        case .blank: return
        case .row(let cells):
            guard case .table(let head, let rows) = blocks.last else { return blocks.append(.table(head: cells, rows: [])) }
            // 表头底下那一行横线
            if rows.isEmpty, cells.allSatisfy({ !$0.isEmpty && $0.allSatisfy { "-: ".contains($0) } }) { return }
            let missing = max(head.count - cells.count, 0)
            blocks[blocks.count - 1] = .table(head: head, rows: rows + [Array((cells + Array(repeating: "", count: missing)).prefix(head.count))])
        case .line(let line):
            if let figure = figure(line) { return place(figure, in: &blocks) }
            if let match = line.wholeMatch(of: /#{1,6}\s+(.+)/) { return blocks.append(.heading(AssistantCites.bare(bare(match.output.1)))) }
            if let (text, ordered) = point(line) {
                if case .list(let items, ordered) = blocks.last { blocks[blocks.count - 1] = .list(items + [Item(text: text)], ordered: ordered) } else {
                    blocks.append(.list([Item(text: text)], ordered: ordered))
                }
                return
            }
            blocks.append(.text(line))
        }
    }

    /// 「1. 」「- 」开头的一步、一点；「3.5 倍」不是第 3 步，「1. 15 世纪」是第 1 步，「**粗体**」不是一点
    private static func point(_ line: String) -> (String, ordered: Bool)? {
        if let match = line.wholeMatch(of: /[0-9]{1,2}(?:[.、)）]\s+|[.、)）](?=[^0-9\s]))(.+)/) { return (String(match.output.1), true) }
        return line.wholeMatch(of: /[-*•]\s+(.+)/).map { (String($0.output.1), false) }
    }

    /// 紧跟在一步后面的图归那一步；连着的几张并排
    private static func place(_ figure: Figure, in blocks: inout [Block]) {
        switch blocks.last {
        case .list(var items, let ordered):
            items[items.count - 1].figures.append(figure)
            blocks[blocks.count - 1] = .list(items, ordered: ordered)
        case .figures(let figures): blocks[blocks.count - 1] = .figures(figures + [figure])
        default: blocks.append(.figures([figure]))
        }
    }

    /// 摆录像的，有的模型写成「[视频 x/12 视频1]」
    private static func figure(_ line: String) -> Figure? {
        guard let match = line.wholeMatch(of: /[-*•]?\s*\[(?:图|视频)\s+([a-z0-9]+(?:\/[^\s\]]+)?)(?:\s+(图|视频)\s*([0-9]{1,3}))?\]\s*(.*)/) else { return nil }
        let kind = match.output.2.flatMap { Figure.Kind(rawValue: String($0)) } ?? .made
        return Figure(key: String(match.output.1), kind: kind, n: match.output.3.flatMap { Int($0) } ?? 0, text: String(match.output.4))
    }

    private static func bare(_ text: Substring) -> String { text.replacing("**", with: "").trimmingCharacters(in: .whitespaces) }

    // MARK: - 写回去

    var markdown: String {
        blocks.map { block in
            switch block {
            case .heading(let text): "## \(text)"
            case .text(let text): text
            case .list(let items, let ordered):
                items.enumerated().map { index, item in
                    ([(ordered ? "\(index + 1). " : "- ") + item.text] + item.figures.map(Self.line)).joined(separator: "\n")
                }.joined(separator: "\n")
            case .table(let head, let rows):
                ([head, head.map { _ in "---" }] + rows).map { "| " + $0.joined(separator: " | ") + " |" }.joined(separator: "\n")
            case .figures(let figures): figures.map(Self.line).joined(separator: "\n")
            }
        }.joined(separator: "\n\n")
    }

    private static func line(_ figure: Figure) -> String {
        ("[图 \(figure.spot)] " + figure.text).trimmingCharacters(in: .whitespaces)
    }

    // MARK: - 哪几条

    /// 一段字在哪儿：第几块、是什么、在不在「没弄清的」那一节里
    struct Place: Equatable, Sendable {
        enum Kind: Sendable { case heading, text, item, cell, caption }

        let block: Int, kind: Kind
        var unsettled = false
    }

    /// 每一段字照先后走一遍，换成 change 回的。一样的正文走几遍，先后都一样
    mutating func rewrite(_ change: (String, Place) -> String) {
        var unsettled = false
        for index in blocks.indices {
            func new(_ text: String, _ kind: Place.Kind) -> String { change(text, .init(block: index, kind: kind, unsettled: unsettled)) }
            func captioned(_ figures: [Figure]) -> [Figure] {
                figures.map { one in
                    var one = one
                    one.text = new(one.text, .caption)
                    return one
                }
            }
            switch blocks[index] {
            case .heading(let text):
                unsettled = text.contains(Self.unsettled)
                blocks[index] = .heading(new(text, .heading))
            case .text(let text): blocks[index] = .text(new(text, .text))
            case .list(let items, let ordered):
                blocks[index] = .list(items.map { .init(text: new($0.text, .item), figures: captioned($0.figures)) }, ordered: ordered)
            case .table(let head, let rows):
                blocks[index] = .table(head: head.map { new($0, .cell) }, rows: rows.map { $0.map { new($0, .cell) } })
            case .figures(let figures): blocks[index] = .figures(captioned(figures))
            }
        }
    }

    /// 只留这几张图，别的去掉
    func keeping(_ good: (Figure) -> Bool) -> ReportText {
        .init(blocks: blocks.compactMap { block in
            switch block {
            case .list(let items, let ordered): .list(items.map { .init(text: $0.text, figures: $0.figures.filter(good)) }, ordered: ordered)
            case .figures(let figures): figures.contains(where: good) ? .figures(figures.filter(good)) : nil
            default: block
            }
        })
    }

    /// 一块里的字
    static func texts(in block: Block) -> [String] {
        switch block {
        case .heading(let text), .text(let text): [text]
        case .list(let items, _): items.flatMap { [$0.text] + $0.figures.map(\.text) }
        case .table(let head, let rows): head + rows.flatMap(\.self)
        case .figures(let figures): figures.map(\.text)
        }
    }

    static func figures(in block: Block) -> [Figure] {
        switch block {
        case .list(let items, _): items.flatMap(\.figures)
        case .figures(let figures): figures
        default: []
        }
    }

    var figures: [Figure] { blocks.flatMap(Self.figures) }

    /// 开头那段答，去掉记号；一上来不是一段话的是 nil
    var lead: String? {
        guard case .text(let text) = blocks.first else { return nil }
        return AssistantCites.bare(text).replacing("**", with: "")
    }

    /// 说到的、摆了图的是哪几条，照先后
    var keys: [String] {
        var had: Set<String> = []
        return blocks.flatMap { block in Self.texts(in: block).flatMap { AssistantCites.all(in: $0).map(\.key) } + Self.figures(in: block).map(\.key) }
            .filter { had.insert($0).inserted }
    }
}
