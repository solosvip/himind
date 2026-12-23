import Foundation

/// Word 的自动编号：数到几、写成什么样
struct WordNumbering {
    enum Marker: Equatable {
        /// 圆点这些
        case bullet
        /// Markdown 写得出来的「1.」
        case ordered(Int)
        /// Markdown 写不出来的（第几条、（1）、甲乙丙、1.1）：照 Word 里看到的写在字前面
        case text(String)
    }

    private struct Level {
        var format = "decimal"
        var text = ""
        var start = 1
        var style: String?
        var legal = false
    }

    private struct List {
        let abstract: String
        var overrides: [Int: Level] = [:]
        var restarts: [Int: Int] = [:]
    }

    private var abstracts: [String: [Int: Level]] = [:]
    private var lists: [String: List] = [:]
    /// 同一套编号的几个列表接着数
    private var counters: [String: [Int: Int]] = [:]
    private var restarted: Set<String> = []

    init(_ root: WordNode?) {
        for element in root?.children ?? [] {
            if element.tag == "abstractNum", let id = element.attr("abstractNumId") {
                abstracts[id] = Self.levels(element)
            } else if element.tag == "num", let id = element.attr("numId"), let abstract = element.val("abstractNumId") {
                var list = List(abstract: abstract)
                for change in element.children where change.tag == "lvlOverride" {
                    guard let level = change.attr("ilvl").flatMap({ Int($0) }) else { continue }
                    list.restarts[level] = change.val("startOverride").flatMap(Self.count)
                    if let written = change.first("lvl") { list.overrides[level] = Self.level(written) }
                }
                lists[id] = list
            }
        }
    }

    /// 文件里写的起始数：天大的、负得离谱的收进来（不收着，接着数下去会把后台算崩）
    private static func count(_ written: String) -> Int? {
        Int(written).map { min(max($0, 0), 1_000_000) }
    }

    private static func levels(_ abstract: WordNode) -> [Int: Level] {
        var levels: [Int: Level] = [:]
        for element in abstract.children where element.tag == "lvl" {
            if let index = element.attr("ilvl").flatMap({ Int($0) }) { levels[index] = level(element) }
        }
        return levels
    }

    private static func level(_ element: WordNode) -> Level {
        Level(format: element.val("numFmt") ?? "decimal", text: element.val("lvlText") ?? "",
              start: element.val("start").flatMap(count) ?? 1, style: element.val("pStyle"), legal: element.toggle("isLgl") ?? false)
    }

    /// 样式带编号但没写第几级的：看哪一级挂着这个样式
    func level(of style: String?, in list: String) -> Int {
        guard let style, let abstract = lists[list]?.abstract else { return 0 }
        return abstracts[abstract]?.filter { $0.value.style == style }.keys.min() ?? 0
    }

    /// 这一项数到几了、写成什么样
    mutating func next(_ id: String, level index: Int) -> Marker? {
        guard let list = lists[id] else { return .bullet }
        let levels = (abstracts[list.abstract] ?? [:]).merging(list.overrides) { $1 }
        let level = levels[index] ?? Level(format: "bullet")
        var counter = counters[list.abstract] ?? [:]
        if let start = list.restarts[index], restarted.insert("\(id)/\(index)").inserted { counter[index] = start - 1 }
        let value = (counter[index] ?? level.start - 1) + 1
        counter[index] = value
        counter = counter.filter { $0.key <= index }
        counters[list.abstract] = counter
        switch level.format {
        case "bullet": return .bullet
        case "none": return nil
        case "decimal" where ["%\(index + 1).", "%\(index + 1))", "%\(index + 1)、"].contains(level.text): return .ordered(value)
        default:
            var text = level.text
            for above in 0...min(max(index, 0), 8) {
                let written = levels[above] ?? Level()
                text = text.replacingOccurrences(of: "%\(above + 1)",
                                                 with: Self.format(counter[above] ?? written.start, level.legal ? "decimal" : written.format))
            }
            return text.isEmpty ? nil : .text(text)
        }
    }

    private static func format(_ value: Int, _ format: String) -> String {
        let letters = "abcdefghijklmnopqrstuvwxyz"
        switch format {
        case "lowerLetter", "upperLetter":
            guard value > 0 else { return String(value) }
            // Word 过了 z 是 aa、bb
            let letter = String(letters[letters.index(letters.startIndex, offsetBy: (value - 1) % 26)])
            let written = String(repeating: letter, count: min((value - 1) / 26 + 1, 8))
            return format == "upperLetter" ? written.uppercased() : written
        case "lowerRoman": return roman(value).lowercased()
        case "upperRoman": return roman(value)
        case "decimalZero": return value < 10 ? "0\(value)" : String(value)
        case "decimalEnclosedCircle", "decimalEnclosedCircleChinese":
            return (1...20).contains(value) ? String(UnicodeScalar(0x2460 + value - 1)!) : String(value)
        case "ideographTraditional":
            return (1...10).contains(value) ? String(Array("甲乙丙丁戊己庚辛壬癸")[value - 1]) : String(value)
        case _ where format.hasPrefix("chinese") || format.hasPrefix("japanese"): return chinese(value)
        default: return String(value)
        }
    }

    private static func roman(_ value: Int) -> String {
        guard value > 0, value < 4000 else { return String(value) }
        var rest = value, out = ""
        for (number, letters) in [(1000, "M"), (900, "CM"), (500, "D"), (400, "CD"), (100, "C"), (90, "XC"), (50, "L"), (40, "XL"),
                                  (10, "X"), (9, "IX"), (5, "V"), (4, "IV"), (1, "I")] {
            while rest >= number { out += letters; rest -= number }
        }
        return out
    }

    /// 一到九十九写成汉字，再大的写数字
    private static func chinese(_ value: Int) -> String {
        let digits = ["", "一", "二", "三", "四", "五", "六", "七", "八", "九"]
        guard (1...99).contains(value) else { return String(value) }
        let tens = value / 10, ones = value % 10
        return (tens == 0 ? "" : (tens == 1 ? "" : digits[tens]) + "十") + digits[ones]
    }
}
