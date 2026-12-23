import Foundation

// 把收藏的 内容.md 排成 HTML 的正文（「另存为 HTML」，媒体下载第 04 张）。只认 内容.md 里会出现的写法：
// 开头两条横线夹住的属性；# 标题；段落（一段里的换行照留）；> 引用（能套）；- 和 1. 列表（能套，一项里能有几段、图、引用，评论就是这样）；
// ``` 代码；--- 分隔线；GFM 表格（MarkdownTable.swift）。行内：![说明](地址)（.mp4 是视频，「动图」是自己循环放的一小段，
// 「视频封面」紧跟着视频的当视频的封面）、[字](链接)、带链接的图 [![](图)](链接)、**粗**、*斜*、~~删~~、`代码`、反斜杠转义、裸着的网址。
// 别的照原样当字。斜体、删除线、表格、转义、带链接的图是公众号的 内容.md 用的（标准 Markdown，docs/adr/0011，公众号这条线第 13 张）。
// 窗口里排 MD 的是网页那份（web/src/markdown）；这份只管导出的文件，在后台排好，不用开着窗口。
enum MarkdownHTML {
    struct Document: Equatable {
        /// 开头属性那一段（来源、链接、作者……），照原来的顺序
        var properties: [(name: String, value: String)]
        var body: String

        static func == (a: Document, b: Document) -> Bool {
            a.body == b.body && a.properties.map { [$0.name, $0.value] } == b.properties.map { [$0.name, $0.value] }
        }
    }

    static func render(_ text: String) -> Document {
        let (head, body) = FrontMatter.split(text.replacingOccurrences(of: "\r\n", with: "\n"))
        let properties = head.compactMap { line -> (name: String, value: String)? in
            guard let colon = line.firstIndex(of: ":") else { return nil }
            return (String(line[..<colon]).trimmingCharacters(in: .whitespaces), unquote(String(line[line.index(after: colon)...])))
        }
        return Document(properties: properties, body: blocks(body.components(separatedBy: "\n")[...]))
    }

    /// 一段字（属性的值、标题）排成行内的 HTML
    static func inline(_ text: String) -> String {
        var out = ""
        var rest = Substring(text)
        while let first = rest.first {
            if first == "\\", let next = rest.dropFirst().first, escapable.contains(next) {
                out += escape(String(next))
                rest = rest.dropFirst(2)
            } else if first == "`", let end = rest.dropFirst().firstIndex(of: "`") {
                out += "<code>\(escape(String(rest[rest.index(after: rest.startIndex)..<end])))</code>"
                rest = rest[rest.index(after: end)...]
            } else if rest.hasPrefix("!["), let (alt, url, after) = link(rest.dropFirst()) {
                out += media(alt: alt, url: url)
                rest = after
            } else if first == "[", let (label, url, after) = link(rest) {
                out += safe(url) ? "<a href=\"\(escape(url))\">\(inline(label))</a>" : inline(label)
                rest = after
            } else if let (tag, marker) = [("strong", "**"), ("del", "~~")].first(where: { rest.hasPrefix($0.1) }),
                      let end = closing(marker, in: rest), end.lowerBound > rest.index(rest.startIndex, offsetBy: 2) {
                out += "<\(tag)>\(inline(String(rest[rest.index(rest.startIndex, offsetBy: 2)..<end.lowerBound])))</\(tag)>"
                rest = rest[end.upperBound...]
            } else if first == "*", let end = emphasisEnd(rest) {
                out += "<em>\(inline(String(rest[rest.index(after: rest.startIndex)..<end])))</em>"
                rest = rest[rest.index(after: end)...]
            } else if rest.hasPrefix("https://") || rest.hasPrefix("http://") {
                var url = rest.prefix { !$0.isWhitespace && !"<>\"".contains($0) }
                while let last = url.last, "。，、；：！？）)]】.,;:!?'\"".contains(last) { url = url.dropLast() }
                out += "<a href=\"\(escape(String(url)))\">\(escape(String(url)))</a>"
                rest = rest[url.endIndex...]
            } else {
                out += escape(String(first))
                rest = rest.dropFirst()
            }
        }
        return out
    }

