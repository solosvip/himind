// 内容.md 开头两条横线夹住的那几行（来源、链接、作者……）：名字里可能有冒号、引号，写成带引号的 YAML 字符串。
// 另存为 HTML 时 MarkdownHTML 照同样的写法读回来。
enum FrontMatter {
    static func quoted(_ text: String) -> String {
        let escaped = text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
        return "\"" + escaped + "\""
    }

    /// 开头两条横线夹着的那几行，和下面的正文（去掉中间空的一行）；没有开头的整份都是正文
    static func split(_ text: String) -> (lines: [String], body: String) {
        let lines = text.components(separatedBy: "\n")
        guard lines.first == "---", let end = lines.dropFirst().firstIndex(of: "---") else { return ([], text) }
        let body = lines[(end + 1)...].drop { $0.isEmpty }
        return (Array(lines[1..<end]), body.joined(separator: "\n"))
    }

    /// 把开头那几行里的 line 换成 replacement，别处（正文、空行）一个字不动；开头没有这一行是 nil
    static func replacing(_ line: String, with replacement: String, in text: String) -> String? {
        var lines = text.components(separatedBy: "\n")
        guard lines.first == "---", let end = lines.dropFirst().firstIndex(of: "---"),
              let at = lines[1..<end].firstIndex(of: line) else { return nil }
        lines[at] = replacement
        return lines.joined(separator: "\n")
    }
}
