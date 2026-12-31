import Foundation
import Shared

// 助手和用户说过的话（AssistantRecords）。写了要让窗口知道的，推送里说一声（ChangeFeed.recordAssistant）。
extension Library {
    /// 现在这段聊天：要点、要点以后的原话都在里面
    func assistantTalk() throws -> AssistantRecords.Talk? { try database.assistant.current() }

    /// all 是连要点管着的那些原话也要（给窗口看的）；不写只要要点以后的
    func assistantLines(of talk: Int64, all: Bool = false) throws -> [AssistantRecords.Line] {
        try database.assistant.lines(of: talk, after: all ? 0 : database.assistant.talk(talk)?.through ?? 0)
    }

    func assistantLine(_ id: Int64) throws -> AssistantRecords.Line? { try database.assistant.line(id) }

    /// 用户说了一句：接在现在这段后面，还没有就开一段
    func hearAssistant(_ said: String, _ place: AssistantAPI.Place? = nil, notes: [AssistantAPI.Note] = []) throws -> AssistantRecords.Line {
        let seen = (try deedsHeard() + [try place.flatMap(described), try sheetNamed(in: said, place)].compactMap(\.self)).joined(separator: "；")
        let place = seen.isEmpty ? nil : seen, notes = try heard(notes), line = try database.together {
            let talk = try database.assistant.current() ?? database.assistant.begin(at: now())
            return try database.assistant.add(said, place: place, notes: notes, to: talk.id, at: now())
        }
        changes.recordAssistant()
        return line
    }

    func endAssistantLine(_ id: Int64, _ state: AssistantRecords.State, answer: String, problem: String? = nil) throws {
        try database.assistant.end(id, state, answer: answer, problem: problem, at: now())
        changes.recordAssistant()
    }

    func noteAssistant(_ round: AssistantRecords.Round, in talk: Int64) throws { try database.assistant.note(round, in: talk, at: now()) }

    func setAssistantGist(_ gist: String, through line: Int64, of talk: Int64) throws { try database.assistant.setGist(gist, through: line, of: talk) }

    /// 答这几句时看过哪几样，照现在的标题。后来删了的、标了「不给其他 AI 看」的不再提
    func assistantSeen(for lines: [Int64]) throws -> [Int64: [AssistantHands.Seen]] {
        let seen = try database.assistant.seen(for: lines)
        let titles = Dictionary(uniqueKeysWithValues: try assistantRefs(seen.values.flatMap { $0.map(\.key) }).map { ($0.key, $0.title) })
        return seen.mapValues { $0.compactMap { one in titles[one.key].map { .init(key: one.key, title: $0) } } }
    }

    /// 这几个编号现在各是什么，照给的先后。删了的、标了「不给其他 AI 看」的不回
    func assistantRefs(_ keys: [String]) throws -> [AssistantAPI.Ref] {
        var had: Set<String> = []
        let gate = keys.contains { !$0.contains("/") && ["n", "e"].contains($0.prefix(1)) } ? try knowledge.readerGate() : ReaderGate()
        return try keys.filter { had.insert($0).inserted }.compactMap { key -> AssistantAPI.Ref? in
            if key.contains("/") {
                guard let id = try extractItem(key), try database.marks.states([id])[id]?.withheld == false,
                      let item = try lookup([id]).first else { return nil }
                return .init(key: key, kind: .item, title: KnowledgeStore.title(item.lead), id: id, author: item.authorName, source: item.source)
            }
            switch key.first {
            case "n":
                // 合并过的主题认它现在在的那一处
                guard let home = try knowledge.home(key), !gate.hidden.contains(home), let spot = try knowledge.shape[home] else { return nil }
                return .init(key: key, kind: .topic, title: spot.name)
            case "e":
                guard !gate.entries.contains(key), let entry = try? knowledge.entry(key) else { return nil }
                return .init(key: key, kind: .entry, title: entry.title)
            case "p":
                guard let id = Int64(key.dropFirst()), let one = try? promptForReader(id).hit.prompt else { return nil }
                return .init(key: key, kind: .prompt, title: one.title, id: id)
            case "r":
                guard let id = Int64(key.dropFirst()), let title = try database.reports.titles([id])[id] else { return nil }
                return .init(key: key, kind: .report, title: title, id: id)
            case "b":
                guard let id = Int64(key.dropFirst()), let batch = try database.edits.batch(id) else { return nil }
                return .init(key: key, kind: .edit, title: batch.title, id: id)
            case "w":
                guard let id = WebPageRecords.number(key), let page = try database.webPages.page(id) else { return nil }
                return .init(key: key, kind: .web, title: page.title, author: page.site, url: page.url)
            default: return nil
            }
        }
    }

