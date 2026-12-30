import Foundation

/// 页上各样东西写得合不合用：「结论」的几条、「常见误解」的几行、「有争议」的几件、正文的一行一件事、表。回的是差在哪，一句一句，说给 AI 听；
/// 空的是都合用。must 是页上会散掉的，不收；better 是排得出来、可是读着费劲的。
enum WriteForms {
    /// 结论最多几条；一条里几种情况、一种情况、「选择」「代价」各多宽
    static let mostChoices = 6
    static let mostWhens = 3
    static let longestWhen = 12.0
    static let longestPick = 18.0
    static let longestCost = 45.0
    static let mostMyths = 4
    /// 一节开头那句、正文一行最多多宽。说明书里写的紧一点，这里松一点：差几个字的不值得再问一回
    static let longestLead = 30.0
    static let longestRow = 60.0
    /// 一件争议最多几方
    static let mostSides = 4
    /// 一张表最多几栏、几行
    static let mostColumns = 6
    static let mostRows = 12
    /// 一样毛病最多举几处
    private static let shown = 5

    static func verdict(_ text: String) -> (must: [String], better: [String]) {
        guard let all = PageForm.choices(in: text) else {
            return (["整节只有一张三栏的表，表头是「| 情况 | 选择 | 代价 |」，一行一种情况，别的话不写；没什么可选可做的，底下写「没有」"], [])
        }
        var must: [String] = [], better: [String] = []
        let blank = all.filter { $0.when.isEmpty || $0.pick.isEmpty || $0.cost.isEmpty }, bare = all.filter(\.cited.isEmpty)
        if !blank.isEmpty { must.append("\(blank.count) 行有空着的格：什么情况、选什么、要付出什么都写上") }
        if !bare.isEmpty { must.append("\(names(bare.map(\.pick)))没标出处：凭哪几句定的，标在「选择」那一格") }
        if all.count > mostChoices { better.append("写了 \(all.count) 行，最多 \(mostChoices) 行：只留最常见的几种情况") }
        let whens = all.filter { $0.when.count > mostWhens || $0.when.contains { PageForm.width($0) > longestWhen } }
        if !whens.isEmpty { better.append("\(names(whens.map { $0.when.joined(separator: "，") }))这几格情况太长：一种情况十个字以内，用逗号隔开，最多三种") }
        let picks = all.filter { PageForm.spoken($0.pick) > longestPick }.map(\.pick), costs = all.filter { PageForm.spoken($0.cost) > longestCost }.map(\.pick)
        if !picks.isEmpty { better.append("\(names(picks))太长：选什么，十六个字以内") }
        if !costs.isEmpty { better.append("\(names(costs))后面的代价太长：三十五个字以内") }
        return (must, better)
    }

    static func myths(_ text: String) -> (must: [String], better: [String]) {
        let lines = PageForm.lines(text).filter { $0.kind != .blank }.map(\.line), rows = lines.compactMap { PageForm.myth($0) }
        var must: [String] = [], better: [String] = []
        let strays = lines.filter { PageForm.myth($0) == nil }
        if !strays.isEmpty { must.append("\(names(strays))没照样子写：一行一条「- **流传的那句话**[^S3]：其实怎样[^S4]」，那句话二十个字以内，别的话不写") }
        let bare = rows.filter(\.cited.isEmpty).map(\.said), long = rows.filter { PageForm.spoken($0.text) > longestRow }.map(\.said)
        if !bare.isEmpty { must.append("\(names(bare))没标出处") }
        if lines.count > mostMyths { better.append("写了 \(lines.count) 行，最多 \(mostMyths) 行：只留信的人最多的") }
        if !long.isEmpty { better.append("\(names(long))后面那句太长：四十个字以内") }
        return (must, better)
    }

    static func clashes(_ text: String) -> [String] {
        let (found, strays) = PageForm.clashes(in: text)
        guard !found.isEmpty else { return ["每件事开头一行「**争的是什么**（差在哪）[^S3]」，下面一方一行「- **他说的**｜谁说的｜哪天」，再空一行写怎么看"] }
        var wrong = strays.prefix(1).map { "「\(brief($0))」没照样子写：一方一行「- **他说的**｜谁说的｜哪天」，加粗的十个字以内" }
        for one in found {
            if one.sides.count < 2 { wrong.append("「\(one.title)」只写了 \(one.sides.count) 方：各方各写一行") }
            if one.sides.count > mostSides { wrong.append("「\(one.title)」写了 \(one.sides.count) 方，最多 \(mostSides) 方：说得一样的并成一方") }
            if one.reads.isEmpty { wrong.append("「\(one.title)」没写怎么看：几方后面空一行，写一两句") }
            if one.cited.isEmpty, one.sides.allSatisfy(\.cited.isEmpty) { wrong.append("「\(one.title)」没标出处") }
        }
        return wrong
    }

