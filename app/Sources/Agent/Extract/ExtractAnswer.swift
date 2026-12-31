import Foundation

// AI 照拆解方向交回来的是一份 MD（原话里带引号、带换行都不用转义，坏一句只丢一句），这里读成一份份条目。
// 每份从「# 标题」起，下面「## 栏名」一栏一栏；「## 说法」底下一条一条编号。代码块里头的 # 不算。
// 原话找不找得到由「存」逐句核对；这里只管自己要往正文里摆的那几样：「从」「到」去原文里取、写进正文的原话、网址。
struct ExtractAnswer: Equatable {
    /// 一栏里「从」「到」有一头在原文里找不到、或者不止一处：不猜，那一栏空着；再问一次时把这几句告诉 AI
    struct Lost: Equatable {
        /// 「从」还是「到」
        var mark = "从"
        /// 后面抄的那几个字；有「从」、后面没写「到」的是空的
        var words: String
        /// 原文里有几处
        var times: Int
        /// 「到」接在哪个「从」后面
        var after = ""
    }

    var entries: [Knowledge.Split.Entry] = []
    /// 没有可拆的：一句为什么
    var none: String?
    var lost: [Lost] = []
    /// 要摆进正文、原文里却没有的（提示词的原话、网址）：不摆，记一笔「丢掉了几句」
    var dropped: [String] = []