    /// 答里照抄的原话回原文里核对：对得上的换成原文里那一句，对不上的只留编号，点了照样打开那一条；没有这一条的整个去掉；去掉记号读不通的补上原话（ReportGap）。
    /// 编号直接写在话里的（「x/123」）换成记号：用户不认得编号。「照 b6 改了」这种不带斜杠的，这一句里给过它的才认，换成名字；网页看过的都认。
    /// web 是网页的编号和上面的字：网页不存正文，看过的那会儿才对得了
    func checkedCites(in answer: String, seen: [AssistantHands.Seen] = [], web: [String: String] = [:]) throws -> String {
        let real = Set(try assistantRefs(answer.matches(of: AssistantCites.loose).map { String($0.output.key) }).map(\.key))
        let pages = try assistantRefs(web.keys.sorted()).map { ($0.key, $0.title) }, marked = Set(AssistantCites.all(in: answer).map(\.key))
        let names = Dictionary(seen.map { ($0.key, $0.title) } + pages, uniquingKeysWith: { a, _ in a })
        let answer = AssistantCites.outside(AssistantCites.titled(answer, names)) { text in
            text.replacing(AssistantCites.loose) { match in
                let key = String(match.output.key)
                return real.contains(key) ? AssistantCites.Cite(key: key).mark : String(match.output.0)
            }.replacing(AssistantCites.short) { match in
                let key = String(match.output.key)
                guard let name = names[key] else { return String(match.output.0) }
                // 网页的带上记号，点得开
                return (name.contains("「") ? "《\(name)》" : "「\(name)」") + (web[key] == nil || marked.contains(key) ? "" : AssistantCites.Cite(key: key).mark)
            }
        }
        var texts: [String: QuoteFinder] = [:]
        let known = Set(try assistantRefs(AssistantCites.all(in: answer).map(\.key)).map(\.key))
        func checked(_ cite: AssistantCites.Cite) -> AssistantCites.Cite? {
            guard known.contains(cite.key) else { return nil }
            guard let quote = cite.quote else { return .init(key: cite.key) }
            if let page = web[cite.key] { return .init(key: cite.key, quote: QuoteFinder(page).exact(quote)?.text) }
            guard cite.key.contains("/") else { return .init(key: cite.key) }
            if texts[cite.key] == nil { texts[cite.key] = (try? knowledgeText(of: cite.key)).map { QuoteFinder($0.text) } }
            return .init(key: cite.key, quote: texts[cite.key]?.exact(quote)?.text)
        }
        // 没有的那几个连前面的空格一起去掉，再补上去掉记号就读不通的地方
        return ReportGap.told(AssistantCites.replaced(answer) { checked($0)?.mark ?? "\u{2}" }.replacing(/[ ]*\u{2}/, with: ""))
    }

    /// 没开着单子、话里说到「单子」的：说的多半是每日检查那张。这句接在「他」后面
    private func sheetNamed(in said: String, _ place: AssistantAPI.Place?) throws -> String? {
        guard said.contains(/单子|每日检查/), let sheet = try database.edits.sheet(), place?.edit != sheet, try !waiting(on: sheet).isEmpty,
              let ref = try assistantRefs(["b\(sheet)"]).first else { return nil }
        return "没有开着单子；每日检查的单子是 \(ref.key)\(try untouched(ref))"
    }

    /// 每日检查的单子：列着的还没动。不说清楚，他叫「剩下的都改了」，它改一条就说全改好了
    private func untouched(_ ref: AssistantAPI.Ref) throws -> String {
        guard ref.kind == .edit, let batch = ref.id, try database.edits.batch(batch)?.kind == .check else { return "" }
        let left = try waiting(on: batch).count
        guard left > 0 else { return "，单子上的都处理过了" }
        return "，单子上还有 \(left) 处没有改，等他点头。他叫你都改的，写 {\"do\":[{\"redo\":\"\(ref.key)\"}]}；只改几处、要改成别的样子的，先 read \(ref.key)"
    }

