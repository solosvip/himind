import Foundation
import Shared

// 给其他 AI 看的字（知识库第 07 张）：搜到了什么、一个主题、一个条目、知识树，都写成 MD。
// 每句说法带标记、凭什么、谁在哪天说的和网址，对方转述时有得可说。能不能信的那几段在 ReaderPages+Proof.swift，提示词在 ReaderPages+Prompts.swift。
enum ReaderPages {
    /// 搜到的一条收藏，和搜到的那一段
    struct Kept: Sendable {
        var item: WindowAPI.Item
        var passage: String?
        /// 查证过的：能信多少
        var review: Knowledge.Original.One?
    }

    /// 搜收藏搜到的
    struct Search: Sendable {
        var items: [Kept] = []
        /// 最像的也说不准是不是在讲这件事
        var near = false
        /// 一条够得上的都没有：查过几条、其中最新一条是哪天存的
        var looked: SemanticAPI.Looked?
        var newest: Date?
        /// 按意思找的还没好，这一回只有按字找到的
        var early = false
    }

    /// 没有搜到的那一段时，正文开头最多几个字；搜到的那一段最多几个字
    private static let brief = 300, found = 450

    static func name(_ mark: Knowledge.Mark) -> String { KnowledgeEditing.marks[mark] ?? "" }

    // MARK: - 搜到的

    static func found(_ kept: Search, _ known: Knowledge.Found?, _ prompts: PromptHits = .init(), timeZone: TimeZone, source: (String) -> String) -> String {
        var parts: [String] = []
        // 知识是从收藏里拆出来的：收藏里一条够得上的都没有，知识库里那几样又只是比较接近，不算找到
        if let known, !(known.topics.isEmpty && known.entries.isEmpty && known.claims.isEmpty), !(kept.looked != nil && known.near == true) {
            parts.append(notes(known))
        }
        if let prompts = Self.prompts(prompts) { parts.append(prompts) }
        if !kept.items.isEmpty {
            parts.append((["## 收藏"] + (kept.near ? [close] : []) + kept.items.map { line($0, timeZone, source) }).joined(separator: "\n\n"))
        }
        guard !parts.isEmpty else { return nothing(kept, timeZone) }
        return ((kept.early ? [early] : []) + parts).joined(separator: "\n\n")
    }

    static let close = "没有直接对得上的，下面几条比较接近。先看是不是在讲用户问的事，不是就说库里没有。"

    static let early = "按意思找的还没准备好，先列出按字找到的。要找用词不同的，过十来秒再问一次。"

    private static func nothing(_ kept: Search, _ timeZone: TimeZone) -> String {
        if kept.early { return "按字没有找到，按意思找的还没准备好。过十来秒再问一次；还是没有，就告诉用户库里没有。" }
        let again = "换一种说法再找一次；还是没有，就告诉用户库里没有。"
        guard let looked = kept.looked else { return "没有找到。" + again }
        guard looked.items + looked.left > 0 else { return "没有找到，这个范围里一条收藏都没有。" }
        let newest = kept.newest.map { "，最新一条存于 " + LocalTime.day($0, timeZone) } ?? ""
        let left = looked.left > 0 ? "；另有 \(looked.left) 条没有文字，或者还没处理完，没有查" : ""
        return "没有找到。查了 \(looked.items) 条收藏\(newest)\(left)。" + again
    }

    private static func notes(_ known: Knowledge.Found) -> String {
        var lines = ["## 知识库"] + (known.near == true ? ["", close] : [])
        let topics = known.topics.prefix(ReaderTools.notes).map { one in
            "- \(one.name)（\((one.path.map(\.name)).joined(separator: " › "))）\(one.line.map { "：" + $0 } ?? "")　编号 \(one.id)"
        }
        if !topics.isEmpty { lines += ["", "主题："] + topics }
        let claims = known.claims.prefix(ReaderTools.notes).map { "- 〔\(name($0.mark))〕\($0.text)　在主题「\($0.topic.name)」，编号 \($0.topic.id)" }
        if !claims.isEmpty { lines += ["", "说法："] + claims }
        let entries = known.entries.prefix(ReaderTools.notes).map { "- \($0.title)（\($0.direction.name)）：\($0.summary)　编号 \($0.id)" }
        if !entries.isEmpty { lines += ["", "条目："] + entries }
        return lines.joined(separator: "\n")
    }

