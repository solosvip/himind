import Foundation

/// 拆好的一份能不能收：原话回全文里逐句核对，原文里没有的不收（一句说法的原话全没了，这句说法也不收），短栏、长栏分好。
/// 真存（KnowledgeStore+Split）和试跑（Library.checkSplit）走的是这同一道；这里只看，什么都不写。
struct KnowledgeSplitCheck {
    /// 核对过的一份
    struct Entry {
        let title: String
        let summary: String
        let stake: String?
        let fields: [Knowledge.Field]
        let body: String
        let media: [KeptMedia]
        let quotes: [KeptQuote]
        let claims: [(claim: Knowledge.Split.Claim, quotes: [KeptQuote])]
        /// 拿来认是不是同一份：标题、引过的话、头一个网址
        var said: [String] { (quotes + claims.flatMap(\.quotes)).map { KnowledgeSplitCheck.squeezed($0.text) } }

        /// 照交来的样子写回去：引的话换成原文里的那一句，没找到的已经不在了
        var passed: Knowledge.Split.Entry {
            .init(title: title, summary: summary, stake: stake, fields: fields, body: body,
                  media: media.isEmpty ? nil : media.map { .init(kind: $0.kind, n: $0.n) }, quotes: quotes.map(\.text),
                  claims: claims.map { one in
                      var claim = one.claim
                      claim.quotes = one.quotes.map(\.text)
                      return claim
                  })
        }
    }

    /// 没收下的，和为什么
    private(set) var refused: [Knowledge.SplitReply.Refused] = []
    private let text: KnowledgeText
    private let finder: QuoteFinder

    init(_ text: KnowledgeText) {
        self.text = text
        finder = QuoteFinder(text.quotable)
    }

    /// 整份交得对不对（方向在不在库里另说）
    static func validate(_ split: Knowledge.Split) throws {
        guard !split.entries.isEmpty || split.none?.isEmpty == false else { throw Rejection(status: 400, message: "没有条目，也没说为什么没有可拆的") }
        guard split.entries.allSatisfy({ !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            throw Rejection(status: 400, message: "有一份条目没写标题")
        }
    }

    mutating func entry(_ entry: Knowledge.Split.Entry) -> Entry {
        var fields: [Knowledge.Field] = [], body = entry.body.trimmingCharacters(in: .whitespacesAndNewlines)
        for field in entry.fields {
            let name = field.name.trimmingCharacters(in: .whitespacesAndNewlines), text = field.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, !text.isEmpty, !fields.contains(where: { $0.name == name }) else { continue }
            // 短栏只放得下一行四十个字，长的写进正文
            if text.count <= Knowledge.Field.limit, !text.contains(where: \.isNewline) { fields.append(.init(name: name, text: text)) } else {
                body += (body.isEmpty ? "" : "\n\n") + "## \(name)\n\n\(text)"
            }
        }
        let media = (entry.media ?? []).compactMap { one in
            text.media.first { $0.kind == one.kind && $0.n == one.n }.map { KeptMedia(kind: $0.kind, n: $0.n, url: $0.url, cover: $0.cover) }
        }
        let claims = entry.claims.compactMap { claim -> (Knowledge.Split.Claim, [KeptQuote])? in
            let found = claim.quotes.compactMap { kept($0) }
            guard found.isEmpty else {
                for quote in claim.quotes where kept(quote) == nil { refused.append(.init(text: quote, why: Self.missing)) }
                return (claim, found)
            }
            refused.append(.init(text: claim.text, why: claim.quotes.isEmpty ? "没引原话" : Self.missing))
            return nil
        }
        let quotes = entry.quotes.compactMap { quote -> KeptQuote? in
            if let found = kept(quote) { return found }
            refused.append(.init(text: quote, why: Self.missing))
            return nil
        }
        let stake = entry.stake?.trimmingCharacters(in: .whitespacesAndNewlines)
        return .init(title: entry.title.trimmingCharacters(in: .whitespacesAndNewlines), summary: entry.summary.trimmingCharacters(in: .whitespacesAndNewlines),
                     stake: stake?.isEmpty == false ? stake : nil, fields: fields, body: body, media: media, quotes: quotes, claims: claims)
    }

    private static let missing = "原文里找不到这句原话"

    /// 原文里的那一句（空白、标点照原文的）；AI 在外面多包了一对引号的，去掉再找
    private func kept(_ quote: String) -> KeptQuote? {
        let quote = quote.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !quote.isEmpty else { return nil }
        var place = finder.exact(quote)
        if place == nil, quote.count > 2, let pair = ["「」", "“”", "\"\"", "『』", "‘’"].first(where: { quote.first == $0.first && quote.last == $0.last }) {
            place = finder.exact(String(quote.dropFirst().dropLast()).trimmingCharacters(in: CharacterSet(charactersIn: pair)))
        }
        return place.map { KeptQuote(text: $0.text, before: $0.before, after: $0.after) }
    }

    /// 只留字的样子，拿来比两句话像不像
    static func squeezed(_ text: String) -> String {
        String(String.UnicodeScalarView(QuoteFinder.Squeezed(Array(text.unicodeScalars)).letters.compactMap(Unicode.Scalar.init)))
    }
}
