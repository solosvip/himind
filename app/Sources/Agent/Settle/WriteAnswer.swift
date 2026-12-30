import Foundation

/// 「写成一页」交回来的：几面的正文，夹着一句话、添的句子、还缺的、没写的。这里只管读、理齐；写得对不对，在 WriteReader 里看。
struct WriteAnswer: Sendable, Equatable {
    /// 材料里缺、它上网查来的一句
    struct Added: Sendable, Equatable {
        var text: String
        var pages: [VerifyAnswer.Page] = []
        /// 「查过」没照样子写的几行
        var garbled: [String] = []
    }

    struct Gap: Sendable, Equatable {
        var text: String
        var why = ""
    }

    /// 一句话；结论没变的写「不变」
    var line: String?
    /// F1 → 正文，出处还是这一问里的号（[^S12]）；「结论」「常见误解」「有争议」是 J0、M0、V0
    var bodies: [String: String] = [:]
    /// 那三节里写了「没有」的：页上有就收掉
    var emptied: Set<String> = []
    /// N1 → 那一句
    var added: [String: Added] = [:]
    var gaps: [Gap] = []
    /// 补上了的：G1
    var filled: Set<String> = []
    /// S9 → 为什么没写进去
    var unused: [String: String] = [:]
    /// S31 → F2
    var moves: [String: String] = [:]
    /// 几面换成这个先后：F3、F1
    var order: [String] = []

    /// names：F1 → 水温，认哪一行是标题
    static func read(_ answer: String, names: [String: String]) -> WriteAnswer {
        var reading = WriteReading(names)
        for line in SettleText.unwrapped(answer).split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) { reading.take(line) }
        return reading.finish()
    }

    // MARK: - 再问一回

    /// 照交回来的样子写回去：再问时带上，它才知道自己写到哪了
    var written: String {
        var lines = (line.map { ["一句话：" + $0] } ?? []) + (order.isEmpty ? [] : ["先后：" + order.joined(separator: "、")]), shown: Set<String> = []
        for code in bodies.keys.sorted(by: Self.before) {
            let text = bodies[code] ?? ""
            lines += ["", code]
            for one in KnowledgePage.cited(text) where shown.insert(one).inserted {
                guard let added = added[one] else { continue }
                lines.append("添 \(one)：\(added.text)")
                lines += (added.pages.map(\.written) + added.garbled).map { "查过：" + $0 }
            }
            lines.append(text)
        }
        for code in emptied.sorted(by: Self.before) { lines += ["", code, "没有"] }
        lines.append("")
        lines += gaps.map { "还缺：\($0.text)" + ($0.why.isEmpty ? "" : "｜" + $0.why) }
        if !filled.isEmpty { lines.append("补上了：" + filled.sorted(by: Self.before).joined(separator: "、")) }
        lines += unused.sorted { Self.before($0.key, $1.key) }.map { "没写：\($0)｜\($1)" }
        lines += moves.sorted { Self.before($0.key, $1.key) }.map { "挪：\($0) → \($1)" }
        return lines.joined(separator: "\n").trimmingCharacters(in: .newlines)
    }

    /// F2 在 F10 前面
    static func before(_ one: String, _ other: String) -> Bool {
        (one.prefix(1), Int(one.dropFirst()) ?? 0) < (other.prefix(1), Int(other.dropFirst()) ?? 0)
    }

    /// 重交的那几段换上去，别的照旧。新添的一句，号和留着的那几段在用的撞了，换一个号
    func replacing(_ parts: Set<String>, with other: WriteAnswer) -> WriteAnswer {
        var merged = self, names: [String: String] = [:], last = (Array(added.keys) + other.added.keys).compactMap { Int($0.dropFirst()) }.max() ?? 0
        let used = Set(bodies.filter { !parts.contains($0.key) }.values.flatMap(KnowledgePage.cited))
        for (code, one) in other.added.sorted(by: { Self.before($0.key, $1.key) }) {
            if let there = added[code], there != one, used.contains(code) {
                last += 1
                names[code] = "N\(last)"
            }
            merged.added[names[code] ?? code] = one
        }
        for (code, text) in other.bodies where parts.contains(code) {
            merged.bodies[code] = text.replacing(/\[\^(N[0-9]+)\]/) { match in "[^\(names[String(match.output.1)] ?? String(match.output.1))]" }
            merged.emptied.remove(code)
        }
        for code in other.emptied where parts.contains(code) {
            merged.bodies[code] = nil
            merged.emptied.insert(code)
        }
        if parts.contains(WriteReader.line), let line = other.line { merged.line = line }
        if parts.contains(WriteReader.gaps), !other.gaps.isEmpty { merged.gaps = other.gaps }
        if !other.order.isEmpty { merged.order = other.order }
        merged.filled.formUnion(other.filled)
        merged.unused.merge(other.unused) { $1 }
        merged.moves.merge(other.moves) { $1 }
        return merged
    }

    /// 核不到的那几句「添」去掉：只靠它撑着的句子整句不要。加粗被拆成半对的、去完就空了的，这一面不动
    func dropping(_ codes: Set<String>, from facet: String) -> WriteAnswer {
        guard let text = bodies[facet] else { return self }
        let kept = text.split(separator: "\n", omittingEmptySubsequences: false).compactMap { line -> String? in
            let said = SettleText.sentences(String(line)).filter { sentence in
                let cited = KnowledgePage.cited(sentence)
                return cited.isEmpty || !codes.isSuperset(of: cited)
            }.joined()
            // 整行去掉了的不留空行：清单会断成两截
            return said.isEmpty && !line.isEmpty ? nil : said
        }.joined(separator: "\n")
        let left = codes.reduce(kept) { $0.replacingOccurrences(of: "[^\($1)]", with: "") }
        guard left.split(separator: "\n").allSatisfy({ $0.ranges(of: "**").count.isMultiple(of: 2) }) else { return self }
        var answer = self, tidied = WriteTidy.tidy(left)
        if tidied.isEmpty { tidied = text }
        answer.bodies[facet] = tidied
        return answer
    }
}

