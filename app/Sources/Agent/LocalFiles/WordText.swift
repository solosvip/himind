import Foundation

/// docx 的正文写成标准 Markdown（docs/adr/0011）。
/// - 标题照样式名、大纲级别（正文一级标题写成 ##，# 留给文件名）；列表套着的缩进；表格合并的格子补空位；
/// - 加粗、斜体、删除线、链接留着；图写成占位；文字框的字跟在那一段后面；脚注尾注列在最后；
/// - 改动记录里删掉的、挪走的，隐藏的字，目录页那几行不要。
struct WordText {
    static let picture = "［图］"
    static let chart = "［图表］"

    static func isLink(_ url: String) -> Bool {
        ["http://", "https://", "mailto:"].contains { url.lowercased().hasPrefix($0) }
    }

    static func markdown(_ package: WordPackage) throws -> String {
        var writer = WordText(package: package, links: package.links, numbering: package.numbering)
        let blocks = writer.blocks(in: package.body)
        var out = join(blocks)
        // 脚注里再引脚注的不跟：自己引自己的会没完没了
        writer.listsNotes = false
        var notes: [String] = []
        for (index, note) in writer.notes.enumerated() {
            writer.links = note.part.links
            let text = writer.paragraphs(in: note.element).map { writer.inline($0) }.filter { !$0.isEmpty }.joined(separator: " ")
            notes.append("〔\(index + 1)〕" + text)
        }
        if !notes.isEmpty { out += "\n\n---\n\n" + notes.joined(separator: "\n\n") }
        return out
    }

    private enum Block {
        case text(String)
        case item(marker: String, level: Int, text: String)
    }

    /// 域代码（老写法的链接这些）：开头到分隔是指令，分隔到结束是看得见的字
    private struct Field {
        var instruction = ""
        var shown = false
        var link: String?
    }

    private struct Paragraph {
        var spans: [WordSpan] = []
        /// 这一段里挂着的文字框
        var boxes: [WordNode] = []
        var style: String?
        var heading: Int?
    }

    private let package: WordPackage
    private var links: [String: String]
    private var numbering: WordNumbering
    private var fields: [Field] = []
    private var notes: [(element: WordNode, part: WordPackage.Part)] = []
    /// 哪一条脚注排第几（同一条引几回也只列一回）
    private var numbers: [String: Int] = [:]
    private var listsNotes = true

    private init(package: WordPackage, links: [String: String], numbering: WordNumbering) {
        self.package = package
        self.links = links
        self.numbering = numbering
    }

    // MARK: - 一块一块

    private mutating func blocks(in container: WordNode) -> [Block] {
        var blocks: [Block] = []
        for element in Self.contents(of: container) {
            switch element.tag {
            case "p": blocks += paragraph(element)
            case "tbl": blocks += table(element)
            default: break
            }
        }
        return blocks
    }

    /// 一层里的段和表格：内容控件这些外壳拆开，删掉的、挪走的不要
    private static func contents(of container: WordNode) -> [WordNode] {
        container.children.flatMap { element -> [WordNode] in
            switch element.tag {
            case "p", "tbl", "tr", "tc": [element]
            case "sdt": element.first("sdtContent").map(contents) ?? []
            case "ins", "moveTo", "customXml", "smartTag": contents(of: element)
            case "AlternateContent": (element.first("Choice") ?? element.first("Fallback")).map(contents) ?? []
            default: []
            }
        }
    }

    private func paragraphs(in container: WordNode) -> [WordNode] {
        Self.contents(of: container).flatMap { $0.tag == "p" ? [$0] : paragraphs(in: $0) }
    }

    private mutating func paragraph(_ element: WordNode) -> [Block] {
        let paragraph = read(element)
        var blocks: [Block] = []
        if !package.styles.isContents(paragraph.style) {
            let numbered = marker(element, style: paragraph.style)
            var text = WordSpan.markdown(paragraph.spans)
            // 只放了一张图的标题段不当标题
            if let level = paragraph.heading, text != Self.picture, text != Self.chart {
                text = text.replacingOccurrences(of: "\n", with: " ")
                // 末尾的 # 会被当成标题的收尾记号吃掉
                if text.hasSuffix(" #") { text = String(text.dropLast()) + "\\#" }
                if !text.isEmpty {
                    let label = numbered.map { Self.label($0.marker) } ?? ""
                    blocks.append(.text(String(repeating: "#", count: min(max(level, 1), 5) + 1) + " " + Self.labeled(label, text)))
                }
            } else if !text.isEmpty {
                switch numbered?.marker {
                case .bullet?: blocks.append(.item(marker: "- ", level: numbered!.level, text: Self.safe(text)))
                case .ordered(let number)?: blocks.append(.item(marker: "\(number). ", level: numbered!.level, text: Self.safe(text)))
                case .text(let label)?: blocks.append(.text(Self.safe(Self.labeled(LocalMarkdown.escaped(label), text))))
                case nil: blocks.append(.text(Self.safe(text)))
                }
            }
        }
        for box in paragraph.boxes { blocks += self.blocks(in: box) }
        return blocks
    }

