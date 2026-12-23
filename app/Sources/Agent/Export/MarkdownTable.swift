import Foundation

// 「另存为 HTML」排 内容.md 里的表格（GFM 的写法，公众号这条线第 13 张）：公众号的 内容.md 把文章里的表格写成
// 「| 甲 | 乙 |」一行一行，第二行是「| --- | --- |」分隔（HTMLToMarkdown 的 table）。第一行是表头，往下到空行为止都是表格的行；
// 格子里的字照行内排（加粗、链接、转义的竖线 \| 都认）。分隔那一行写了对齐（:---:）也认得是分隔，排的时候不分左右。
extension MarkdownHTML {
    /// 从 start 起是一张表格：排好的 HTML 和表格后面那一行；不是表格回 nil
    static func table(_ lines: ArraySlice<String>, from start: Int) -> (String, Int)? {
        guard start + 1 < lines.endIndex, lines[start].contains("|") else { return nil }
        let head = cells(lines[start])
        let divider = cells(lines[start + 1])
        guard divider.count == head.count, divider.allSatisfy(isDividerCell) else { return nil }
        var out = "<table>\n<thead>\n" + row(head, tag: "th") + "</thead>\n"
        var index = start + 2
        var body = ""
        while index < lines.endIndex, lines[index].contains("|"), !lines[index].trimmingCharacters(in: .whitespaces).isEmpty {
            let found = cells(lines[index])
            // 格子少了补空的、多了不要（GFM）
            body += row(Array((found + Array(repeating: "", count: head.count)).prefix(head.count)), tag: "td")
            index += 1
        }
        if !body.isEmpty { out += "<tbody>\n" + body + "</tbody>\n" }
        return (out + "</table>\n", index)
    }

    private static func row(_ cells: [String], tag: String) -> String {
        "<tr>" + cells.map { "<\(tag)>\(inline($0))</\(tag)>" }.joined() + "</tr>\n"
    }

    /// 一行按没转义的竖线分成格子：两头的竖线不算，格子两边的空格去掉；转义的竖线留给行内去还原
    private static func cells(_ line: String) -> [String] {
        var text = Substring(line.trimmingCharacters(in: .whitespaces))
        if text.first == "|" { text = text.dropFirst() }
        if text.last == "|", !text.dropLast().hasSuffix("\\") { text = text.dropLast() }
        var cells: [String] = []
        var current = ""
        var escaped = false
        for character in text {
            if character == "|", !escaped {
                cells.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            } else {
                current.append(character)
            }
            escaped = character == "\\" && !escaped
        }
        cells.append(current.trimmingCharacters(in: .whitespaces))
        return cells
    }

    private static func isDividerCell(_ cell: String) -> Bool {
        let core = cell.drop { $0 == ":" }.reversed().drop { $0 == ":" }
        return !core.isEmpty && core.allSatisfy { $0 == "-" }
    }
}
