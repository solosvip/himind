import Foundation

// 一段 Markdown 去掉记号、只剩看得到的字（待定第 184 张）：列表那一行的简介要纯文字，原文的简介是从网页直接取的字，
// 译文是模型照 Markdown 回的（加粗、链接、列表记号照原样留着），换上去以前先去掉这些记号，和原文那一句看着一样。
// 只管列表一行要的那几样：图片不要、链接留字、行首的标题井号、引用、列表记号去掉，加粗斜体删除线、行内代码的记号去掉，转义的字还原。
enum MarkdownPlain {
    static func text(_ markdown: String) -> String {
        markdown.components(separatedBy: .newlines).map(line).filter { !$0.isEmpty }.joined(separator: "\n")
    }

    private static let rules: [(pattern: String, template: String)] = [
        (#"!\[[^\]]*\]\([^)]*\)"#, ""),                     // 图片
        (#"\[([^\]]*)\]\([^)]*\)"#, "$1"),                   // 链接留字
        (#"^(?:\s*>)+\s?"#, ""),                             // 引用
        (#"^\s{0,3}#{1,6}\s+"#, ""),                         // 标题
        (#"^\s*(?:[-*+]|\d{1,3}[.)])\s+"#, ""),              // 列表
        (#"(\*\*|__|~~)(?=\S)(.+?)(?<=\S)\1"#, "$2"),        // 加粗、删除线
        (#"(?<![\w*\\])\*(?=\S)([^*]+?)(?<=[^\s\\])\*(?![\w*])"#, "$1"),  // 斜体（* 包着的，转义的 \* 不算；_ 包着的不动，免得拆了 snake_case）
        (#"`([^`]*)`"#, "$1"),                               // 行内代码
        (#"\\([\\`*_{}\[\]()#+\-.!|>~])"#, "$1"),            // 转义
    ]

    private static func line(_ line: String) -> String {
        var out = line
        for rule in rules {
            out = out.replacingOccurrences(of: rule.pattern, with: rule.template, options: .regularExpression)
        }
        return out.trimmingCharacters(in: .whitespaces)
    }
}