    /// 他正看着什么，写成一句话给助手。标了「不给其他 AI 看」的不说是哪一条
    private func described(_ place: AssistantAPI.Place) throws -> String? {
        var parts: [String] = [], hidden = false
        func named(_ ids: [Int64], _ what: String) throws {
            let refs = try assistantRefs(try lookup(ids).compactMap { item in item.sourceId.map { "\(item.source)/\($0)" } })
            if !refs.isEmpty { parts.append(what + refs.map { "\($0.key)《\($0.title)》" }.joined(separator: "、")) }
            guard refs.count < ids.count else { return }
            hidden = true
            parts.append("\(ids.count - refs.count) 条标了不给 AI 看的收藏")
        }
        if let page = place.page { parts.append("在「\(page.prefix(40))」这一页") }
        if let item = place.item { try named([item], "开着收藏 ") }
        for (key, what) in [(place.topic, KnownSpot.opened), (place.prompt.map { "p\($0)" }, "开着提示词 "), (place.report.map { "r\($0)" }, "开着报告 "),
                            (place.edit.map { "b\($0)" }, "开着你改过的一批 ")] {
            if let ref = try key.flatMap({ try assistantRefs([$0]).first }) { parts.append("\(what)\(ref.key)《\(ref.title)》\(try untouched(ref))") }
        }
        if let topic = place.topic, let claim = place.claim, let said = try saying(claim, on: topic) { parts.append("\(KnownSpot.picked)\(claim)：「\(said)」") }
        if let picked = place.picked, !picked.isEmpty { try named(Array(picked.prefix(50)), "选中了 \(picked.count) 条收藏：") }
        // 选中的字可能就在不给看的那条里：跟着不说
        if !hidden, let quote = place.quote?.trimmingCharacters(in: .whitespacesAndNewlines), !quote.isEmpty {
            if place.report != nil, let passage = place.passage, !passage.isEmpty { parts.append(PickedWords.from(passage)) }
            parts.append(PickedWords.note(quote))
        }
        return parts.isEmpty ? nil : parts.joined(separator: "；")
    }

    func closeAssistantTalk() throws {
        try database.assistant.close(at: now())
        changes.recordAssistant()
    }

    func closedAssistantTalks() throws -> [AssistantAPI.Closed] {
        try database.assistant.closed(most: AssistantAPI.mostPast, opener: AssistantAPI.longestOpener)
    }

    /// 没有那一段回 false，什么都不动
    func reopenAssistantTalk(_ id: Int64) throws -> Bool {
        guard try database.assistant.talk(id) != nil else { return false }
        try database.together { try database.assistant.reopen(id, at: now()) }
        changes.recordAssistant()
        return true
    }
}

/// 附注最后写着的、他选中的那段字：怎么写进去，怎么认回来给窗口看
enum PickedWords {
    static let lead = "选中了这段字：「", longest = 500
    /// 太长的掐中间：头尾都在，选到哪为止看得出来
    static func note(_ quote: String) -> String {
        "\(lead)\(quote.count > longest ? "\(quote.prefix(longest - 60))……\(quote.suffix(58))" : quote)」"
    }

    private static let start = "在报告的这一段里：「", end = "……」；"
    /// 选中的字在报告的哪一段：写在选中的字前面
    static func from(_ passage: String) -> String { "\(start)\(oneLine(passage).prefix(60))……」" }
    static func passage(in place: String?) -> String? {
        guard let place, let start = place.range(of: start), let end = place.range(of: end, range: start.upperBound..<place.endIndex) else { return nil }
        return String(place[start.upperBound..<end.lowerBound])
    }
    private static func oneLine(_ text: String) -> String { text.split(whereSeparator: \.isWhitespace).joined(separator: " ") }

    static func read(in place: String?) -> String? {
        guard let place, place.hasSuffix("」"), let lead = place.range(of: lead) else { return nil }
        return String(place[lead.upperBound...].dropLast())
    }
}