    /// source 是这条收藏的原文（标题加正文）。一份都读不出来回 nil
    static func read(_ answer: String, source: String) -> ExtractAnswer? {
        var text = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```"), text.hasSuffix("```"), let first = text.firstIndex(of: "\n") {
            text = String(text[text.index(after: first)...].dropLast(3)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        var read = ExtractAnswer()
        if let why = nothing(text) {
            read.none = why
            return read
        }
        // 核对原话的底子一份回话只整理一回（几万字的全文，拆出二十份就要整理二十多回）
        let finder = QuoteFinder(source)
        for block in blocks(text) { read.entries.append(read.entry(block, source, finder)) }
        return read.entries.isEmpty ? nil : read
    }

    // MARK: - 记号认得松一点（差一个记号就读不成、要再花一回钱）

    /// 一行开头的小标签（「原话：」这种）后面那截：加粗、前面带列表号、冒号半角全角都认。不是这个标签回 nil
    private static func after(_ name: String, in line: String) -> String? {
        let pattern = "\\s*(?:[-*•]\\s+)?(?:\\*\\*\(name)\\*\\*\\s*[：:]|\\*\\*\(name)\\s*[：:](?:\\*\\*)?|\(name)\\s*[：:])\\s*"
        guard let head = try? Regex(pattern), let match = line.prefixMatch(of: head) else { return nil }
        return String(line[match.range.upperBound...])
    }

    /// 栏名两头的加粗、〔〕、冒号不算
    private static func heading(_ text: some StringProtocol) -> String {
        text.trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "*〔〕：:")))
    }

    /// 「没有：一句为什么」。前面先客气一句的，全文没有「# 标题」时才认
    private static func nothing(_ text: String) -> String? {
        let lines = text.components(separatedBy: "\n")
        guard let at = lines.firstIndex(where: { after("没有", in: $0) != nil }), let first = after("没有", in: lines[at]) else { return nil }
        if at > 0, lines.contains(where: { $0.hasPrefix("# ") }) { return nil }
        let edges = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "*"))
        let why = ([first] + lines[(at + 1)...]).joined(separator: "\n").trimmingCharacters(in: edges)
        return why.isEmpty ? nil : KnowledgeWording.ended(why)
    }

    // MARK: - 只重抄对不上的几处

    /// 上一回对不上的几处，它重抄的：「1：……」是头一处。一处都没认出来是空的
    static func recopied(_ text: String) -> [Int: String] {
        text.components(separatedBy: "\n").reduce(into: [:]) { found, line in
            guard let match = line.wholeMatch(of: /\s*(?:[-*•]\s+)?(\d{1,3})\s*[：:.、．)）]\s*(.*)/), let number = Int(match.output.1) else { return }
            let said = after("从", in: String(match.output.2)) ?? after("到", in: String(match.output.2)) ?? String(match.output.2)
            let words = SettleText.stripped(said.trimmingCharacters(in: .whitespaces))
            if !words.isEmpty { found[number] = words }
        }
    }

    /// 重抄的换进上一回交的那一份，别的一个字不动
    static func patched(_ answer: String, _ lost: [Lost], with words: [Int: String]) -> String {
        var lines = answer.components(separatedBy: "\n")
        for (index, one) in lost.enumerated() {
            guard let new = words[index + 1] else { continue }
            func at(_ mark: String, _ words: String) -> Int? {
                lines.firstIndex { after(mark, in: $0)?.trimmingCharacters(in: .whitespaces) == words }
            }
            if one.words.isEmpty {
                if let start = at("从", one.after) { lines.insert("到：" + new, at: start + 1) }
            } else if let line = at(one.mark, one.words) { lines[line] = "\(one.mark)：\(new)" }
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - 切成一份份、一栏栏

    private struct Block {
        var title: String
        var sections: [(name: String, lines: [String])] = []
    }

    private static func blocks(_ text: String) -> [Block] {
        var blocks: [Block] = [], fenced = false, inside = false
        for line in text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) {
            if line.trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                fenced.toggle()
            } else if !fenced, line.hasPrefix("# ") {
                blocks.append(Block(title: String(line.dropFirst(2)).trimmingCharacters(in: .whitespaces)))
                inside = false
                continue
            } else if !fenced, line.hasPrefix("## "), !blocks.isEmpty {
                blocks[blocks.count - 1].sections.append((heading(line.dropFirst(3)), []))
                inside = true
                continue
            }
            if inside { blocks[blocks.count - 1].sections[blocks[blocks.count - 1].sections.count - 1].lines.append(line) }
        }
        return blocks
    }

    // MARK: - 一份

    private mutating func entry(_ block: Block, _ source: String, _ finder: QuoteFinder) -> Knowledge.Split.Entry {
        var entry = Knowledge.Split.Entry(title: block.title, summary: "", stake: nil, fields: [], body: "", media: nil, quotes: [], claims: [])
        var body: [String] = []
        for section in block.sections {
            let whole = section.lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !whole.isEmpty else { continue }
            switch section.name {
            case "摘要": entry.summary = whole
            case "利害关系": entry.stake = whole
            case "图": entry.media = Self.media(whole)
            case "说法": entry.claims = Self.claims(section.lines)
            default:
                let labelled = ["从", "原话"].contains { Self.after($0, in: whole) != nil }
                let short = !whole.contains("\n") && whole.count <= Knowledge.Field.limit && !labelled
                if short {
                    if Self.isAddress(whole), !source.contains(whole) { dropped.append(whole) } else {
                        entry.fields.append(.init(name: section.name, text: whole))
                    }
                } else {
                    let written = written(section.name, section.lines, source, finder, &entry.quotes)
                    if !written.isEmpty { body.append("## \(section.name)\n\n\(written)") }
                }
            }
        }
        entry.body = body.joined(separator: "\n\n")
        return entry
    }

    private static func isAddress(_ text: String) -> Bool { text.hasPrefix("http://") || text.hasPrefix("https://") }

    private static func media(_ text: String) -> [Knowledge.Media]? {
        let found = text.matches(of: /(图|视频)\s*([0-9]+)/).compactMap { match in
            Int(match.output.2).map { Knowledge.Media(kind: match.output.1 == "图" ? .image : .video, n: $0, thumb: nil) }
        }
        return found.isEmpty ? nil : found
    }

    private static func claims(_ lines: [String]) -> [Knowledge.Split.Claim] {
        var claims: [Knowledge.Split.Claim] = []
        for line in lines {
            // 编号：「1. 」「1、」「1．」「1)」，加粗的也认
            if let start = line.firstMatch(of: /^(?:\*\*)?[0-9]+(?:\*\*)?(?:\.\*\*\s*|\.\s+|[、．)）](?:\*\*)?\s*)(.*)/) {
                var said = String(start.output.1).trimmingCharacters(in: .whitespaces)
                if said.hasSuffix("**"), !said.dropLast(2).contains("**") { said.removeLast(2) }
                claims.append(.init(text: KnowledgeWording.ended(said), kind: .fact, from: nil, who: nil, quotes: []))
                continue
            }
            var said: (label: String, value: String)?
            for label in ["类别", "出自", "原话"] where said == nil {
                said = after(label, in: line).map { (label, $0.trimmingCharacters(in: .whitespaces)) }
            }
            guard !claims.isEmpty, let said else { continue }
            let value = said.value, last = claims.count - 1
            switch said.label {
            case "原话": claims[last].quotes.append(value)
            case "类别": claims[last].kind = Knowledge.Kind(rawValue: value) ?? .fact
            default:
                if value.hasPrefix("亲历") { claims[last].from = .lived } else if value.hasPrefix("作者") { claims[last].from = .author }
                if value.hasPrefix("转述") {
                    claims[last].from = .relayed
                    let who = value.dropFirst(2).trimmingCharacters(in: CharacterSet(charactersIn: "：: ，,"))
                    claims[last].who = who.isEmpty ? nil : who
                }
            }
        }
        return claims.filter { !$0.text.isEmpty }
    }

    // MARK: - 写进正文的一栏

    /// 一行算一段（行和行之间补一个空行，连着的表格行除外）；「从」「到」换成原文那一段的代码块；原话：提示词那一栏放代码块，别的写成引用
    private mutating func written(_ name: String, _ lines: [String], _ source: String, _ finder: QuoteFinder, _ quotes: inout [String]) -> String {
        var parts: [String] = [], code: [String]?, start: String?, row = false
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces), followsRow = row
            row = false
            if trimmed.hasPrefix("```") {
                if let open = code {
                    parts.append((open + [line]).joined(separator: "\n"))
                    code = nil
                } else {
                    code = [line]
                }
                continue
            }
            if code != nil {
                code?.append(line)
                continue
            }
            if trimmed.isEmpty { continue }
            if let from = Self.after("从", in: line) {
                start = from.trimmingCharacters(in: .whitespaces)
            } else if let to = Self.after("到", in: line), let from = start {
                start = nil
                if let piece = piece(from: from, to: to.trimmingCharacters(in: .whitespaces), in: source) { parts.append(Self.fenced(piece)) }
            } else if let said = Self.after("原话", in: line) {
                let quote = said.trimmingCharacters(in: .whitespaces)
                if quote.isEmpty { continue }
                if name == "提示词" {
                    if let found = finder.exact(quote) { parts.append(Self.fenced(found.text)) } else { dropped.append(quote) }
                } else {
                    // 找不到的也交给「存」，由它记进「丢掉了几句」；正文里只摆找得到的
                    quotes.append(quote)
                    if finder.exact(quote) != nil { parts.append("> " + quote) }
                }
            } else {
                // 表格的几行中间不能隔空行，隔开就排不成表
                row = trimmed.hasPrefix("|")
                if row, followsRow { parts[parts.count - 1] += "\n" + line } else { parts.append(line) }
            }
        }
        // 有「从」没「到」的也算没取到
        if let from = start { lost.append(.init(mark: "到", words: "", times: 0, after: from)) }
        // 没收尾的代码块照样收上
        if let open = code { parts.append((open + ["```"]).joined(separator: "\n")) }
        return parts.joined(separator: "\n\n")
    }

    /// 里头自己带 ``` 的，外面用更长的一圈
    private static func fenced(_ text: String) -> String {
        var fence = "```"
        while text.contains(fence) { fence += "`" }
        return "\(fence)\n\(text)\n\(fence)"
    }

    /// 从 from 到 to 原文里那一段。哪一头有好几处：「从」只认在一行开头的，「到」只认在一行末尾的；还不止一处就不猜
    private mutating func piece(from: String, to: String, in source: String) -> String? {
        guard !from.isEmpty, !to.isEmpty else { return nil }
        let starts = source.ranges(of: from), ends = source.ranges(of: to)
        let heads = starts.count < 2 ? starts : starts.filter { range in
            let before = source[..<range.lowerBound].reversed().prefix { !$0.isNewline }
            return before.allSatisfy { $0.isWhitespace || ($0.isASCII && $0.isNumber) || ">*-•\"“「`#.".contains($0) }
        }
        guard heads.count == 1 else {
            lost.append(.init(words: from, times: heads.isEmpty ? starts.count : heads.count))
            return nil
        }
        var tails = ends.filter { $0.lowerBound >= heads[0].lowerBound }
        if ends.count >= 2 {
            tails = tails.filter { range in
                source[range.upperBound...].prefix { !$0.isNewline }.allSatisfy { $0.isWhitespace || "\"”」`。.!！".contains($0) }
            }
        }
        guard tails.count == 1, tails[0].upperBound >= heads[0].upperBound else {
            lost.append(.init(mark: "到", words: to, times: tails.isEmpty ? ends.count : tails.count, after: from))
            return nil
        }
        return String(source[heads[0].lowerBound..<tails[0].upperBound])
    }
}
