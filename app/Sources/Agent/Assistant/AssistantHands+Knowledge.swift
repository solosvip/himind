import Foundation

// 助手读知识库的一页（助手第 08 张）：和给其他 AI 的是同一份字，每句另补上编号、页上写着的短句、是不是用户改过，要改哪一句照它认。
// 只有助手看得到这几样：别的 AI 改不了知识库。
extension AssistantHands {
    /// 知识库里的一页；不是一页的、同名的有几页的回 nil，照原来那样读
    func page(_ id: String) async throws -> (page: ReaderPages.Page, topic: Knowledge.Topic)? {
        var key = id
        if !KnowledgeID.isValid(id, .node) {
            guard !id.contains("/") else { return nil }
            let found = try await library.readerPages(named: id)
            guard found.count == 1 else { return nil }
            key = found[0].id
        }
        let topic = try await tools.gate(after: tools.finder.topic(key), ReaderGate.topic)
        return (ClaimMarks.marked(try await tools.page(key), topic, his: try await library.hisClaims(topic.claims)), topic)
    }

    /// 他在页上点着的那一句：写的什么、凭什么。头一回就给它，不用先把整页读一遍
    func proof(for place: String?) async -> String? {
        guard let spot = KnownSpot(place), spot.claim != nil else { return nil }
        return await proof(of: spot).map { "# 他点着的那一句，\($0)" }
    }

    /// 他标注的几处里，说的是知识库里哪一句的，各写的什么、凭什么
    func proofs(_ notes: [EditNote]) async -> [String] {
        var parts: [String] = []
        for one in (try? await library.notedSpots(notes)) ?? [] {
            if let proof = await proof(of: one.spot) { parts.append("# 标注的第 \(one.nth) 处，\(proof)") }
        }
        return parts
    }

    /// 照编号读一句：写的什么、凭什么，在哪一页
    func proof(of claim: String) async -> (text: String, topic: String)? {
        for page in (try? await library.withKnowledge({ try $0.pages(of: claim) })) ?? [] {
            if let proof = await proof(of: KnownSpot(topic: page, claim: claim)) { return (proof, page) }
        }
        return nil
    }

    private func proof(of spot: KnownSpot) async -> String? {
        guard let claim = spot.claim, let (page, topic) = try? await page(spot.topic),
              let number = topic.claims.firstIndex(where: { $0.id == claim }) else { return nil }
        return "在知识库「\(topic.name)」这一页（\(topic.id)）\n" + ClaimMarks.proof(of: number + 1, in: page.text)
    }
}

/// 用户说话时开着知识库的哪一页、点着哪一句：写在「他正看着什么」那句话里（Library.described），从那里认回来
struct KnownSpot: Equatable, Sendable {
    let topic: String
    var claim: String?

    static let opened = "开着知识库的 ", picked = "点着里面这一句 "

    init(topic: String, claim: String?) { (self.topic, self.claim) = (topic, claim) }

    init?(_ place: String?) {
        guard let place, let topic = place.firstMatch(of: /开着知识库的 (n[0-9a-z]{10})《/) else { return nil }
        self.topic = String(topic.output.1)
        claim = place.firstMatch(of: /点着里面这一句 (s[0-9a-z]{10})：/).map { String($0.output.1) }
    }
}

/// 给 AI 看的一页里，每句补上编号
enum ClaimMarks {
    static let hisOwn = "（下面这一段是用户自己写的，没有编号）"

    /// 编号写在有整句的地方：一行一句的写在那一行；只在正文里提到的，写在头一回提到的地方，再没有的写在「凭什么」里它的那一行。his 是用户自己改过的几句
    static func marked(_ page: ReaderPages.Page, _ topic: Knowledge.Topic, his: Set<String>) -> ReaderPages.Page {
        var left = Dictionary(uniqueKeysWithValues: topic.claims.enumerated().map { ($0 + 1, $1) })
        let rows = Set(page.text.matches(of: row).compactMap { Int($0.output.1) })
        // 他自己写的一段里也标着「说法 1」：不写明，容易当成那一句来改
        let own = topic.paragraphs.filter { $0.by == .user }.map { one in
            one.text.split(separator: "\n").map { $0.replacing(/\[\^s[0-9a-z]+\]/, with: "") }
        }
        let starts = Set(own.compactMap(\.first)), written = Set(own.joined())
        func noted(_ line: Substring) -> String {
            if let number = line.firstMatch(of: row).flatMap({ Int($0.output.1) }), let claim = left.removeValue(forKey: number) {
                let short = claim.short.map { "（页上写作：\($0)）" } ?? "", mine = his.contains(claim.id) ? "（用户改过）" : ""
                return coded(line, "，说法 \(number)〕", claim.id) + short + mine
            }
            if let number = line.prefixMatch(of: /([0-9]+)\. 〔[^〔〕]*〕/).flatMap({ Int($0.output.1) }), let claim = left.removeValue(forKey: number) {
                return coded(line, "〕", claim.id)
            }
            let bare = line.replacing(/〔[^〔〕]*说法 [0-9]+〕/, with: "")
            if written.contains(bare) { return (starts.contains(bare) ? hisOwn + "\n" : "") + line }
            return line.matches(of: mention).reduce(String(line)) { text, match in
                guard let number = Int(match.output.1), !rows.contains(number), let claim = left.removeValue(forKey: number) else { return text }
                return coded(text[...], "，说法 \(number)〕", claim.id)
            }
        }
        func whole(_ text: Substring) -> String { text.split(separator: "\n", omittingEmptySubsequences: false).map(noted).joined(separator: "\n") }
        // 正文从哪儿起要跟着挪：读到一半说「给了几条」照它数
        let head = whole(page.text.prefix(page.body)), body = whole(page.text.dropFirst(page.body))
        return .init(text: head + body, claims: page.claims, body: head.count, core: page.core)
    }

    private static var row: Regex<(Substring, Substring)> { /(?m)^- 〔[^〔〕\n]*，说法 ([0-9]+)〕/ }
    private static var mention: Regex<(Substring, Substring)> { /，说法 ([0-9]+)〕/ }

    /// 编号写在 mark 前面
    private static func coded(_ line: Substring, _ mark: String, _ id: String) -> String {
        guard let at = line.range(of: mark) else { return String(line) }
        return line[..<at.lowerBound] + "，\(id)" + line[at.lowerBound...]
    }

    /// 第几句：那一行，和「凭什么」里它的那几行
    static func proof(of number: Int, in text: String) -> String {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        let said = lines.first { $0.firstMatch(of: row)?.output.1 == "\(number)" } ?? lines.first { $0.contains("，说法 \(number)〕") }
        guard let head = lines.firstIndex(of: "## 每句说法凭什么"),
              let start = lines[head...].firstIndex(where: { $0.hasPrefix("\(number). 〔") }) else { return said.map(String.init) ?? "" }
        let rest = lines[(start + 1)...].prefix { !$0.isEmpty && $0.prefixMatch(of: /[0-9]+\. 〔/) == nil && !$0.hasPrefix("#") }
        return ([said ?? ""] + [lines[start]] + rest).filter { !$0.isEmpty }.joined(separator: "\n")
    }
}

extension Library {
    /// 这几句里用户自己改过字的；助手替他改的不算
    func hisClaims(_ claims: [Knowledge.Claim]) throws -> Set<String> {
        Set(try claims.filter { try $0.editedFields.contains("text") && !database.edits.hasWritten($0.id, $0.short ?? $0.text) }.map(\.id))
    }
}
