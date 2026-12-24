import Foundation

// 插件交来的文章正文转成标准 Markdown（CommonMark 加 GFM 的表格、删除线，docs/adr/0011），写进 内容.md 给 AI 读（公众号这条线第 02 张）。
// 正文是浏览器 XMLSerializer 序列化出来的 XHTML：标签都闭合，这里照 XML 读，编辑器写的 section、SVG 都原样在（照 HTML 读的整理器会把它们丢掉）。
// 怎么转：
// - 段落、小标题（正文的一级标题写成 ##，文章标题占了 #）、列表（套着的也是）、引用、分隔线、代码块、表格；编辑器套的层层 section、span 不留痕迹。
// - 图：<img>（懒加载的插件已经换成真实地址）、样式里当背景的、SVG 里的 <image>，按出现顺序各自一行；地址交给 image 换成 md 里写的路径（谁编号谁管）。
// - 行内：加粗（标签的和样式写的）、斜体、删除线、行内代码、链接（包着图的写成带链接的图）；正文里像 Markdown 记号的字转义，不会变成标题、列表、加粗。
//   加粗两头的标点、空格挪到记号外面（「**重点：**正文」Markdown 不认，写成「**重点**：正文」）；编辑器拆成挨着的两段加粗并成一段。
// - 脚本、样式、视频框这些不进来。微信自己的小部件（插件记了 data-himind-width 的：视频播放器、视频号和商品卡片这些）整块不进来：
//   播放器里藏着按钮上的字（「已关注」「重播」「分享」），卡片的字在隐藏层里；原处什么都不写，只留正文（公众号这条线第 14 张，2026-12-05 用户定）。
// plain 是同一趟取出的纯文字（一块一行），给关键词搜索、按意思搜用。
enum HTMLToMarkdown {
    struct Result: Sendable {
        let lines: [String]
        let plain: String
    }

    /// image：一张图的地址 → md 里写的路径；同一趟按出现顺序调
    static func convert(_ xhtml: String, image: @escaping (String) -> String) throws -> Result {
        convert(try XHTML.root(xhtml), image: image)
    }

    /// 已经读好的一块（整页里的正文区）。deeper：正文里的小标题往下降几级，文章标题占了 #，平时降一级
    /// jumps：页内跳转（#某一节）的链接也留着，平时只留字
    static func convert(_ root: XMLElement, deeper: Int = 1, jumps: Bool = false, image: @escaping (String) -> String) -> Result {
        let walker = Walker(deeper: deeper, jumps: jumps, image: image)
        walker.walk(root)
        walker.flush()
        return Result(lines: walker.lines, plain: walker.plain.joined(separator: "\n"))
    }

    // MARK: - 走一遍

    private static let skipped: Set<String> = ["script", "style", "noscript", "template", "iframe", "video", "audio", "object", "embed",
                                               "input", "button", "select", "textarea", "title", "head", "meta", "link", "desc"]
    /// 插件给微信自己的小部件记的存的时候多宽（浏览器插件 平台/公众号/整页.js）；有它的整块不转
    private static let widget = "data-himind-width"
    private static let blocks: Set<String> = ["p", "div", "section", "article", "header", "footer", "main", "aside", "nav", "figure", "figcaption",
                                              "center", "dl", "dt", "dd", "details", "summary", "address", "form", "fieldset", "foreignObject",
                                              "ul", "ol", "li", "blockquote", "pre", "table", "hr", "h1", "h2", "h3", "h4", "h5", "h6"]

    private final class Walker {
        struct Container {
            enum Kind { case quote, item(String) }
            let kind: Kind
            var marked = false
        }

