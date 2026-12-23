import Foundation
import Shared

// 排版样式文件开头那句说明（公众号这条线第 10 张）：设置「排版样式」的列表里，名字下面那一行。
// 起步模板第一行就是它；导入的现成 design.md 多半第一行是标题、下一行才是说明，所以标题、分隔线、表格、图片、代码块都跳过，
// 开头有 YAML 头（--- 到 ---）的，写了 description 就用它。
enum StyleSummary {
    /// 只读开头这么多：说明在最前面，不为它把整份读进来
    static let headBytes = 16_384

    static func of(file url: URL) -> String {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return "" }
        defer { try? handle.close() }
        return of(String(decoding: (try? handle.read(upToCount: headBytes)) ?? Data(), as: UTF8.self))
    }

    static func of(_ text: String) -> String {
        let body = text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
        var lines = body.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }[...]
        if lines.first == "---", let end = lines.dropFirst().firstIndex(of: "---") {
            let header = lines[lines.index(after: lines.startIndex)..<end]
            if let at = header.firstIndex(where: { $0.hasPrefix("description:") }) {
                var value = header[at].dropFirst("description:".count).trimmingCharacters(in: CharacterSet(charactersIn: "\"' "))
                // 多行的写法（description: > 或 |）：说明从下一行起，取第一行
                if value.wholeMatch(of: /[>|][-+]?/) != nil { value = header[header.index(after: at)...].first { !$0.isEmpty } ?? "" }
                if !value.isEmpty { return cut(value) }
            }
            lines = lines[lines.index(after: end)...]
        }
        var fenced = false
        for line in lines {
            if line.hasPrefix("```") || line.hasPrefix("~~~") {
                fenced.toggle()
                continue
            }
            if !fenced, let sentence = sentence(line) { return cut(sentence) }
        }
        return ""
    }

    /// 这一行算不算说明；算的话去掉引用号、列表号和加粗、斜体、代码的记号
    private static func sentence(_ line: String) -> String? {
        if line.isEmpty || ["#", "|", "<", "!["].contains(where: { line.hasPrefix($0) }) { return nil }
        if line.allSatisfy({ "-*_= ".contains($0) }) { return nil }
        var text = Substring(line)
        while let first = text.first, ">-+* ".contains(first) { text.removeFirst() }
        if let number = text.prefixMatch(of: /\d+[.)]\s+/) { text.removeFirst(number.output.count) }
        let plain = String(text).replacing("*", with: "").replacing("__", with: "").replacing("`", with: "").trimmingCharacters(in: .whitespaces)
        return plain.isEmpty ? nil : plain
    }

    private static func cut(_ text: String) -> String {
        text.count <= TypesetStyleAPI.maxSummary ? text : String(text.prefix(TypesetStyleAPI.maxSummary - 1)) + "…"
    }
}