    private static func label(_ marker: WordNumbering.Marker) -> String {
        switch marker {
        case .bullet: ""
        case .ordered(let number): "\(number)."
        case .text(let text): LocalMarkdown.escaped(text)
        }
    }

    private static func labeled(_ label: String, _ text: String) -> String {
        guard let last = label.last else { return text }
        return label + ("、）．。".contains(last) ? "" : " ") + text
    }

    /// 这一段挂的编号：段上写的优先，其次样式里带的
    private mutating func marker(_ element: WordNode, style: String?) -> (marker: WordNumbering.Marker, level: Int)? {
        let written = element.first("pPr")?.first("numPr")
        let styled = package.styles.numbering(style)
        guard let id = written?.val("numId") ?? styled.id, id != "0" else { return nil }
        // Word 只有九级（0～8）：写得再大、写成负的都收进来
        let level = min(max(written?.val("ilvl").flatMap { Int($0) } ?? styled.level ?? numbering.level(of: style, in: id), 0), 8)
        return numbering.next(id, level: level).map { ($0, level) }
    }

    /// 同一串列表挨着写、照级别缩进；别的块之间空一行
    private static func join(_ blocks: [Block]) -> String {
        var out = ""
        var open: [(level: Int, width: Int)] = []
        for block in blocks {
            switch block {
            case .text(let text):
                if !out.isEmpty { out += "\n\n" }
                out += text
                open = []
            case .item(let marker, let level, let text):
                if !out.isEmpty { out += open.isEmpty ? "\n\n" : "\n" }
                while let last = open.last, last.level >= level { open.removeLast() }
                let indent = String(repeating: " ", count: open.reduce(0) { $0 + $1.width })
                open.append((level, marker.count))
                let rest = "\n" + indent + String(repeating: " ", count: marker.count)
                out += indent + marker + text.replacingOccurrences(of: "\n", with: rest)
            }
        }
        return out
    }

    private static func safe(_ text: String) -> String {
        text.split(separator: "\n").map { HTMLToMarkdown.safeStart(String($0)) }.joined(separator: "\n")
    }

    // MARK: - 表格

    private mutating func table(_ element: WordNode) -> [Block] {
        // 先只摆格子、数列数，不读字：读字会往前数编号、记脚注，决定怎么写以后每个格子只读一遍。nil 是空位（合并、跨列、缺的）
        var rows: [[WordNode?]] = []
        var cells: [WordNode] = []
        var columns = 0
        for row in Self.contents(of: element) where row.tag == "tr" && row.first("trPr")?.first("del") == nil {
            func skipped(_ kind: String) -> Int { min(max(row.first("trPr")?.val(kind).flatMap { Int($0) } ?? 0, 0), 63) }
            var line: [WordNode?] = Array(repeating: nil, count: skipped("gridBefore"))
            for cell in Self.contents(of: row) where cell.tag == "tc" {
                cells.append(cell)
                let properties = cell.first("tcPr")
                let merged = properties?.first("vMerge").map { $0.attr("val") != "restart" } ?? false
                line.append(merged ? nil : cell)
                // Word 最多 63 列：写得再大、写成负的也不照着开
                let span = min(max(properties?.val("gridSpan").flatMap { Int($0) } ?? 1, 1), 63)
                line += Array(repeating: nil, count: span - 1)
            }
            line += Array(repeating: nil, count: skipped("gridAfter"))
            columns = max(columns, line.count)
            if !line.isEmpty { rows.append(line) }
        }
        // 只有一列的是拿表格排版：格子里的照正文写
        guard columns > 1 else { return cells.flatMap { blocks(in: $0) } }
        var lines: [String] = []
        for (index, row) in rows.enumerated() {
            let texts = row.map { cell in cell.map { cellText($0) } ?? "" }
            lines.append("| " + (texts + Array(repeating: "", count: columns - row.count)).joined(separator: " | ") + " |")
            if index == 0 { lines.append("|" + String(repeating: " --- |", count: columns)) }
        }
        return lines.isEmpty ? [] : [.text(lines.joined(separator: "\n"))]
    }