        let deeper: Int
        let jumps: Bool
        let image: (String) -> String
        private(set) var lines: [String] = []
        private(set) var plain: [String] = []
        /// 这一段还没写出去的字：md 一小块一小块（加粗、链接包它后面那几块），plain 是同样的字不带记号
        private var pieces: [String] = []
        private var plainText = ""
        private var endsWithSpace = true
        /// 写出去过几回：包加粗、链接时中间写出去过（夹了图、换了段）就不包了
        private var flushes = 0
        private var containers: [Container] = []
        private var pendingGap = false
        private var suppressGap = false
        private var heading = 0
        private var bold = 0, italic = 0, struck = 0
        /// 刚包好的那一块（第几块、什么记号）：紧接着又是同样记号的一段时并起来，不写成 **a****b**
        private var lastWrap: (index: Int, marker: String)?
        /// 正在写的链接：包在链接里的图写成带链接的图
        private var linkTarget: String?

        init(deeper: Int, jumps: Bool, image: @escaping (String) -> String) {
            self.deeper = deeper
            self.jumps = jumps
            self.image = image
        }

        func walk(_ node: XMLNode) {
            switch node.kind {
            case .text: text(node.stringValue ?? "")
            case .element: if let element = node as? XMLElement { self.element(element) }
            default: break
            }
        }

        private func children(_ element: XMLElement) {
            for child in element.children ?? [] { walk(child) }
        }

        private func element(_ element: XMLElement) {
            let name = element.localName ?? element.name ?? ""
            guard !HTMLToMarkdown.skipped.contains(name), element.attribute(forName: HTMLToMarkdown.widget) == nil else { return }
            let style = element.attribute(forName: "style")?.stringValue ?? ""
            let isBlock = HTMLToMarkdown.blocks.contains(name)
            if isBlock { flush() }
            for url in XHTML.urls(inStyle: style) { picture(url) }
            switch name {
            case "br": append("\n", plain: "\n")
            case "img":
                // 懒加载的真实地址在 data-src（插件已经换好，src 可能还是占位图）
                let lazy = element.attribute(forName: "data-src")?.stringValue ?? ""
                picture(XHTML.isWeb(lazy) ? lazy : element.attribute(forName: "src")?.stringValue ?? "")
            case "image": picture(element.attribute(forName: "href")?.stringValue ?? element.attribute(forName: "xlink:href")?.stringValue ?? "")
            case "hr": block("---", plain: nil)
            case "pre": code(element)
            case "table": table(element)
            case "ul", "ol": list(element, ordered: name == "ol", from: Int(element.attribute(forName: "start")?.stringValue ?? "") ?? 1)
            case "blockquote":
                open(.quote)
                children(element)
                close()
            case "h1", "h2", "h3", "h4", "h5", "h6":
                heading = min(Int(name.dropFirst()).map { $0 + deeper } ?? 2, 6)
                children(element)
                flush()
                heading = 0
            case "code": inlineCode(element)
            case "a": link(element)
            default:
                let start = pieces.count, flushed = flushes
                let wrap = Self.emphasis(name, style)
                if wrap.bold { bold += 1 }
                if wrap.italic { italic += 1 }
                if wrap.struck { struck += 1 }
                children(element)
                if wrap.struck { struck -= 1; if struck == 0 { surround("~~", from: start, flushed: flushed) } }
                if wrap.italic { italic -= 1; if italic == 0 { surround("*", from: start, flushed: flushed) } }
                if wrap.bold { bold -= 1; if bold == 0 { surround("**", from: start, flushed: flushed) } }
            }
            if isBlock { flush() }
        }

        private static func emphasis(_ name: String, _ style: String) -> (bold: Bool, italic: Bool, struck: Bool) {
            // 正则字面量每执行一次就现编一遍，这里每个元素都走到：先看有没有可能匹配上（待定 196，safeStart、XHTML.urls 同理）
            let weight = style.contains("font-weight") ? style.firstMatch(of: /font-weight\s*:\s*(bold|bolder|[6-9]00)/) : nil
            return (name == "strong" || name == "b" || weight != nil, name == "em" || name == "i", name == "del" || name == "s" || name == "strike")
        }

        // MARK: 字