    private static func line(_ kept: Kept, _ timeZone: TimeZone, _ source: (String) -> String) -> String {
        let item = kept.item
        let title = item.lead.split(separator: "\n").first.map { String($0.prefix(80)) } ?? "没有标题"
        let passage = kept.passage.map { flat($0, found) } ?? flat(item.summary ?? item.lead)
        var lines = ["### \(title)", facts([source(item.source), item.authorName, "发布 " + LocalTime.day(item.publishedAt, timeZone),
                                             "存于 " + LocalTime.day(item.savedAt, timeZone)])]
        if !passage.isEmpty, passage != title { lines.append(passage) }
        if let review = kept.review, let text = review.verdict { lines.append("能信多少：" + verdict(text, review.why)) }
        lines.append(item.url)
        lines.append(item.sourceId.map { "编号 \(item.source)/\($0)" } ?? "（只存了链接，还没有内容）")
        return lines.joined(separator: "\n")
    }

    static func flat(_ text: String, _ most: Int = brief) -> String {
        let one = text.split(whereSeparator: \.isNewline).joined(separator: " ")
        return one.count > most ? one.prefix(most) + "…" : one
    }

    static func facts(_ parts: [String]) -> String { parts.filter { !$0.isEmpty }.joined(separator: " · ") }

    // MARK: - 一个主题