    /// 能用反斜杠转义的：ASCII 的标点（CommonMark）；别的字前面的反斜杠照字留着
    private static let escapable = Set("!\"#$%&'()*+,-./:;<=>?@[\\]^_`{|}~")

    /// 「**粗**」「~~删~~」开头的记号之后，收尾的那个记号：转义的字跳过；后面还跟着同一个字的（「粗*斜***」）取最后两个，里面的留给斜体
    private static func closing(_ marker: String, in text: Substring) -> Range<Substring.Index>? {
        var index = text.index(text.startIndex, offsetBy: marker.count)
        while index < text.endIndex {
            if text[index] == "\\" {
                index = text.index(index, offsetBy: 2, limitedBy: text.endIndex) ?? text.endIndex
                continue
            }
            if text[index...].hasPrefix(marker) {
                var begin = index, end = text.index(index, offsetBy: marker.count)
                while end < text.endIndex, text[end] == marker.first {
                    begin = text.index(after: begin)
                    end = text.index(after: end)
                }
                return begin..<end
            }
            index = text.index(after: index)
        }
        return nil
    }

    /// 「*斜*」的后一个星号：前一个星号后面紧跟着字（不是空格、不是又一个星号），后一个前面也是字；
    /// 转义的字跳过，里面套的加粗（两个星号）整对跳过（「*斜**粗**斜*」）
    private static func emphasisEnd(_ text: Substring) -> Substring.Index? {
        let start = text.index(after: text.startIndex)
        guard let first = text[start...].first, !first.isWhitespace, first != "*" else { return nil }
        var index = text.index(after: start)
        while index < text.endIndex {
            let next = text.index(after: index)
            if text[index] == "\\" {
                index = text.index(index, offsetBy: 2, limitedBy: text.endIndex) ?? text.endIndex
                continue
            }
            if text[index] == "*" {
                if next < text.endIndex, text[next] == "*" {
                    index = text.index(after: next)
                    continue
                }
                if !text[text.index(before: index)].isWhitespace { return index }
            }
            index = next
        }
        return nil
    }