        private func text(_ raw: String) {
            // 连着的空白（换行、缩进、不换行空格）并成一个空格；段首不要空格
            var collapsed = ""
            var spaced = false
            for scalar in raw.unicodeScalars {
                if CharacterSet.whitespacesAndNewlines.contains(scalar) || scalar == "\u{00A0}" {
                    spaced = true
                } else {
                    if spaced { collapsed.append(" ") }
                    spaced = false
                    collapsed.unicodeScalars.append(scalar)
                }
            }
            if spaced { collapsed.append(" ") }
            if endsWithSpace, collapsed.hasPrefix(" ") { collapsed.removeFirst() }
            guard !collapsed.isEmpty else { return }
            append(HTMLToMarkdown.escaped(collapsed), plain: collapsed)
        }

        private func append(_ markdown: String, plain: String) {
            pieces.append(markdown)
            plainText += plain
            if let last = markdown.last { endsWithSpace = last == " " || last == "\n" }
        }

        /// 加粗、斜体、删除线：两头的空格和标点挪到记号外面（标点挨着记号时 Markdown 不认）；紧接在同样记号的一段后面的并成一段
        private func surround(_ marker: String, from start: Int, flushed: Int) {
            guard flushed == flushes, start <= pieces.count else { return }
            let characters = Array(pieces[start...].joined())
            var lead = 0, tail = characters.count
            while lead < tail, HTMLToMarkdown.outside(characters[lead]) { lead += 1 }
            while tail > lead, HTMLToMarkdown.outside(characters[tail - 1]) { tail -= 1 }
            let core = String(characters[lead..<tail])
            guard !core.isEmpty, !core.contains("\n") else { return }
            let before = String(characters[..<lead]), after = String(characters[tail...])
            if before.isEmpty, let last = lastWrap, last.index == start - 1, last.marker == marker {
                pieces[start - 1].removeLast(marker.count)
                pieces.replaceSubrange(start..., with: [core + marker + after])
            } else {
                pieces.replaceSubrange(start..., with: [before + marker + core + marker + after])
            }
            lastWrap = after.isEmpty ? (pieces.count - 1, marker) : nil
        }

        /// 链接：中间写出去过（夹了图）、跨了行、是空的就不包，包在里面的图已经写成带链接的图
        private func link(_ element: XMLElement) {
            let start = pieces.count, flushed = flushes
            let href = element.attribute(forName: "href")?.stringValue?.trimmingCharacters(in: .whitespaces) ?? ""
            let known = ["http://", "https://", "mailto:"] + (jumps ? ["#"] : [])
            let target = known.contains(where: href.hasPrefix) ? HTMLToMarkdown.linkTarget(href) : nil
            let outer = linkTarget
            linkTarget = target ?? outer
            children(element)
            linkTarget = outer
            guard let target, flushed == flushes, start <= pieces.count else { return }
            let inner = pieces[start...].joined()
            let core = inner.trimmingCharacters(in: .whitespaces)
            guard !core.isEmpty, !core.contains("\n") else { return }
            let leading = inner.hasPrefix(" ") ? " " : "", trailing = inner.hasSuffix(" ") ? " " : ""
            pieces.replaceSubrange(start..., with: [leading + "[" + core + "](" + target + ")" + trailing])
            lastWrap = nil
        }

        private func inlineCode(_ element: XMLElement) {
            let raw = (element.stringValue ?? "").replacingOccurrences(of: "\n", with: " ")
            guard !raw.trimmingCharacters(in: .whitespaces).isEmpty else { return }
            let fence = raw.contains("`") ? "``" : "`"
            let padded = raw.hasPrefix("`") || raw.hasSuffix("`") ? " " + raw + " " : raw
            append(fence + padded + fence, plain: raw)
        }

        // MARK: 一块一块写出去

        /// 这一段攒的字写成一块（标题、列表项、引用里的照外面的样子）
        func flush() {
            let markdown = pieces.joined()
            let text = plainText
            pieces = []
            plainText = ""
            endsWithSpace = true
            lastWrap = nil
            flushes += 1
            let rows = markdown.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            guard !rows.isEmpty else { return }
            let plainRows = text.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            if heading > 0 {
                block(String(repeating: "#", count: heading) + " " + rows.joined(separator: " "), plain: plainRows.joined(separator: " "))
            } else {
                block(rows.map(HTMLToMarkdown.safeStart).joined(separator: "\n"), plain: plainRows.joined(separator: "\n"))
            }
        }