    /// 一个格子写成一行：里面分的段、换的行都并成空格，竖线转义
    private mutating func cellText(_ cell: WordNode) -> String {
        var pieces: [String] = []
        for element in paragraphs(in: cell) {
            let paragraph = read(element)
            let numbered = marker(element, style: paragraph.style)
            var text = WordSpan.markdown(paragraph.spans)
            if let numbered, !text.isEmpty { text = Self.labeled(numbered.marker == .bullet ? "•" : Self.label(numbered.marker), text) }
            pieces.append(text)
            for box in paragraph.boxes { pieces += paragraphs(in: box).map { inline($0) } }
        }
        return pieces.filter { !$0.isEmpty }.joined(separator: " ").replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "|", with: "\\|")
    }

    private mutating func inline(_ element: WordNode) -> String {
        let paragraph = read(element)
        return WordSpan.markdown(paragraph.spans).replacingOccurrences(of: "\n", with: " ")
    }

    // MARK: - 一段里的字

    private mutating func read(_ element: WordNode) -> Paragraph {
        let properties = element.first("pPr")
        var paragraph = Paragraph()
        paragraph.style = properties?.val("pStyle")
        paragraph.heading = package.styles.heading(paragraph.style, outline: properties?.val("outlineLvl"))
        walk(element, link: nil, into: &paragraph)
        return paragraph
    }

    private mutating func walk(_ element: WordNode, link: String?, into paragraph: inout Paragraph) {
        for child in element.children {
            let tag = child.tag
            switch tag {
            case "r": run(child, link: link, into: &paragraph)
            case "hyperlink": walk(child, link: child.attr("id").flatMap { links[$0] } ?? link, into: &paragraph)
            case "fldSimple": walk(child, link: Self.hyperlink(child.attr("instr") ?? "") ?? link, into: &paragraph)
            case "AlternateContent":
                if let chosen = child.first("Choice") ?? child.first("Fallback") { walk(chosen, link: link, into: &paragraph) }
            case "del", "moveFrom", "rt": break
            // 插进来的、内容控件、公式这些外壳：往里走；各种属性（…Pr）不看
            default: if !tag.hasSuffix("Pr") { walk(child, link: link, into: &paragraph) }
            }
        }
    }

    private mutating func run(_ run: WordNode, link: String?, into paragraph: inout Paragraph) {
        let properties = run.first("rPr")
        let style = properties?.val("rStyle")
        func on(_ kind: String, fromParagraph: Bool = true) -> Bool {
            properties?.toggle(kind) ?? package.styles.toggle(style, kind)
                ?? (fromParagraph ? package.styles.toggle(paragraph.style, kind) : nil) ?? false
        }
        var span = WordSpan(text: "")
        // 标题本来就是粗的，不另外加
        span.bold = paragraph.heading == nil && on("b")
        span.italic = on("i", fromParagraph: paragraph.heading == nil)
        span.strike = on("strike") || on("dstrike")
        read(run.children, hidden: on("vanish"), span: span, link: link, into: &paragraph)
    }

    private mutating func read(_ elements: [WordNode], hidden: Bool, span: WordSpan, link: String?, into paragraph: inout Paragraph) {
        func add(_ text: String) {
            guard !hidden, !text.isEmpty else { return }
            var piece = span
            piece.text = text
            piece.link = link ?? fields.last { $0.shown && $0.link != nil }?.link
            paragraph.spans.append(piece)
        }
        for child in elements {
            switch child.tag {
            case "t": add(child.text.replacingOccurrences(of: "\n", with: " "))
            case "tab", "ptab": add(" ")
            case "br": if !["page", "column"].contains(child.attr("type") ?? "") { add("\n") }
            case "cr": add("\n")
            case "noBreakHyphen": add("-")
            case "drawing", "pict", "object":
                let found = Self.inside(child)
                if found.picture { add(Self.picture) } else if found.chart { add(Self.chart) }
                if !hidden { paragraph.boxes += found.boxes }
            case "footnoteReference", "endnoteReference":
                guard !hidden, listsNotes, let id = child.attr("id") else { continue }
                let key = child.tag + id
                if numbers[key] == nil {
                    guard let part = child.tag == "footnoteReference" ? package.footnotes : package.endnotes,
                          let note = part.root.children.first(where: { $0.attr("id") == id }) else { continue }
                    notes.append((note, part))
                    numbers[key] = notes.count
                }
                add("〔\(numbers[key]!)〕")
            case "fldChar":
                switch child.attr("fldCharType") {
                case "begin": if fields.count < 32 { fields.append(Field()) }
                case "separate" where !fields.isEmpty:
                    fields[fields.count - 1].shown = true
                    fields[fields.count - 1].link = Self.hyperlink(fields[fields.count - 1].instruction)
                case "end": _ = fields.popLast()
                default: break
                }
            case "instrText":
                if !fields.isEmpty, !fields[fields.count - 1].shown { fields[fields.count - 1].instruction += child.text }
            case "ruby":
                // 带拼音注音的字：只要字，不要注音
                if !hidden, let base = child.first("rubyBase") { walk(base, link: link, into: &paragraph) }
            case "AlternateContent":
                if let chosen = child.first("Choice") ?? child.first("Fallback") {
                    read(chosen.children, hidden: hidden, span: span, link: link, into: &paragraph)
                }
            default: break
            }
        }
    }

    private static func hyperlink(_ instruction: String) -> String? {
        guard let match = instruction.firstMatch(of: /HYPERLINK\s+"([^"]*)"/), isLink(String(match.1)) else { return nil }
        return String(match.1)
    }

    /// 一个图形里有什么：图、图表、文字框
    private static func inside(_ element: WordNode) -> (picture: Bool, chart: Bool, boxes: [WordNode]) {
        var found = (picture: false, chart: false, boxes: [WordNode]())
        func visit(_ element: WordNode) {
            switch element.tag {
            case "blip", "imagedata": found.picture = true
            case "chart": found.chart = true
            case "txbxContent": found.boxes.append(element)
            case "AlternateContent": if let chosen = element.first("Choice") ?? element.first("Fallback") { visit(chosen) }
            default: element.children.forEach(visit)
            }
        }
        visit(element)
        return found
    }
}
