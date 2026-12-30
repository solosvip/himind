import Foundation

/// 页上有自己排法的几样字：结论、误解、几格、两栏清单、表、有争议的一件。怎么认和网页是同一套（web/src/topic-page/lib/ 的 blocks.ts、tables.ts、verdict/read.ts），
/// 两边对着同一份样例查（app/Tests/Samples/knowledge/page-forms.json）。认不出来的，页上照普通的段落、清单排。
enum PageForm {
    /// 几格里的一格：- **350 亿**｜参数，每次用 30 亿[^s1]
    struct Cell: Sendable, Equatable {
        /// 加粗的大字
        var big: String
        /// 竖线后面的一截截小字
        var says: [String]
        var cited: [String]
    }

    /// 有争议的一件：**争的是什么**（差在哪）[^s3]，下面几方一方一格，再下面是怎么看
    struct Clash: Sendable, Equatable {
        var title: String
        var tag: String
        var cited: [String]
        var sides: [Cell] = []
        var reads: [String] = []
    }

    struct Table: Sendable, Equatable {
        /// 一栏叫什么，画横条的那一栏带着「（横条，满 …）」
        var head: [String]
        var rows: [[String]] = []
        /// 表里、紧跟在表后面单独一行的记号
        var cited: [String] = []
    }

    /// 一条结论：| 一个人喝，桌子小 | 小号滤杯[^s1] | 来了客人要冲两回 |
    struct Choice: Sendable, Equatable {
        /// 什么情况：用逗号隔开的几种，一种一行
        var when: [String]
        var pick: String
        var cost: String
        var cited: [String]
    }

    /// 一格的大字、一栏的名字、流传的一句话最多几个字宽，再长页上就排不成格子
    static let longestBig = 10.0
    static let longestName = 9.0
    static let longestMyth = 24.0

    // MARK: - 一行

    /// 清单里的一项，去掉前头那一杠；带号的、普通的一行是 nil
    private static func item(_ line: some StringProtocol) -> String? { String(line).wholeMatch(of: /\s*[-*+]\s+(.+)/).map { String($0.output.1) } }

    static func cell(_ line: some StringProtocol) -> Cell? {
        guard let text = item(line), let match = bare(text).wholeMatch(of: /\*\*([^*]+)\*\*\s*[｜|]\s*(.+)/),
              width(match.output.1) <= longestBig else { return nil }
        let says = match.output.2.split { "｜|".contains($0) }.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return Cell(big: match.output.1.trimmingCharacters(in: .whitespaces), says: says, cited: KnowledgePage.cited(text))
    }

    /// 两栏清单里的一行：- **专家**：不常用的放硬盘[^s2]。冒号写在加粗里面、外面都算
    static func pair(_ line: some StringProtocol) -> (name: String, text: String)? {
        guard let match = item(line)?.wholeMatch(of: /\*\*([^*]+?)(?:[：:]\*\*|\*\*\s*[：:])\s*(.+)/), width(match.output.1) <= longestName else { return nil }
        return (match.output.1.trimmingCharacters(in: .whitespaces), String(match.output.2))
    }