        private func picture(_ url: String) {
            let url = url.trimmingCharacters(in: .whitespaces)
            guard XHTML.isWeb(url) else { return }
            flush()
            let shown = "![](\(image(url)))"
            block(linkTarget.map { "[" + shown + "](" + $0 + ")" } ?? shown, plain: nil)
        }

        /// 写一块：前面空一行（同一个列表里的几项挨着），每行前面加上外面的引用号、列表记号
        private func block(_ markdown: String, plain: String?) {
            gapIfPending()
            for (index, row) in markdown.components(separatedBy: "\n").enumerated() {
                add(prefix(first: index == 0) + row)
                for position in containers.indices { containers[position].marked = true }
            }
            if let plain, !plain.isEmpty { self.plain.append(plain) }
            pendingGap = true
        }

        private func gapIfPending() {
            if pendingGap, !suppressGap { add(prefix(first: false)) }
            pendingGap = false
            suppressGap = false
        }

        private func prefix(first: Bool) -> String {
            containers.map { container in
                switch container.kind {
                case .quote: "> "
                case .item(let marker): container.marked || !first ? String(repeating: " ", count: marker.count) : marker
                }
            }.joined()
        }

        /// 行尾空格去掉：列表里的空行成了真空行，引用里的空行成了「>」
        private func add(_ line: String) {
            var line = Substring(line)
            while line.last == " " { line.removeLast() }
            lines.append(String(line))
        }

        private func open(_ kind: Container.Kind) {
            flush()
            gapIfPending()
            containers.append(Container(kind: kind))
        }

        private func close() {
            flush()
            containers.removeLast()
            pendingGap = true
        }

        // MARK: 列表、代码、表格

        private func list(_ element: XMLElement, ordered: Bool, from first: Int) {
            var number = max(first, 0) - 1
            var items = 0
            let nested = containers.contains { if case .item = $0.kind { true } else { false } }
            for child in element.children ?? [] {
                guard let item = child as? XMLElement, (item.localName ?? item.name) == "li" else {
                    walk(child)
                    continue
                }
                number += 1
                items += 1
                flush()
                // 同一个列表里的几项、套在列表项里的列表挨着写
                if items > 1 || nested { suppressGap = true }
                open(.item(ordered ? "\(number). " : "- "))
                children(item)
                close()
            }
        }

        private func code(_ element: XMLElement) {
            // 公众号的代码块一行一个 <code>；别的编辑器是一整段字、<br> 换行
            let codes = (element.children ?? []).compactMap { $0 as? XMLElement }.filter { ($0.localName ?? $0.name) == "code" }
            let text = codes.count > 1 ? codes.map { Self.rawText($0) }.joined(separator: "\n") : Self.rawText(element)
            let body = text.trimmingCharacters(in: .newlines)
            guard !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            let fence = body.contains("```") ? "````" : "```"
            block(fence + "\n" + body + "\n" + fence, plain: body)
        }

        /// 原样的字（代码里空格、换行都留着），<br> 算换行
        private static func rawText(_ node: XMLNode) -> String {
            if node.kind == .text { return (node.stringValue ?? "").replacingOccurrences(of: "\u{00A0}", with: " ") }
            guard let element = node as? XMLElement else { return "" }
            if (element.localName ?? element.name) == "br" { return "\n" }
            return (element.children ?? []).map(rawText).joined()
        }