/// 一行行读的时候，读到哪了
private struct WriteReading {
    private let names: [String: String]
    private var answer = WriteAnswer()
    /// 正在写哪一面；别的几样写在哪一面后面都行，写完那几样就不算在正文里了
    private var facet: String?
    /// 在正文的代码块里：里头的字照留，不当成标题、记号
    private var fence = false
    /// 上一行写的是哪一样，添的是哪一句
    private var note = "", added = ""
    private var parts: [String: [String]] = [:]

    init(_ names: [String: String]) { self.names = names }

    private static let nothing: Set<String> = ["", "无", "没有", "暂无", "不变"]
    /// 分几行列着写的几样
    private static let listed: Set<String> = [WriteReader.gaps, "没写", "补上了", "挪"]

    mutating func take(_ line: Substring) {
        if let code = title(line) {
            (facet, fence, note) = (code, false, "")
            if parts[code] == nil { parts[code] = [] } else { parts[code]?.append("") }
            return
        }
        if let facet, fence || SettleText.isFence(line) {
            if SettleText.isFence(line) { fence.toggle() }
            parts[facet]?.append(String(line))
            return
        }
        let bare = SettleText.bare(line)
        // 引用块里的是正文：提示词里常有「一句话：」这样的行
        if line.first(where: { !$0.isWhitespace }) != ">" {
            if let (name, value) = Self.labelled(bare), keep(name, value) { return }
            if note == WriteReader.line, answer.line?.isEmpty == true, !bare.isEmpty {
                answer.line = bare
                return
            }
            // 几个网址写在一个「查过」下面
            if note == "查过", let page = VerifyAnswer.Page(bare), bare.hasPrefix("http") || "[<".contains(bare.first ?? " ") {
                answer.added[added]?.pages.append(page)
                return
            }
            if Self.listed.contains(note), line.prefixMatch(of: /\s*(?:[-*•]|[0-9]{1,2}[.、)）])/) != nil {
                _ = keep(note, bare.replacing(/^[0-9]{1,2}[.、)）]\s*/, with: ""))
                return
            }
        }
        if let facet { parts[facet]?.append(String(line)) }
        if !bare.isEmpty { note = "" }
    }

    /// 「F1」「# F1 水温」「**V0 有争议**」：单独一行，后面空着或者跟着这一面的名字
    private func title(_ line: Substring) -> String? {
        guard let match = line.prefixMatch(of: /[#*\s]*([FJMV][0-9]+)(?![0-9A-Za-z.])/) else { return nil }
        let code = String(match.output.1), rest = line[match.range.upperBound...]
        guard let name = names[code] else { return nil }
        let said = SettleText.letters(String(rest.prefix { !"［[（(".contains($0) }))
        if said.isEmpty || said == SettleText.letters(name) { return code }
        // 名字抄得不大一样的：短短一行、这一面还没写过。M0、V0 也是产品的名字，不这么松
        return code.first == "F" && !fence && parts[code] == nil && said.count <= 20 && !rest.contains(where: { "。，；！？".contains($0) }) ? code : nil
    }

    private static func labelled(_ line: String) -> (name: String, value: String)? {
        if let match = line.prefixMatch(of: /添[\s*]*(N[0-9]+)[\s*]*[：:]?[\s*]*/) { return (String(match.output.1), String(line[match.range.upperBound...])) }
        return SettleText.labelled(line, [WriteReader.line, "先后", "查过"] + listed)
    }

    /// 收下一样；看着像、其实是正文里一句话的，回 false
    private mutating func keep(_ name: String, _ value: String) -> Bool {
        let empty = Self.nothing.contains(SettleText.letters(value))
        switch name {
        case WriteReader.line:
            guard answer.line == nil else { return false }
            answer.line = value
        case "先后":
            guard empty || value.first == "F" else { return false }
            answer.order = value.matches(of: /F[0-9]+/).map { String($0.output) }
        case "查过":
            note = name
            if empty { return true }
            if let page = VerifyAnswer.Page(value) { answer.added[added]?.pages.append(page) } else { answer.added[added]?.garbled.append(value) }
            return true
        case WriteReader.gaps:
            let parts = SettleText.parts(value).map(SettleText.stripped)
            if !empty { answer.gaps.append(.init(text: parts[0], why: parts.dropFirst().joined(separator: "，"))) }
        case "补上了": answer.filled.formUnion(value.matches(of: /G[0-9]+/).map { String($0.output) })
        case "没写":
            guard empty || value.first == "S" else { return false }
            guard let head = value.prefixMatch(of: /(?:S[0-9]+[\s、,，和]*)+/) else { break }
            let why = value[head.range.upperBound...].drop { "｜|：:，,—-".contains($0) || $0.isWhitespace }
            for code in head.output.matches(of: /S[0-9]+/) { answer.unused[String(code.output)] = SettleText.stripped(String(why)) }
        case "挪":
            guard empty || value.first == "S" else { return false }
            for pair in value.matches(of: /((?:S[0-9]+[\s、,，和]*)+)[^SF]*(F[0-9]+)/) {
                for code in pair.output.1.matches(of: /S[0-9]+/) { answer.moves[String(code.output)] = String(pair.output.2) }
            }
        default:
            answer.added[name] = .init(text: SettleText.stripped(value))
            (added, note) = (name, "添")
            return true
        }
        (facet, note) = (nil, name)
        return true
    }

    func finish() -> WriteAnswer {
        var answer = answer
        // 写「不变」的等于没交
        answer.bodies = parts.mapValues { WriteTidy.tidy($0.joined(separator: "\n")) }.filter { !$0.value.isEmpty && SettleText.letters($0.value) != "不变" }
        for code in [WriteQuestion.verdict, WriteQuestion.myths, WriteQuestion.clashes].map(\.code) {
            // 「没有」后面常跟半句为什么；写成一件件的，头一行有加粗、有竖线
            guard let text = answer.bodies[code], !text.contains(where: { "*|\n".contains($0) }) else { continue }
            let said = SettleText.letters(text)
            guard said.count <= 20, said.starts(with: /没有|暂?无/) else { continue }
            answer.bodies[code] = nil
            answer.emptied.insert(code)
        }
        // 「结论」那张表里加粗的不要：情况要照逗号一行行拆开，夹着加粗就拆不了
        let verdict = WriteQuestion.verdict.code
        if let text = answer.bodies[verdict] { answer.bodies[verdict] = text.replacingOccurrences(of: "**", with: "") }
        // 页上已经有「从哪开始」了，又写成 F0 的，就是那一面
        let start = WriteQuestion.start
        if let there = names.first(where: { $0.key != start.code && $0.value == start.name })?.key, let text = answer.bodies.removeValue(forKey: start.code) {
            answer.bodies[there] = answer.bodies[there] ?? text
        }
        return answer
    }
}

/// 正文理一理：页上认的写法就那几种，AI 换着花样写的都归到一样。代码块里一个字不动
enum WriteTidy {
    static func tidy(_ text: String) -> String {
        var kept: [String] = []
        for (line, inside) in SettleText.fenced(text) {
            guard !inside else {
                kept.append(String(line))
                continue
            }
            var line = String(line).replacing(/\s+$/, with: "")
            // 页上每一面自己有名字，正文里不分标题、不画横线、不放图
            if line.wholeMatch(of: /\s*(?:-{3,}|\*{3,}|_{3,})/) != nil { continue }
            if let match = line.wholeMatch(of: /\s*#{1,6}\s+(.+)/) { line = "**" + match.output.1.filter { $0 != "*" } + "**" }
            line = line.replacing(/!\[([^\]]*)\]\([^)]*\)/) { String($0.output.1) }
            line = marks(line)
            // 几格里的一格，后面没有字的竖线不留：不知道哪天说的，它常写成「- **越细越好**｜小林｜」
            if line.hasPrefix("- **") { line = line.replacing(/(?:\s*[｜|])+\s*((?:\[\^[^\]]+\])*)$/) { String($0.output.1) } }
            if line.isEmpty, kept.last?.isEmpty ?? true { continue }
            kept.append(line)
        }
        while kept.last?.isEmpty == true { kept.removeLast() }
        // 代码块少了一半：最后一行单剩一个的是多的，不然补上
        if !kept.count(where: { SettleText.isFence($0) }).isMultiple(of: 2) {
            if SettleText.isFence(kept.last ?? "") { kept.removeLast() } else { kept.append("```") }
        }
        return spaced(kept.joined(separator: "\n")).trimmingCharacters(in: .newlines)
    }

    /// 页上照空行分块：清单后面顶格的一段、表的前后、单独一行记号后面的一段、第二件争议的题目，少了空行会和前面的并成一块
    private static func spaced(_ text: String) -> String {
        var kept: [Substring] = [], before = PageForm.Kind.blank
        for (line, kind) in PageForm.lines(text) {
            let opens = switch (before, kind) {
            case (.blank, _), (_, .blank), (.code, _), (_, .code), (.table, .table), (.table, .marks): false
            case (.table, _), (_, .table), (.marks, .text): true
            case (.item, .text): line.first?.isWhitespace != true
            case (.text, .text): PageForm.isTitle(line)
            default: false
            }
            if opens { kept.append("") }
            kept.append(line)
            before = kind
        }
        return kept.joined(separator: "\n")
    }

    /// [S12]、［^S12］、[^S1、S2] 都写成一个个 [^S12]，前头的空格去掉。[S3](https://……) 是个链接，不动
    private static func marks(_ line: String) -> String {
        line.replacing(/[ \t]*[\[［【]\s*(\^?\s*[SN][0-9]+(?:[\s、,，;；和]*\^?\s*[SN][0-9]+)*)\s*[\]］】](?!\()/) { match in
            match.output.1.matches(of: /[SN][0-9]+/).map { "[^\($0.output)]" }.joined()
        }
    }
}
