import Foundation

/// 有自己排法的几样写得合不合用：「要点」的几格、「有争议」的几件、正文里的表。回的是差在哪，一句一句，说给 AI 听；空的是都合用。
enum WriteForms {
    /// 要点两到四条、那句说明最多几个字宽
    static let leastPoints = 2
    static let mostPoints = 4
    static let longestSay = 18.0
    /// 一件争议最多几方
    static let mostSides = 4
    /// 一张表最多几栏、几行
    static let mostColumns = 6
    static let mostRows = 12

    static func points(_ text: String) -> [String] {
        let lines = PageForm.lines(text).filter { $0.kind != .blank }.map(\.line), cells = lines.compactMap { PageForm.cell($0) }
        var wrong = lines.filter { PageForm.cell($0) == nil }.prefix(1).map {
            "「\(brief($0))」没照样子写：一条一行「- **短词**｜一句说明[^S3]」，短词十个字以内，别的话不写"
        }
        if lines.count > mostPoints { wrong.append("写了 \(lines.count) 条，最多 \(mostPoints) 条") }
        if lines.count < leastPoints { wrong.append("只有一条，不成一节：挑得出两条才写") }
        wrong += cells.filter(\.cited.isEmpty).prefix(1).map { "「\($0.big)」没标出处" }
        wrong += cells.filter { PageForm.width($0.says.joined()) > longestSay }.prefix(1).map { "「\($0.big)」后面那句太长：十五个字以内" }
        return wrong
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

    /// 照抄它写的那一行，太长的只抄开头
    private static func brief(_ line: some StringProtocol) -> String { line.count > 24 ? line.prefix(24) + "……" : String(line) }
}