        private func table(_ element: XMLElement) {
            let rows = Self.rows(of: element)
            let width = rows.map(\.count).max() ?? 0
            guard width > 1 else {
                // 只有一列：是拿表格排版，格子里的照正文写
                for cell in rows.flatMap({ $0 }) {
                    children(cell)
                    flush()
                }
                return
            }
            var markdown: [String] = []
            var texts: [String] = []
            for (index, row) in rows.enumerated() {
                let cells = row.map(cell) + Array(repeating: (markdown: "", plain: ""), count: width - row.count)
                markdown.append("| " + cells.map(\.markdown).joined(separator: " | ") + " |")
                texts.append(cells.map(\.plain).filter { !$0.isEmpty }.joined(separator: " "))
                if index == 0 { markdown.append("|" + String(repeating: " --- |", count: width)) }
            }
            block(markdown.joined(separator: "\n"), plain: texts.filter { !$0.isEmpty }.joined(separator: "\n"))
        }

        /// 表格的几行（thead、tbody、tfoot 里的和直接放的；套在格子里的表格不算），每行的格子
        private static func rows(of table: XMLElement) -> [[XMLElement]] {
            var rows: [[XMLElement]] = []
            func visit(_ element: XMLElement) {
                for child in (element.children ?? []).compactMap({ $0 as? XMLElement }) {
                    switch child.localName ?? child.name ?? "" {
                    case "thead", "tbody", "tfoot": visit(child)
                    case "tr": rows.append((child.children ?? []).compactMap { $0 as? XMLElement }.filter { ["td", "th"].contains($0.localName ?? $0.name ?? "") })
                    default: break
                    }
                }
            }
            visit(table)
            return rows.filter { !$0.isEmpty }
        }

        /// 一个格子写成一行：里面分的段、换的行都并成空格，竖线转义，图照样编号
        private func cell(_ element: XMLElement) -> (markdown: String, plain: String) {
            let inner = Walker(deeper: deeper, jumps: jumps, image: image)
            inner.children(element)
            inner.flush()
            let markdown = inner.lines.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " ")
            return (markdown.replacingOccurrences(of: "|", with: "\\|"), inner.plain.joined(separator: " "))
        }
    }

    // MARK: - 记号

    /// 链接、图片地址里会把 Markdown 的括号断开的几个字符换成编码（资料库把本地图片换回原地址时也照这个写，Library.linking）
    static func linkTarget(_ url: String) -> String {
        url.replacingOccurrences(of: " ", with: "%20").replacingOccurrences(of: "(", with: "%28").replacingOccurrences(of: ")", with: "%29")
    }

    /// 加粗两头要挪到记号外面的：空格、标点、符号（表情也是）；Markdown 自己的记号和转义留在里面，不然链接、转义就断开了
    private static func outside(_ character: Character) -> Bool {
        if character.isWhitespace { return true }
        return (character.isPunctuation || character.isSymbol) && !"\\*_`~[]()!<".contains(character)
    }


    /// 行内转义：会被当成加粗、删除线（GFM 一个 ~ 也算，「3~5 元」）、代码、链接、HTML 的记号；下划线只在词边上转（a_b 不会变斜体）
    static func escaped(_ text: String) -> String {
        var result = ""
        let characters = Array(text)
        for (index, character) in characters.enumerated() {
            switch character {
            case "\\", "*", "`", "[", "]", "<", "~":
                result.append("\\")
            case "_":
                let before = index > 0 ? characters[index - 1] : " "
                let after = index + 1 < characters.count ? characters[index + 1] : " "
                if !(before.isLetter || before.isNumber) || !(after.isLetter || after.isNumber) { result.append("\\") }
            default: break
            }
            result.append(character)
        }
        return result
    }

    /// 一行纯文本（小红书的正文、评论）写进 md：行内记号转义，开头像标题、列表的也转
    static func plainLine(_ line: String) -> String { safeStart(escaped(line)) }

    /// 一行开头像标题、引用、列表、分隔线、代码块的，在记号前面加反斜杠
    static func safeStart(_ line: String) -> String {
        if let first = line.first, "#>+=~".contains(first) || (first == "-" && (line.dropFirst().first.map { $0 == " " || $0 == "-" } ?? true)) {
            return "\\" + line
        }
        if line.first?.isNumber == true, let match = line.prefixMatch(of: /(\d{1,9})([.)])(\s|$)/) {
            return String(match.output.1) + "\\" + line.dropFirst(match.output.1.count)
        }
        return line
    }
}