    static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }

    // MARK: - 块

    private static func blocks(_ lines: ArraySlice<String>) -> String {
        var out = ""
        var index = lines.startIndex
        while index < lines.endIndex {
            let line = lines[index]
            let text = line.trimmingCharacters(in: .whitespaces)
            if text.isEmpty {
                index += 1
            } else if text.hasPrefix("```") {
                var end = index + 1
                while end < lines.endIndex, !lines[end].trimmingCharacters(in: .whitespaces).hasPrefix("```") { end += 1 }
                out += "<pre><code>\(escape(lines[(index + 1)..<end].joined(separator: "\n")))</code></pre>\n"
                index = min(end + 1, lines.endIndex)
            } else if let (level, title) = heading(text) {
                out += "<h\(level)>\(inline(title))</h\(level)>\n"
                index += 1
            } else if let (html, end) = table(lines, from: index) {
                out += html
                index = end
            } else if isDivider(text) {
                out += "<hr>\n"
                index += 1
            } else if text.hasPrefix(">") {
                var end = index
                while end < lines.endIndex, lines[end].trimmingCharacters(in: .whitespaces).hasPrefix(">") { end += 1 }
                out += "<blockquote>\n\(blocks(lines[index..<end].map(unquoted)[...]))</blockquote>\n"
                index = end
            } else if let marker = listMarker(line) {
                let (html, end) = list(lines, from: index, marker: marker)
                out += html
                index = end
            } else {
                var end = index
                while end < lines.endIndex, startsParagraphLine(lines[end]) { end += 1 }
                out += paragraph(lines[index..<end].map { $0.trimmingCharacters(in: .whitespaces) })
                index = end
            }
        }
        return out
    }

    private struct Marker {
        let ordered: Bool
        /// 前面空几格
        let indent: Int
        /// 项里的字从第几格开始（空格加记号加一个空格）：接着的行缩进到这里算这一项的
        let width: Int
    }

    private static func listMarker(_ line: String) -> Marker? {
        let indent = line.prefix { $0 == " " }.count
        let rest = line.dropFirst(indent)
        if let first = rest.first, "-*+".contains(first), rest.dropFirst().first == " " { return Marker(ordered: false, indent: indent, width: indent + 2) }
        let digits = rest.prefix { $0.isASCII && $0.isNumber }
        guard !digits.isEmpty, digits.count <= 9, rest.dropFirst(digits.count).hasPrefix(". ") else { return nil }
        return Marker(ordered: true, indent: indent, width: indent + digits.count + 2)
    }

    /// 一串同一种、同样缩进的列表项；一项里缩进到 width 的行（中间可以空行）都归它，去掉缩进再排
    private static func list(_ lines: ArraySlice<String>, from start: Int, marker: Marker) -> (String, Int) {
        var out = marker.ordered ? "<ol>\n" : "<ul>\n"
        var index = start
        while index < lines.endIndex, let item = listMarker(lines[index]), item.ordered == marker.ordered, item.indent == marker.indent {
            var content = [String(lines[index].dropFirst(item.width))]
            var next = index + 1
            while next < lines.endIndex {
                let line = lines[next]
                if line.trimmingCharacters(in: .whitespaces).isEmpty {
                    guard next + 1 < lines.endIndex, indentation(lines[next + 1]) >= item.width else { break }
                    content.append("")
                } else if indentation(line) >= item.width {
                    content.append(String(line.dropFirst(item.width)))
                } else {
                    break
                }
                next += 1
            }
            out += "<li>\(blocks(content[...]))</li>\n"
            index = next
        }
        return (out + (marker.ordered ? "</ol>\n" : "</ul>\n"), index)
    }

    /// 一段：只有图、视频的一行排成单独一块（视频封面紧跟着视频的并成一个带封面的视频），别的行照留换行
    private static func paragraph(_ lines: [String]) -> String {
        var out = ""
        var words: [String] = []
        func flush() {
            if !words.isEmpty { out += "<p>\(words.joined(separator: "<br>\n"))</p>\n" }
            words = []
        }
        var index = 0
        while index < lines.count {
            if let (alt, url) = onlyMedia(lines[index]) {
                flush()
                if alt == "视频封面", index + 1 < lines.count, let (nextAlt, video) = onlyMedia(lines[index + 1]), isVideo(video), nextAlt != "动图" {
                    out += "<figure>\(videoTag(video, poster: url))</figure>\n"
                    index += 2
                    continue
                }
                out += "<figure>\(media(alt: alt, url: url))</figure>\n"
            } else if let (alt, url, href) = onlyLinkedMedia(lines[index]) {
                flush()
                out += "<figure><a href=\"\(escape(href))\">\(media(alt: alt, url: url))</a></figure>\n"
            } else {
                words.append(inline(lines[index]))
            }
            index += 1
        }
        flush()
        return out
    }

    private static func startsParagraphLine(_ line: String) -> Bool {
        let text = line.trimmingCharacters(in: .whitespaces)
        return !text.isEmpty && !text.hasPrefix("```") && !text.hasPrefix(">") && heading(text) == nil && !isDivider(text) && listMarker(line) == nil
    }

    private static func heading(_ text: String) -> (Int, String)? {
        let hashes = text.prefix { $0 == "#" }.count
        guard (1...6).contains(hashes), text.dropFirst(hashes).first == " " else { return nil }
        return (hashes, String(text.dropFirst(hashes + 1)))
    }

    private static func isDivider(_ text: String) -> Bool { text == "---" || text == "***" || text == "___" }

    private static func indentation(_ line: String) -> Int { line.prefix { $0 == " " }.count }

    /// 引用里的一行去掉「>」和它后面的一个空格
    private static func unquoted(_ line: String) -> String {
        let text = line.drop { $0 == " " }.dropFirst()
        return String(text.first == " " ? text.dropFirst() : text)
    }

    // MARK: - 行内

    /// 「[字](地址)」：从 [ 起，回字、地址和后面剩下的。字里能套方括号（带链接的图「[![](图)](链接)」），转义的方括号不算
    private static func link(_ text: Substring) -> (String, String, Substring)? {
        guard text.first == "[" else { return nil }
        var depth = 0
        var index = text.startIndex
        var close: Substring.Index?
        while index < text.endIndex {
            let character = text[index]
            if character == "\\" {
                index = text.index(index, offsetBy: 2, limitedBy: text.endIndex) ?? text.endIndex
                continue
            }
            if character == "[" { depth += 1 }
            if character == "]" { depth -= 1 }
            if depth == 0 { close = index; break }
            index = text.index(after: index)
        }
        guard let close, text[text.index(after: close)...].first == "(",
              let end = text[text.index(close, offsetBy: 2)...].firstIndex(of: ")") else { return nil }
        let label = String(text[text.index(after: text.startIndex)..<close])
        guard !label.contains("\n") else { return nil }
        return (label, String(text[text.index(close, offsetBy: 2)..<end]), text[text.index(after: end)...])
    }

    /// 链接只放网页地址、邮件和相对路径（导出文件夹里的）：「javascript:」这类点了会跑代码的只留字（防：正文里写着一个，打开导出的网页一点就跑）
    private static func safe(_ url: String) -> Bool {
        let address = url.trimmingCharacters(in: .whitespaces).lowercased()
        guard let colon = address.firstIndex(of: ":") else { return true }
        // 冒号在 / ? # 后面的是相对路径里的字（图片/a:b.webp），不是协议
        if let slash = address.firstIndex(where: { "/?#".contains($0) }), slash < colon { return true }
        return ["http", "https", "mailto"].contains(String(address[..<colon]))
    }

    /// 只有一个图或视频的一行
    private static func onlyMedia(_ line: String) -> (String, String)? {
        guard line.hasPrefix("!["), let (alt, url, rest) = link(Substring(line).dropFirst()), rest.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return (alt, url)
    }

    /// 只有一个带链接的图的一行（「[![说明](图)](链接)」）：图的说明、地址和链接；链接不安全的不算（照普通一行排，只留图）
    private static func onlyLinkedMedia(_ line: String) -> (String, String, String)? {
        guard line.hasPrefix("[!["), let (label, href, rest) = link(Substring(line)), rest.trimmingCharacters(in: .whitespaces).isEmpty,
              safe(href), let (alt, url) = onlyMedia(label) else { return nil }
        return (alt, url, href)
    }

    private static func isVideo(_ url: String) -> Bool {
        (url.split(separator: "?").first.map(String.init) ?? url).lowercased().hasSuffix(".mp4")
    }

    private static func media(alt: String, url: String) -> String {
        guard isVideo(url) else { return "<img src=\"\(escape(url))\" alt=\"\(escape(alt))\" loading=\"lazy\">" }
        // 动图是一小段不出声的 MP4：和 X 上一样自己循环放
        if alt == "动图" { return "<video src=\"\(escape(url))\" autoplay loop muted playsinline></video>" }
        return videoTag(url, poster: nil)
    }

    private static func videoTag(_ url: String, poster: String?) -> String {
        "<video src=\"\(escape(url))\"\(poster.map { " poster=\"\(escape($0))\"" } ?? "") controls preload=\"metadata\"></video>"
    }

    /// 属性的值：带引号的 YAML 字符串去掉引号、转写还原
    private static func unquote(_ value: String) -> String {
        let text = value.trimmingCharacters(in: .whitespaces)
        guard text.count >= 2, text.hasPrefix("\""), text.hasSuffix("\"") else { return text }
        return String(text.dropFirst().dropLast()).replacingOccurrences(of: "\\n", with: "\n")
            .replacingOccurrences(of: "\\\"", with: "\"").replacingOccurrences(of: "\\\\", with: "\\")
    }
}