    /// 正文的一节：头一行单独一句加粗，下面一行一件事；表、步骤、代码块、照念的话整份放着
    static func rows(_ text: String) -> [String] {
        let lines = PageForm.lines(text).filter { $0.kind != .blank }
        guard let first = lines.first else { return [] }
        var wrong: [String] = [], loose: [Substring] = [], bare: [String] = [], long: [String] = []
        if let lead = first.line.wholeMatch(of: /\*\*([^*]+)\*\*\s*/)?.output.1 {
            if PageForm.width(lead) > longestLead { wrong.append("头一句太长：二十五个字以内") }
        } else {
            wrong.append("头一行只写一句加粗的结论，单独一行：后面不接别的话，也不标出处")
        }
        for (index, (line, kind)) in lines.enumerated().dropFirst() {
            // 紧跟在表后面的一句是给表做的说明；冒号收尾、下面就是表和代码块的，是引出它的
            let after = lines[index - 1].kind, next = lines.indices.contains(index + 1) ? lines[index + 1].kind : .blank
            switch kind {
            case .blank, .table, .code, .marks: continue
            case .text where line.hasPrefix(">") || after == .table || (after == .marks && index > 1 && lines[index - 2].kind == .table): continue
            case .text where line.last.map { "：:".contains($0) } == true && (next == .table || next == .code): continue
            case .item where line.prefixMatch(of: /[0-9]{1,9}[.)]\s/) != nil: if PageForm.spoken(line) > longestRow { long.append(brief(line)) }
            default:
                guard let pair = PageForm.pair(line) else {
                    loose.append(line)
                    continue
                }
                // 下面接着一段代码块的，出处跟在代码块后面
                let marked = next == .code && lines[(index + 1)...].first { $0.kind != .code }?.kind == .marks
                if KnowledgePage.cited(String(line)).isEmpty, !marked { bare.append(pair.name) }
                if PageForm.spoken(pair.text) > longestRow { long.append(pair.name) }
            }
        }
        if !loose.isEmpty { wrong.append("\(names(loose))没照样子写：一行一件事「- **讲的是什么**：一句话[^S3]」，名字九个字以内；成段的话拆开") }
        if !bare.isEmpty { wrong.append("\(names(bare))这几行没标出处") }
        if !long.isEmpty { wrong.append("\(names(long))这几行太长：四十个字以内，装不下就拆成两行，名字写一样") }
        return wrong
    }

    static func tables(_ text: String) -> [String] {
        PageForm.tables(in: text).flatMap { table -> [String] in
            var wrong: [String] = []
            if table.head.count > mostColumns || table.rows.count > mostRows {
                wrong.append("表有 \(table.head.count) 栏、\(table.rows.count) 行，太大：最多 \(mostColumns) 栏、\(mostRows) 行，只留要比的")
            }
            let drawn = table.head.filter { $0.contains("横条") }
            if drawn.count > 1 { wrong.append("一张表只画一栏横条") }
            if let one = drawn.first, PageForm.bar(one) == nil || table.head.first == one {
                wrong.append("表头「\(one)」：横条写在比大小的那一栏，写成「内存（横条，满 64 GB）」")
            }
            if table.cited.isEmpty { wrong.append("表里没标出处：标在每行头一格的名字后面，整张表出自一处的标在表头第一格后面") }
            return wrong
        }
    }

    /// 「甲」「乙」：照抄它写的，太长的只抄开头，太多的只举几处
    private static func names(_ all: [some StringProtocol]) -> String {
        all.prefix(shown).map { "「\(brief($0))」" }.joined() + (all.count > shown ? "等 \(all.count) 处" : "")
    }

    private static func brief(_ line: some StringProtocol) -> String { line.count > 24 ? line.prefix(24) + "……" : String(line) }
}
