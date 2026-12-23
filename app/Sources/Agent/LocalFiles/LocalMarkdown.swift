import Foundation

/// 从电脑上的文件里取出来的字写成 Markdown 时的转义（Word、纯文本共用）
enum LocalMarkdown {
    /// 原文里的一段字，记号按原样显示。现成的那套之外，再挡住阅读页还认的几样：%% 注释、==高亮==、行尾的 ^块编号、&amp; 这种写法
    static func escaped(_ text: String) -> String {
        var out = HTMLToMarkdown.escaped(text)
        for (mark, safe) in [("%%", "\\%\\%"), ("==", "\\=\\=")] where out.contains(mark) {
            out = out.replacingOccurrences(of: mark, with: safe)
        }
        if out.contains("&") { out = out.replacingOccurrences(of: #"&(?=#?\w+;)"#, with: #"\\&"#, options: .regularExpression) }
        if out.contains("^") { out = out.replacingOccurrences(of: #"(?<=\s)\^(?=[\w-]+\s*$)"#, with: #"\\^"#, options: .regularExpression) }
        return out
    }
}
