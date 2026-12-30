import Foundation
import Shared

/// 报告另存的那份 MD（资料库的「报告」文件夹）：Obsidian、任何编辑器都打得开。出处写成脚注，图、视频照资料库里的路径连过去。
enum ReportFile {
    /// links 是写报告时记下的作者、网址；places 是图在资料库里的路径，或者原网站的地址
    static func page(_ row: ReportRecords.Row, _ report: ReportText, _ sources: [ReportAPI.Source], _ links: [String: ReportRecords.Source],
                     _ places: [String: String], _ timeZone: TimeZone) -> String {
        var notes: [AssistantCites.Cite] = []
        let titles = Dictionary(sources.map { ($0.key, $0.title) }, uniquingKeysWith: { a, _ in a })
        func number(_ cite: AssistantCites.Cite) -> Int {
            if let at = notes.firstIndex(of: cite) { return at + 1 }
            notes.append(cite)
            return notes.count
        }
        func words(_ text: String) -> String { AssistantCites.replaced(text) { "[^\(number($0))]" } }
        func shown(_ figure: ReportText.Figure) -> String {
            guard let place = places[figure.spot] else { return words(figure.text) }
            // 链接的字里不能有方括号：图下面的字连同出处另起一行
            let link = place.hasPrefix("http") ? place : "../" + place
            return "![](<\(link)>)" + (figure.text.isEmpty ? "" : "\n" + words(figure.text))
        }
        let body = report.blocks.map { block -> String in
            switch block {
            case .heading(let text): return "## " + text
            case .text(let text): return words(text)
            case .figures(let figures): return figures.map(shown).joined(separator: "\n\n")
            case .table(let head, let rows):
                return ([head, head.map { _ in "---" }] + rows).map { "| " + $0.map(words).joined(separator: " | ") + " |" }.joined(separator: "\n")
            case .list(let items, let ordered):
                return items.enumerated().map { index, item in
                    let lead = ordered ? "\(index + 1). " : "- ", pad = String(repeating: " ", count: lead.count)
                    let figures = item.figures.map { "\n\n" + pad + shown($0).replacingOccurrences(of: "\n", with: "\n" + pad) }.joined()
                    return lead + words(item.text) + figures + (figures.isEmpty ? "" : "\n")
                }.joined(separator: "\n")
            }
        }
        let head = ["---", "题目: \(FrontMatter.quoted(row.title))", "问的: \(FrontMatter.quoted(row.asked))", "写于: \(LocalTime.minute(row.beganAt, timeZone))",
                    "---", "", "# \(HTMLToMarkdown.escaped(row.title))"].joined(separator: "\n")
        let foot = notes.enumerated().map { index, cite in
            let link = links[cite.key], who = link?.author.map { $0 + "，" } ?? "", quote = cite.quote.map { "「\(HTMLToMarkdown.escaped(oneLine($0)))」" } ?? ""
            return "[^\(index + 1)]: \(HTMLToMarkdown.escaped(who + "《\(short(titles[cite.key] ?? link?.title ?? cite.key))》"))\(quote)"
                + (link?.url.map { " <\($0)>" } ?? "")
        }.joined(separator: "\n")
        return ([head] + body + (foot.isEmpty ? [] : [foot])).joined(separator: "\n\n") + "\n"
    }

    /// 推文的标题就是正文开头，照全了抄太长
    private static func short(_ title: String) -> String { title.count > 30 ? title.prefix(30) + "…" : title }

    private static func oneLine(_ text: String) -> String { text.split(whereSeparator: \.isNewline).joined(separator: " ") }
}
