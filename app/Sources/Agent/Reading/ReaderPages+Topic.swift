import Foundation
import Shared

// 给其他 AI 看的一个主题。先后照问的时候用得上的来（知识库第 37 张）：怎么选、哪些话信不得、还缺什么，一节节现在算数的，划掉了的，
// 还没写进来的几条收藏；凭什么、哪天变的另列在后面。一回读不完全文的，头几行就是最用得上的。
extension ReaderPages {
    /// 写成的字，和里头几处从第几个字起
    struct Page: Sendable {
        var text: String
        /// 一共几条说法；一节节正文从哪儿起：前头「结论」里标着的说法只是提到，不算给过
        var claims = 0
        var body = 0
        /// 问一句话先给到这儿：后面是凭什么、哪天变的
        var core = 0
    }

    /// 提到它、没写进这一页的几条收藏；more 是还有没列的
    typealias Mentions = (items: [WindowAPI.Item], more: Bool)

    static func topic(_ topic: Knowledge.Topic, beside: Mentions = ([], false), timeZone: TimeZone) -> Page {
        let sources = Dictionary(topic.sources.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        let numbers = Dictionary(topic.claims.enumerated().map { ($1.id, $0 + 1) }, uniquingKeysWith: { a, _ in a })
        // 不装说法的「结论」「常见误解」排在最前头
        let filled = Set(topic.claims.map(\.facet)), front = [KnowledgePage.verdict, KnowledgePage.myths].compactMap { name in
            topic.facets.first { $0.name == name && !filled.contains($0.id) }
        }
        let leading = Set(front.map(\.id)), rest = topic.facets.filter { !leading.contains($0.id) }
        // 正文里没讲着的也列成一行：不列，它就只在后面「凭什么」里，看一眼看不到
        let bare = Set(topic.facets.filter { KnowledgePage.sections.contains($0.name) && !filled.contains($0.id) }.map(\.id))
        let told = Set(topic.paragraphs.filter { one in one.facet.map { !bare.contains($0) } ?? true }.flatMap { KnowledgePage.cited($0.text) })
        let listed = Set(topic.claims.filter { $0.row == true || !told.contains($0.id) }.map(\.id))
        func section(_ facet: Knowledge.Facet) -> String {
            let written = topic.paragraphs.filter { $0.facet == facet.id }, rows = topic.claims.filter { $0.facet == facet.id && listed.contains($0.id) }
            guard !(written.isEmpty && rows.isEmpty) else { return "" }
            let brief = rows.isEmpty ? [] : [facet.line ?? ""], isFront = leading.contains(facet.id)
            let told = written.flatMap { one in (isFront ? [made(one)] : []) + [numbered(one.text, topic.claims, numbers)] }
            let body = [rows.map { row($0, numbers) }.joined(separator: "\n")]
            return (["## \(facet.name)"] + brief + told + body).filter { !$0.isEmpty }.joined(separator: "\n\n")
        }
        let head = ["# \(topic.name)", "编号 \(topic.id)" + (topic.claims.isEmpty ? "" : " · 一共 \(topic.claims.count) 条说法"),
                    topic.path.map(\.name).joined(separator: " › "), around(topic), topic.line ?? ""] + front.map(section)
            + [topic.gaps.isEmpty ? "" : "## 还缺的\n\n" + topic.gaps.map { "- \($0.text)（\($0.why)）" }.joined(separator: "\n")]
        let body = rest.map(section) + topic.paragraphs.filter { $0.facet == nil }.map { numbered($0.text, topic.claims, numbers) }
            + [past(topic, numbers, sources), mentions(beside, timeZone)]
        var parts = [verdicts(topic) ?? ""]
        if !topic.claims.isEmpty {
            parts.append("## 每句说法凭什么")
            parts.append(topic.claims.enumerated().map { claim($1, $0 + 1, listed.contains($1.id), sources, timeZone) }.joined(separator: "\n"))
        }
        parts.append(changes(topic, numbers))
        if let uses = topic.uses { parts.append(Self.uses(uses)) }
        if !topic.related.isEmpty {
            parts.append("## 相关主题\n\n" + topic.related.map { "- \($0.topic.name)：\($0.why)　编号 \($0.topic.id)" }.joined(separator: "\n"))
        }
        func text(_ parts: [String]) -> String { parts.filter { !$0.isEmpty }.joined(separator: "\n\n") }
        return .init(text: text(head + body + parts), claims: topic.claims.count, body: text(head).count, core: text(head + body).count)
    }

    /// 还没写进来的几条：要不要去翻原文，看标题就知道
    private static func mentions(_ beside: Mentions, _ timeZone: TimeZone) -> String {
        guard !beside.items.isEmpty else { return "" }
        let lines = beside.items.map { one in
            let by = facts([one.authorName, "存于 " + LocalTime.day(one.savedAt, timeZone)])
            return "- \(KnowledgeStore.title(one.lead))　\(by)" + (one.sourceId.map { "　编号 \(one.source)/\($0)" } ?? "")
        }
        return "## 还有这几条收藏提到它，没进这一页\n\n" + (lines + (beside.more ? ["（还有没列的，用 search 找它的名字）"] : [])).joined(separator: "\n")
    }

    /// 别的叫法、归在哪一页下面、下面还有哪几页
    private static func around(_ topic: Knowledge.Topic) -> String {
        func named(_ all: [Knowledge.Ref]) -> String { all.map { "「\($0.name)」编号 \($0.id)" }.joined(separator: "，") }
        return [topic.aliases.map { "也叫：" + $0.joined(separator: "、") }, topic.above.map { "归在这一页下面：" + named($0) },
                topic.below.map { "下面还有：" + named($0.map { .init(id: $0.id, name: $0.name) }) }].compactMap { $0 }.joined(separator: "\n")
    }

    /// 「结论」「常见误解」不是哪条收藏的原话：写明是综合的、由哪几条得来
    private static func made(_ one: Knowledge.Paragraph) -> String {
        guard one.by == .ai else { return "（用户自己写的）" }
        return KnowledgePage.cited(one.text).isEmpty ? "（综合，未注明出处）" : "（综合：由每句后面标着的那几条说法得来，不是谁的原话）"
    }

    /// 一行一条说法，写整句：在窗口里跟着小名字看得懂的短句，单拿出来就不知道在说谁了
    private static func row(_ claim: Knowledge.Claim, _ numbers: [String: Int]) -> String {
        "- " + tag(claim, numbers) + claim.text + notes(claim, numbers)
    }

    private static func tag(_ claim: Knowledge.Claim, _ numbers: [String: Int]) -> String { "〔\(name(claim.mark))，说法 \(numbers[claim.id] ?? 0)〕" }

    /// （只在浅烘的时候；2026-08 起；说不准：两份数对不上）
    private static func notes(_ claim: Knowledge.Claim, _ numbers: [String: Int]) -> String {
        let newer = claim.newer.map { one in
            "用户自己定的，后来有收藏说得不一样" + (one.why.isEmpty ? "" : "：" + one.why) + (one.claim.flatMap { numbers[$0] }.map { "，见说法 \($0)" } ?? "")
        }
        let isOneDay = claim.since != nil && claim.since == claim.until
        let notes = [claim.holds.map { "只在：" + $0 }, claim.since.map { isOneDay ? $0 : $0 + " 起" }, claim.until.flatMap { isOneDay ? nil : "到 " + $0 },
                     claim.doubt.map { reason("说不准", $0) }, newer]
            .compactMap { $0 }
        return notes.isEmpty ? "" : "（" + notes.joined(separator: "；") + "）"
    }

    private static func reason(_ what: String, _ why: String) -> String { why.isEmpty ? what : what + "：" + why }

    // MARK: - 以前的

    /// 哪天发生了什么，最近的在前
    private static func changes(_ topic: Knowledge.Topic, _ numbers: [String: Int]) -> String {
        guard let moments = topic.timeline, !moments.isEmpty else { return "" }
        return "## 时间线\n\n" + moments.map { one in
            let claims = one.claims.compactMap { numbers[$0] }.map { "说法 \($0)" }.joined(separator: "、")
            return "- \(one.on)\(one.published == true ? "（发布）" : "")：\(one.text)" + (claims.isEmpty ? "" : "（\(claims)）")
        }.joined(separator: "\n")
    }

    /// 不算数了的几句，新划掉的在前。别当成现在的说
    private static func past(_ topic: Knowledge.Topic, _ numbers: [String: Int], _ sources: [String: Knowledge.Item]) -> String {
        guard let past = topic.past, !past.isEmpty else { return "" }
        return "## 以前的说法，现在不算数了\n\n" + past.map { one in
            let notes = [one.until.map { "到 \($0) 为止" } ?? "", one.why, one.became.flatMap { numbers[$0] }.map { "现在看说法 \($0)" } ?? ""].filter { !$0.isEmpty }
            let by = one.support.map { facts([sources[$0.item]?.author ?? "", "编号 " + $0.item]) } ?? ""
            return "- 〔\(name(one.state))〕\(one.text)" + (notes.isEmpty ? "" : "（\(notes.joined(separator: "；"))）") + (by.isEmpty ? "" : "　" + by)
        }.joined(separator: "\n")
    }

    static func name(_ state: Knowledge.Past.State) -> String {
        switch state {
        case .ended: "已过时"
        case .changed: "已改变"
        case .wrong: "有误"
        }
    }

    // MARK: - 小件

    /// 能直接拿去用的条目：全文照编号用 read 读
    private static func uses(_ groups: [Knowledge.Uses]) -> String {
        "## 相关资源\n\n" + groups.flatMap { group in
            group.rows.map { one in
                // 一起整理时写的那份没有自己的一页，正文跟着给
                guard KnowledgeID.kind(of: one.id) == .paragraph else {
                    return "- \(group.direction.name)「\(one.title)」：\(one.summary)\(one.take?.url.map { "　" + $0 } ?? "")　编号 \(one.id)"
                }
                return "- \(group.direction.name)「\(one.title)」：\(one.summary)\n\n```\n\(one.take?.text ?? "")\n```\n"
            }
        }.joined(separator: "\n")
    }

    /// 正文里的 [^s…] 换成「〔已证实，说法 3〕」：对方不用翻到下面就知道这句靠不靠得住
    private static func numbered(_ text: String, _ claims: [Knowledge.Claim], _ numbers: [String: Int]) -> String {
        claims.reduce(text) { text, one in
            text.replacingOccurrences(of: "[^\(one.id)]", with: "〔\(name(one.mark))，说法 \(numbers[one.id] ?? 0)〕")
        }
    }

    private static func claim(_ claim: Knowledge.Claim, _ number: Int, _ isListed: Bool, _ sources: [String: Knowledge.Item],
                              _ timeZone: TimeZone) -> String {
        // 正文里已经一行写着整句的，这里只写它的小名字
        let text = isListed ? "「\(claim.label ?? KnowledgeWording.head(of: claim.text))」" : claim.text + notes(claim, [:])
        var lines = ["\(number). 〔\(name(claim.mark))〕\(text)"]
        if !claim.why.isEmpty { lines.append("   凭什么：\(claim.why)") }
        // 说的是原来那句的，在上面「以前的说法」里
        for support in claim.supports where support.removed != true && support.was != true {
            let relation = switch support.relation {
            case .same: "同一说法"
            case .adds: "补充"
            case .against: "相反的说法"
            }
            let item = sources[support.item]
            let who = facts([item?.author ?? "", item.map { "存于 " + LocalTime.day($0.savedAt, timeZone) } ?? "", item.map { origin($0.url, $0.title) } ?? ""])
            let stake = support.stake.map { "（利害关系：\($0)）" } ?? "", quote = support.quotes.first.map { "原话「\($0.now ?? $0.text)」" } ?? support.text
            lines.append("   - \(relation)：\(quote)\(fault(support))\(stake)　\(who)　编号 \(support.item)")
        }
        lines += claim.checked.map { "   - " + check($0) }
        return lines.joined(separator: "\n")
    }
}
