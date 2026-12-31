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

    /// page 是问话里写着名字的那一页
    static func found(_ kept: Search, _ known: Knowledge.Found?, _ prompts: PromptHits = .init(), page: ReaderTools.Glance? = nil, timeZone: TimeZone,
                      source: (String) -> String) -> String {
        var parts: [String] = [], known = known
        if page?.bare != true, let struck = known.map(struck), !struck.isEmpty {
            parts.append("## 问到的这一句，现在不算数了\n\n" + struck.map(said).joined(separator: "\n"))
            known?.claims.removeAll { one in struck.contains { $0.id == one.id || $0.struck?.now?.id == one.id } }
        }
        if let page {
            let more = page.next > 0 ? "\n\n（这一页还有 \(page.left) 个字：read 的 id 写 \(page.id)、from 写 \(page.next) 接着读）" : ""
            parts.append(page.text + more + "\n\n---")
            known?.topics.removeAll { $0.id == page.id }
            known?.claims.removeAll { page.text.contains($0.text) }
        }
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

    /// 问话正好说中的、已经划掉了的：排在最前几样里，又比换成它的那一句更像。说不准是不是在讲这件事的不算
    static func struck(_ known: Knowledge.Found) -> [Knowledge.Found.ClaimHit] {
        guard known.near != true else { return [] }
        return known.claims.prefix(3).enumerated().filter { at, one in
            guard let struck = one.struck else { return false }
            return !known.claims.prefix(at).contains { $0.id == struck.now?.id }
        }.map(\.element)
    }

    /// 搜到的一句说法。不算数了的，写明怎么不算的、现在看哪一句
    private static func said(_ one: Knowledge.Found.ClaimHit) -> String {
        let place = "在主题「\(one.topic.name)」，编号 \(one.topic.id)"
        guard let struck = one.struck else { return "- 〔\(name(one.mark))〕\(one.text)　\(place)" }
        let notes = [struck.until.map { "到 \($0) 为止" } ?? "", struck.why].filter { !$0.isEmpty }
        let now = struck.now.map { (struck.state == .changed ? "换成了：" : "现在看：") + "〔\(name($0.mark))〕\($0.text)" }
        return "- 〔\(name(struck.state))，别当成现在的说〕\(one.text)" + (notes.isEmpty ? "" : "（\(notes.joined(separator: "；"))）") + "　\(place)"
            + (now.map { "\n  " + $0 } ?? "")
    }

    private static func notes(_ known: Knowledge.Found) -> String {
        var lines = ["## 知识库"] + (known.near == true ? ["", close] : [])
        let topics = known.topics.prefix(ReaderTools.notes).map { one in
            "- \(one.name)（\((one.path.map(\.name)).joined(separator: " › "))）\(one.line.map { "：" + $0 } ?? "")　编号 \(one.id)"
        }
        if !topics.isEmpty { lines += ["", "主题："] + topics }
        let claims = known.claims.prefix(ReaderTools.notes).map(said)
        if !claims.isEmpty { lines += ["", "说法："] + claims }
        let entries = known.entries.prefix(ReaderTools.notes).map { "- \($0.title)（\($0.direction.name)）：\($0.summary)　编号 \($0.id)" }
        if !entries.isEmpty { lines += ["", "条目："] + entries }
        return lines.joined(separator: "\n")
    }

    private static func line(_ kept: Kept, _ timeZone: TimeZone, _ source: (String) -> String) -> String {
        let item = kept.item
        let title = item.lead.split(separator: "\n").first.map { String($0.prefix(80)) } ?? "没有标题"
        let passage = kept.passage.map { flat($0, found) } ?? flat(item.summary ?? item.lead)
        // 没写哪天发的，收藏里记的是存下、重新抓取的那一刻：不拿它冒充，旧文章会看着像新的
        let sent = KnowledgeStore.published(item.publishedAt, saved: item.savedAt).map { "发布 " + LocalTime.day($0, timeZone) } ?? "没写日子"
        var lines = ["### \(title)", facts([source(item.source), item.authorName, sent, "存于 " + LocalTime.day(item.savedAt, timeZone)])]
        if !passage.isEmpty, passage != title { lines.append(passage) }
        if let review = kept.review, let text = review.verdict { lines.append("能信多少：" + verdict(text, review.why)) }
        lines.append(origin(item.url, title))
        lines.append(item.sourceId.map { "编号 \(item.source)/\($0)" } ?? "（只存了链接，还没有内容）")
        return lines.joined(separator: "\n")
    }

    static func flat(_ text: String, _ most: Int = brief) -> String {
        let one = text.split(whereSeparator: \.isNewline).joined(separator: " ")
        return one.count > most ? one.prefix(most) + "…" : one
    }

    static func facts(_ parts: [String]) -> String { parts.filter { !$0.isEmpty }.joined(separator: " · ") }

    /// 出自哪里。自己存的文件没有网址，写它叫什么（不知道叫什么的不写），不写内部的编号
    static func origin(_ url: String, _ title: String? = nil) -> String {
        url.hasPrefix(LocalFileRecord.scheme) ? "自己存的文件" + (title.map { "《\(flat($0, 80))》" } ?? "") : url
    }

    // MARK: - 一个条目

    static func entry(_ entry: Knowledge.Entry, _ review: Knowledge.Original.One?, timeZone: TimeZone) -> String {
        let item = entry.item
        var parts = ["# \(entry.title)", entry.summary,
                     "拆自 \(facts([item.author, "存于 " + LocalTime.day(item.savedAt, timeZone), origin(item.url, item.title)]))　编号 \(item.key)"]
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