    static func topic(_ topic: Knowledge.Topic, timeZone: TimeZone) -> String {
        let sources = Dictionary(topic.sources.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        let numbers = Dictionary(topic.claims.enumerated().map { ($1.id, $0 + 1) }, uniquingKeysWith: { a, _ in a })
        let facets = Dictionary(topic.facets.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        var parts = ["# \(topic.name)", topic.path.map(\.name).joined(separator: " › ")]
        if let line = topic.line { parts.append(line) }
        // 和窗口里一个先后：怎么选、哪些话信不得、还缺什么，再是一节节的正文。一回读不完全文的，头几行就是最用得上的
        let filled = Set(topic.claims.map(\.facet)), front = [KnowledgePage.verdict, KnowledgePage.myths]
        func written(_ paragraphs: [Knowledge.Paragraph]) -> [String] {
            var last: String?
            return paragraphs.flatMap { paragraph -> [String] in
                defer { last = paragraph.facet }
                let name = paragraph.facet == last ? nil : paragraph.facet.flatMap { facets[$0] }
                return (name.map { ["## \($0)"] } ?? []) + [numbered(paragraph.text, topic.claims, numbers)]
            }
        }
        let leading = front.flatMap { name in topic.paragraphs.filter { one in one.facet.map { facets[$0] == name && !filled.contains($0) } ?? false } }
        let ids = Set(leading.map(\.id))
        parts += written(leading)
        if !topic.gaps.isEmpty { parts.append("## 还缺的\n\n" + topic.gaps.map { "- \($0.text)（\($0.why)）" }.joined(separator: "\n")) }
        parts += written(topic.paragraphs.filter { !ids.contains($0.id) })
        if let verdicts = verdicts(topic) { parts.append(verdicts) }
        if !topic.claims.isEmpty {
            parts.append("## 每句说法凭什么")
            parts.append(topic.claims.enumerated().map { claim($1, $0 + 1, sources, timeZone) }.joined(separator: "\n"))
        }
        if let uses = topic.uses { parts.append(Self.uses(uses)) }
        if !topic.related.isEmpty {
            parts.append("## 相关主题\n\n" + topic.related.map { "- \($0.topic.name)：\($0.why)　编号 \($0.topic.id)" }.joined(separator: "\n"))
        }
        return parts.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    /// 能直接拿去用的条目：全文照编号用 read 读
    private static func uses(_ groups: [Knowledge.Uses]) -> String {
        "## 相关资源\n\n" + groups.flatMap { group in
            group.rows.map { one in "- \(group.direction.name)「\(one.title)」：\(one.summary)\(one.take?.url.map { "　" + $0 } ?? "")　编号 \(one.id)" }
        }.joined(separator: "\n")
    }

    /// 正文里的 [^s…] 换成「〔已证实，说法 3〕」：对方不用翻到下面就知道这句靠不靠得住
    private static func numbered(_ text: String, _ claims: [Knowledge.Claim], _ numbers: [String: Int]) -> String {
        claims.reduce(text) { text, one in
            text.replacingOccurrences(of: "[^\(one.id)]", with: "〔\(name(one.mark))，说法 \(numbers[one.id] ?? 0)〕")
        }
    }

    private static func claim(_ claim: Knowledge.Claim, _ number: Int, _ sources: [String: Knowledge.Item], _ timeZone: TimeZone) -> String {
        var lines = ["\(number). 〔\(name(claim.mark))〕\(claim.text)"]
        if !claim.why.isEmpty { lines.append("   凭什么：\(claim.why)") }
        for support in claim.supports where support.removed != true {
            let relation = switch support.relation {
            case .same: "同一说法"
            case .adds: "补充"
            case .against: "相反的说法"
            }
            let item = sources[support.item]
            let who = facts([item?.author ?? "", item.map { "存于 " + LocalTime.day($0.savedAt, timeZone) } ?? "", item?.url ?? ""])
            let stake = support.stake.map { "（利害关系：\($0)）" } ?? "", quote = support.quotes.first.map { "原话「\($0.now ?? $0.text)」" } ?? support.text
            lines.append("   - \(relation)：\(quote)\(fault(support))\(stake)　\(who)　编号 \(support.item)")
        }
        lines += claim.checked.map { "   - " + check($0) }
        return lines.joined(separator: "\n")
    }

    // MARK: - 一个条目

    static func entry(_ entry: Knowledge.Entry, _ review: Knowledge.Original.One?, timeZone: TimeZone) -> String {
        let item = entry.item
        var parts = ["# \(entry.title)", entry.summary,
                     "拆自 \(facts([item.author, "存于 " + LocalTime.day(item.savedAt, timeZone), item.url]))　编号 \(item.key)"]
        if let review, let text = review.verdict { parts.append("能信多少：" + verdict(text, review.why)) }
        if let stake = entry.stake { parts.append("利害关系：\(stake)") }
        if let idea = entry.idea { parts.append("状态：" + state(idea, timeZone)) }
        if !entry.fields.isEmpty { parts.append(entry.fields.map { "- \($0.name)：\($0.text)" }.joined(separator: "\n")) }
        if let take = entry.take?.text ?? entry.take?.url, !entry.body.contains(take) { parts.append(take) }
        parts.append(entry.body)
        if !entry.claims.isEmpty { parts.append("## 拆出的说法\n\n" + entry.claims.map(said).joined(separator: "\n")) }
        if !entry.quotes.isEmpty { parts.append("## 原话\n\n" + entry.quotes.map { "> \($0.now ?? $0.text)" }.joined(separator: "\n>\n")) }
        if !entry.topics.isEmpty { parts.append("## 所在主题\n\n" + entry.topics.map { "- \($0.name)　编号 \($0.id)" }.joined(separator: "\n")) }
        return parts.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    /// 条目里的一句，长进了哪个主题
    private static func said(_ one: Knowledge.Said) -> String {
        "- \(one.text)　" + (one.topic.map { "在主题「\($0.name)」，编号 \($0.id)" } ?? (one.state == .skipped ? "没有归入知识树" : "还没有归入知识树"))
    }

    /// 选题写没写过、还来不来得及
    private static func state(_ idea: Knowledge.Idea, _ timeZone: TimeZone) -> String {
        let at = idea.at.map { "（用户标记于 \(LocalTime.day($0, timeZone))）" } ?? ""
        return switch idea.state {
        case .written: "已写" + at + (idea.url.map { "，发布在 " + $0 } ?? "")
        case .passed: "已过时" + at
        case .unwritten: "未写" + (idea.due.map { "，写着最晚到 " + $0 } ?? "") + (idea.late == true ? "，那天已经过了，可能已过时" : "")
        }
    }

    // MARK: - 知识树

    static func tree(_ tree: Knowledge.Tree) -> String {
        guard tree.totals.topics > 0 else { return "知识库里还没有主题。用户的收藏照样能用 search 找。" }
        var lines = ["# 知识树", "", "\(tree.totals.topics) 个主题，拆自 \(tree.totals.items) 条收藏。", ""]
        func add(_ node: Knowledge.Node, _ depth: Int) {
            let indent = String(repeating: "  ", count: depth)
            lines.append("\(indent)- \(node.name)（\(node.topics) 个主题）")
            for child in node.children ?? [] where child.topics > 0 { add(child, depth + 1) }
            for leaf in node.list ?? [] { lines.append("\(indent)  - \(leaf.name)　编号 \(leaf.id)") }
        }
        for trunk in tree.trunks where trunk.topics > 0 { add(trunk, 0) }
        return lines.joined(separator: "\n")
    }
}