    /// 「常见误解」里的一行：- **滤纸不用先冲水**[^s3]：不冲喝得出纸味[^s4]。流传的那句话后面可以挂着记号
    static func myth(_ line: some StringProtocol) -> (said: String, text: String, cited: [String])? {
        guard let text = item(line), let match = text.wholeMatch(of: /\*\*([^*]+?)(?:[：:]\*\*|\*\*(?:\[\^[^\]\s]+\])*\s*[：:])\s*(.+)/),
              width(match.output.1) <= longestMyth else { return nil }
        return (match.output.1.trimmingCharacters(in: .whitespaces), String(match.output.2), KnowledgePage.cited(text))
    }

    /// 一件争议开头那一行
    private static func title(_ line: some StringProtocol) -> Clash? {
        guard let match = bare(line).wholeMatch(of: /\*\*([^*]+)\*\*\s*[（(]([^（）()]+)[）)]/) else { return nil }
        return Clash(title: match.output.1.trimmingCharacters(in: .whitespaces), tag: match.output.2.trimmingCharacters(in: .whitespaces),
                     cited: KnowledgePage.cited(String(line)))
    }

    static func isTitle(_ line: some StringProtocol) -> Bool { title(line) != nil }

    /// 表头写成「内存（横条，满 64 GB）」的一栏：叫什么、满是多少（可以不写）
    static func bar(_ head: String) -> (name: String, full: String?)? {
        guard let match = bare(head).wholeMatch(of: /(.*?)\s*[（(]\s*横条\s*(?:[，,、；;]\s*满\s*([^（）()]+?)\s*)?[）)]/) else { return nil }
        return (String(match.output.1), match.output.2.map(String.init))
    }

    /// 表里的一行，照竖线分开；字里写着的 \| 不分
    private static func row(_ line: some StringProtocol) -> [String] {
        var text = line.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: #"\|"#, with: "\u{1}")
        if text.hasPrefix("|") { text.removeFirst() }
        if text.hasSuffix("|") { text.removeLast() }
        return text.split(separator: "|", omittingEmptySubsequences: false).map {
            $0.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "\u{1}", with: "|")
        }
    }

    /// 表头下面那一行：| --- | :---: |
    private static func isRule(_ line: some StringProtocol) -> Bool {
        line.contains("|") && String(line).wholeMatch(of: /\s*\|?\s*:?-+:?\s*(?:\|\s*:?-+:?\s*)*\|?\s*/) != nil
    }

    // MARK: - 一段

    /// 一行是哪一样
    enum Kind: Equatable {
        case blank, text, item, table, code
        /// 只有记号、没有别的字：说的是它前面那一整块
        case marks
    }

    /// 只留一段段的话：代码块、表去掉，记号留着
    static func talk(_ text: String) -> String { lines(text).filter { $0.kind != .code && $0.kind != .table }.map { String($0.line) }.joined(separator: "\n") }

    static func lines(_ text: String) -> [(line: Substring, kind: Kind)] {
        let all = SettleText.fenced(text)
        var inTable = false
        return all.enumerated().map { index, one in
            let next = all.indices.contains(index + 1) ? all[index + 1] : nil
            inTable = !one.inside && one.line.contains("|") && (inTable || next.map { !$0.inside && isRule($0.line) } == true)
            return (one.line, one.inside ? .code : inTable ? .table : kind(of: one.line))
        }
    }

    private static func kind(of line: Substring) -> Kind {
        if line.allSatisfy(\.isWhitespace) { return .blank }
        if line.prefixMatch(of: /\s*(?:[-*+]|[0-9]{1,9}[.)])\s/) != nil { return .item }
        return bare(line).isEmpty ? .marks : .text
    }

    static func tables(in text: String) -> [Table] {
        var found: [Table] = [], before = Kind.blank
        for (line, kind) in lines(text) where kind != .blank {
            if kind == .table, before != .table {
                found.append(Table(head: row(line)))
            } else if kind == .table, !isRule(line) {
                found[found.count - 1].rows.append(row(line))
            }
            if kind == .table || (kind == .marks && before == .table) { found[found.count - 1].cited += KnowledgePage.cited(String(line)) }
            before = kind
        }
        return found
    }

    /// 「结论」：整段就是一张三栏的表，情况、选择、代价。不是这个样子的是 nil
    static func choices(in text: String) -> [Choice]? {
        let found = tables(in: text), others = lines(text).filter { $0.kind != .blank && $0.kind != .table }
        guard found.count == 1, others.isEmpty, found[0].head.count == 3, !found[0].rows.isEmpty,
              found[0].rows.allSatisfy({ $0.count == 3 }) else { return nil }
        return found[0].rows.map { row in
            let when = bare(row[0]).split { "，,".contains($0) }.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            return Choice(when: when, pick: bare(row[1]), cost: bare(row[2]), cited: KnowledgePage.cited(row.joined(separator: " ")))
        }
    }

    /// 一段里从上到下有几件争议；strays 是哪一件都不属于的几行
    static func clashes(in text: String) -> (found: [Clash], strays: [String]) {
        var found: [Clash] = [], strays: [String] = []
        for (line, kind) in lines(text) where kind != .blank {
            let said = line.trimmingCharacters(in: .whitespaces)
            if kind == .text, let next = title(line) {
                found.append(next)
                continue
            }
            guard var last = found.popLast() else {
                strays.append(said)
                continue
            }
            if last.reads.isEmpty, let side = cell(line) {
                last.sides.append(side)
            } else if kind == .text {
                last.reads.append(said)
            } else if kind == .marks {
                last.cited += KnowledgePage.cited(said)
            } else {
                strays.append(said)
            }
            found.append(last)
        }
        return (found, strays)
    }

    // MARK: - 数字数

    /// 几个字：代码块、网址、排版用的记号不算。prose 是只数一段段的话，表、两栏清单、几格不算
    static func size(_ text: String, prose: Bool = false) -> Int {
        let said = lines(text).filter { line, kind in
            if kind == .code || isRule(line) { return false }
            return !prose || !(kind == .table || (kind == .item && (cell(line) != nil || pair(line) != nil)))
        }
        let shown = said.map { bare($0.line).replacing(/https?:\/\/[^\s）)]+/, with: "").replacing(/[*|｜]|^\s*[-+]\s/, with: "") }
        return SettleText.width(shown.joined(separator: "\n"))
    }

    // MARK: - 小件

    /// 一句话有多宽：记号不算，链接只算露在外面的字
    static func spoken(_ text: some StringProtocol) -> Double { width(bare(text).replacing(/\[([^\]]*)\]\([^)]*\)/) { $0.output.1 }) }

    /// 去掉记号
    private static func bare(_ text: some StringProtocol) -> String {
        String(text).replacing(/\[\^[^\]\s]+\]/, with: "").trimmingCharacters(in: .whitespaces)
    }

    /// 几个字宽：汉字、全角标点算 1，别的算一半多一点（网页的 textWidth）
    static func width(_ text: some StringProtocol) -> Double { text.unicodeScalars.reduce(0) { $0 + ($1.value >= 0x2E80 ? 1 : 0.55) } }
}
