import Foundation
import Shared

// 给其他 AI 的字里，讲能不能信的那几段（知识库第 16 张）：一条收藏前面的总评和有问题的几句，一个主题引的每条收藏能信多少，
// 查证时翻过的几处是原始出处还是第三方。没查证过的不写，ReaderTools.guide 里说了没写就是还没查。
extension ReaderPages {
    /// 大体可信。照着做没问题
    static func verdict(_ text: String, _ why: String?) -> String { [text, why ?? ""].filter { !$0.isEmpty }.joined(separator: "。") }

    // MARK: - 一条收藏

    /// 读原文以前先看的：总评、有问题的几句、别的各几句、写进了哪些主题。一句都没写进知识库的是 nil
    static func judged(_ page: Knowledge.Original) -> String? {
        let reviews = page.entries.filter { $0.verdict != nil }
        guard !reviews.isEmpty || !page.notes.isEmpty else { return nil }
        var parts = ["## 这条收藏能信多少"]
        switch reviews.count {
        case 0: parts.append("还没有总评，只有写进知识库的几句。")
        case 1: parts.append(verdict(reviews[0].verdict ?? "", reviews[0].why))
        default: parts.append(reviews.map { "- 「\($0.title)」：" + verdict($0.verdict ?? "", $0.why) }.joined(separator: "\n"))
        }
        let doubtful = page.notes.filter(\.mark.isDoubtful), rest = Dictionary(grouping: page.notes.filter { !$0.mark.isDoubtful }, by: \.mark)
        if !doubtful.isEmpty { parts.append("有问题的几句：\n" + doubtful.map(doubt).joined(separator: "\n")) }
        let counts = Knowledge.Standing.allCases.compactMap { mark in rest[mark].map { "\(mark.name) \($0.count) 句" } }
        if !counts.isEmpty { parts.append((doubtful.isEmpty ? "写进知识库的几句：" : "别的几句：") + counts.joined(separator: "，")) }
        var seen: Set<String> = []
        let topics = page.notes.map(\.topic).filter { seen.insert($0.id).inserted }
        if !topics.isEmpty { parts.append("写进了主题：" + topics.map { "「\($0.name)」编号 \($0.id)" }.joined(separator: "，") + "。每句凭什么，读主题看") }
        return parts.joined(separator: "\n\n")
    }

    /// - 〔有遗漏〕「水温提两三度味道更厚」：没说是浅烘的豆子　在主题「手冲咖啡发酸」，编号 n…
    private static func doubt(_ note: Knowledge.Original.Note) -> String {
        let quote = note.quotes.isEmpty ? note.text : note.quotes.joined(separator: "……"), why = note.why.isEmpty ? "" : "：" + note.why
        return "- 〔\(note.mark.name)〕「\(line(quote))」\(why)　在主题「\(note.topic.name)」，编号 \(note.topic.id)"
    }

    private static func line(_ text: String) -> String { text.split(whereSeparator: \.isNewline).joined(separator: " ") }

    // MARK: - 一个主题

    /// 引的几条收藏各能信多少，照头一回引到的先后
    static func verdicts(_ topic: Knowledge.Topic) -> String? {
        guard let verdicts = topic.verdicts, !verdicts.isEmpty else { return nil }
        let authors = Dictionary(topic.sources.map { ($0.key, $0.author) }, uniquingKeysWith: { a, _ in a })
        return "## 这几条收藏能信多少\n\n" + verdicts.map { one in
            let author = authors[one.item].flatMap { $0.isEmpty ? nil : $0 + "，" } ?? ""
            return "- \(author)编号 \(one.item)：\(verdict(one.text, one.why))"
        }.joined(separator: "\n")
    }

    /// 查证 · 原始出处「某某官网」（2026-12-20）：它是怎么说的　网址。以前查的没记是哪种，只写日子
    static func check(_ one: Knowledge.Check) -> String {
        let role = switch one.role {
        case .origin: " · 原始出处"
        case .third: " · 第三方"
        case nil: ""
        }
        return "查证\(role)\(one.name.map { "「\($0)」" } ?? "")（\(one.on)）：\(one.says)　\(one.url)"
    }

    /// 他那句差在哪，接在原话后面：，有遗漏：没说是浅烘的豆子
    static func fault(_ support: Knowledge.Support) -> String {
        guard let fault = support.fault else { return "" }
        return "，" + fault.name + (support.note.flatMap { $0.isEmpty ? nil : "：" + $0 } ?? "")
    }
}

private extension Knowledge.Standing {
    var name: String { Knowledge.Mark(rawValue: rawValue).map(ReaderPages.name) ?? Knowledge.Fault(rawValue: rawValue)?.name ?? "" }

    /// 引用时要一起讲清楚的
    var isDoubtful: Bool {
        switch self {
        case .disputed, .wrong, .missing, .outdated: true
        case .confirmed, .single, .opinion: false
        }
    }
}
