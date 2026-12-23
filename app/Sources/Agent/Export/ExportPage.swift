import Foundation

// 「另存为 HTML」导出的那一页（媒体下载第 04 张）：一个文件，样式写在里面，图片视频指着旁边的 图片/、视频/，拿不到的指着原网站。
// 开头是谁写的（X 是作者；公众号是「公众号 · 署名」，公众号这条线第 13 张）、发布和保存的时间、原帖（公众号叫原文）链接，下面是 内容.md 排出来的正文（MarkdownHTML）。只有浅色一套：导出的文件拿去哪儿看都一样。
// 颜色、字体、字号、间距、圆角、正文宽都照 DESIGN.md 的令牌抄（web/src/styles/tokens.css 里同名的值），样式里只引用它们；
// 令牌改了，检查（ExportTests）会说这里也要改。
enum ExportPage {
    /// 抄过来的令牌：名字 → 值，和 tokens.css 里的一样
    static let tokens: [(name: String, value: String)] = [
        ("--font-sans", #"-apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", "Helvetica Neue", sans-serif"#),
        ("--font-mono", #"ui-monospace, "SF Mono", Menlo, monospace"#),
        ("--type-caption", "400 12px/16px var(--font-sans)"),
        ("--type-body", "400 15px/24px var(--font-sans)"),
        ("--type-body-strong", "600 15px/22px var(--font-sans)"),
        ("--type-title-sm", "600 17px/24px var(--font-sans)"),
        ("--type-title", "600 20px/28px var(--font-sans)"),
        ("--type-mono", "400 12px/18px var(--font-mono)"),
        ("--c-text", "#1D1D1F"),
        ("--c-text-2", "#6E6E73"),
        ("--c-accent", "#0087FF"),
        ("--c-fill", "rgba(118, 118, 128, .1)"),
        ("--c-hairline", "rgba(0, 0, 0, .08)"),
        ("--c-code-bg", "#1C1C1E"),
        ("--c-code-text", "#E5E5EA"),
        ("--paper-white", "#FFFFFF"),
        ("--line-box", "1px"),
        ("--sp-4", "4px"),
        ("--sp-8", "8px"),
        ("--sp-12", "12px"),
        ("--sp-16", "16px"),
        ("--sp-20", "20px"),
        ("--sp-24", "24px"),
        ("--sp-32", "32px"),
        ("--sp-48", "48px"),
        ("--r-xs", "4px"),
        ("--r-row", "8px"),
        ("--r-float", "12px"),
        ("--detail-read-w", "640px"),
    ]

    static func html(title: String, markdown: String) -> String {
        let document = MarkdownHTML.render(markdown)
        var head = ""
        let properties = Dictionary(document.properties.map { ($0.name, $0.value) }, uniquingKeysWith: { first, _ in first })
        if let author = byline(properties), !author.isEmpty { head += "<p class=\"who\">\(MarkdownHTML.escape(author))</p>\n" }
        let times = [("发布", properties["发布"]), ("保存", properties["保存"])].compactMap { name, value in
            value.flatMap { $0.isEmpty ? nil : "\(name) \(MarkdownHTML.escape($0))" }
        }
        var meta = times
        if let link = properties["链接"], link.hasPrefix("http") {
            let source = properties["来源"] ?? "原网站"
            let original = source == "公众号" ? "原文" : "原帖"
            meta.append("<a href=\"\(MarkdownHTML.escape(link))\">在 \(MarkdownHTML.escape(source)) 上看\(original)</a>")
        }
        if !meta.isEmpty { head += "<p class=\"meta\">\(meta.joined(separator: " · "))</p>\n" }
        let variables = tokens.map { "  \($0.name): \($0.value);" }.joined(separator: "\n")
        return """
        <!doctype html>
        <html lang="zh-CN">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>\(MarkdownHTML.escape(title))</title>
        <style>
        :root {
        \(variables)
        }
        \(style)
        </style>
        </head>
        <body>
        <article>
        <header>
        \(head)</header>
        \(document.body)</article>
        </body>
        </html>

        """
    }

    /// 开头写谁：X 的 内容.md 有「作者」；公众号的有「公众号」和「署名」（署名可以没有），写成「公众号 · 署名」
    private static func byline(_ properties: [String: String]) -> String? {
        guard let account = properties["公众号"], !account.isEmpty else { return properties["作者"] }
        guard let signed = properties["署名"], !signed.isEmpty else { return account }
        return "\(account) · \(signed)"
    }

    private static let style = """
    * { box-sizing: border-box; }
    html { -webkit-text-size-adjust: 100%; }
    body { margin: 0; padding: var(--sp-48) var(--sp-16); background: var(--paper-white); color: var(--c-text); font: var(--type-body); }
    article { max-width: var(--detail-read-w); margin: 0 auto; overflow-wrap: anywhere; }
    header { margin-bottom: var(--sp-24); padding-bottom: var(--sp-16); border-bottom: var(--line-box) solid var(--c-hairline); }
    .who { margin: 0; font: var(--type-title-sm); }
    .meta { margin: var(--sp-4) 0 0; font: var(--type-caption); color: var(--c-text-2); }
    p { margin: 0 0 var(--sp-12); }
    h1 { margin: var(--sp-24) 0 var(--sp-12); font: var(--type-title); }
    h2 { margin: var(--sp-32) 0 var(--sp-12); padding-top: var(--sp-16); border-top: var(--line-box) solid var(--c-hairline); font: var(--type-title-sm); }
    h3, h4, h5, h6 { margin: var(--sp-20) 0 var(--sp-8); font: var(--type-body-strong); }
    a { color: var(--c-accent); text-decoration: none; }
    a:hover { text-decoration: underline; }
    strong { font-weight: 600; }
    figure { margin: var(--sp-12) 0; }
    img, video { display: block; max-width: 100%; height: auto; border-radius: var(--r-float); background: var(--c-fill); }
    blockquote { margin: var(--sp-12) 0; padding: var(--sp-12) var(--sp-16); border-radius: var(--r-row); background: var(--c-fill); }
    blockquote > :last-child, li > :last-child { margin-bottom: 0; }
    ul, ol { margin: 0 0 var(--sp-12); padding-left: var(--sp-20); }
    li { margin: var(--sp-8) 0; }
    li > p { margin-bottom: var(--sp-4); }
    code { padding: 0 var(--sp-4); border-radius: var(--r-xs); background: var(--c-fill); font: var(--type-mono); }
    pre { margin: var(--sp-12) 0; padding: var(--sp-12) var(--sp-16); overflow-x: auto; border-radius: var(--r-row); background: var(--c-code-bg); color: var(--c-code-text); }
    pre code { padding: 0; background: none; color: inherit; }
    hr { margin: var(--sp-24) 0; border: 0; border-top: var(--line-box) solid var(--c-hairline); }
    """
}
