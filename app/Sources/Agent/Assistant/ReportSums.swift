import Foundation

/// 写着「算下来」的数，程序照原文和旁边写着的几个数再算一遍（助手第 11 张）：挨着的几个加起来、平均、加减乘除、百分之几。
/// 模型心算靠不住，三百多也写得成「一共一百二十七」。算不出来的，不是算错了，就是没说清拿哪几个数算的。十几以内的小数容易碰巧凑得出，挡的是大数。
struct ReportSums {
    private struct Figure: Hashable {
        let value: Double
        /// 最末一位是多大：写成 27.7 的，差不到 0.1 都算对
        let step: Double
        /// 后面跟着的那个字。后面是标点的是 nil，和谁都能加
        let unit: Character?
        /// 「六个盆」「三次」：几个钱中间夹着它，加的时候跳过去
        var isCount: Bool { unit.map { "个只盆株棵条次回人位杯瓶袋包本张台套件遍排步种样".contains($0) } ?? false }

        /// 十一斤和三天加不到一起
        func adds(to other: Figure) -> Bool { unit == nil || other.unit == nil || unit == other.unit }
    }

    /// 一段里数太多的不拿来算：什么都凑得出来
    private static let most = 24

    private var parts: Set<Figure> = [], sums: [Double] = [], constants: Set<Double> = [], isShare = false
    private let texts: [String]

    /// texts：引的那几条原文、旁边那一段，各是一份
    init(_ texts: [String]) {
        self.texts = texts
        for text in texts {
            let figures = Self.figures(in: text)
            guard figures.count <= Self.most else { continue }
            parts.formUnion(figures.filter { $0.value != 0 && $0.value != 1 })
            for row in [figures, figures.filter { !$0.isCount }] + Dictionary(grouping: figures, by: \.unit).values { sums += Self.runs(row) }
        }
    }

    /// 原文里不写、谁都知道的：一个月三十天。两头都说到了才用得上
    private static let calendar: [(String, String, Double)] = [
        ("年", "月", 12), ("年", "周", 52), ("年", "天", 365), ("季", "月", 3), ("季", "天", 90), ("月", "天", 30), ("月", "周", 4), ("周", "天", 7),
        ("天", "小时", 24), ("小时", "分", 60), ("分", "秒", 60),
    ]

    /// 句子里写着的也拿来算：没有来处的那几个除外
    private mutating func hear(_ sentence: String, _ shown: [String]) {
        let unknown = Set(shown.compactMap { Self.figures(in: $0).first?.value }), all = (texts + [sentence]).joined()
            .replacing(/星期|礼拜/, with: "周").replacing("日", with: "天").replacing("钟头", with: "小时")
        parts.formUnion(Self.figures(in: sentence).filter { !unknown.contains($0.value) && $0.value > 1 })
        if all.contains("半") { constants.insert(0.5) }
        constants.formUnion(Self.calendar.filter { all.contains($0.0) && all.contains($0.1) }.map(\.2))
        isShare = sentence.contains(/[%％]|百分之/)
    }

    /// 几个没有来处的数里，算不出来的。算出来一个，后面的可以接着拿它算
    func wrong(_ shown: [String], in sentence: String) -> [String] {
        let text = Self.arabic(sentence)
        // 「约二十六块」差一点也算对，只管挨着的那一个数
        func isRough(_ one: String) -> Bool {
            one.contains(/左右|上下|[多来]/) || text.firstRange(of: one).map { text[..<$0.lowerBound].contains(/(?:约|大概|差不多|将近|接近|不到)是?\s?$/) } ?? false
        }
        var sums = self, left = shown
        sums.hear(sentence, shown)
        while let index = left.firstIndex(where: { one in Self.figures(in: one).first.map { sums.reckons($0, isRough(one)) } ?? false }) {
            if let figure = Self.figures(in: left.remove(at: index)).first { sums.parts.insert(figure) }
        }
        return left
    }

    private func reckons(_ figure: Figure, _ isRough: Bool) -> Bool {
        func fits(_ value: Double) -> Bool {
            let far = abs(value - figure.value)
            return far < figure.step - 1e-9 || far < 1e-9 || isRough && far <= abs(value) * 0.05
        }
        if sums.contains(where: fits) { return true }
        let parts = Array(parts), values = parts.map(\.value) + constants
        for (index, one) in parts.enumerated() {
            for two in parts where one != two && one.adds(to: two) && (fits(one.value + two.value) || fits(one.value - two.value)) { return true }
            for (other, two) in values.enumerated() where other != index {
                if fits(one.value * two) || fits(one.value / two) || fits(two / one.value) { return true }
                if isShare, fits(one.value / two * 100) || fits((one.value - two) / two * 100) { return true }
                if values[(other + 1)...].contains(where: { fits(one.value * two * $0) }) { return true }
            }
        }
        return false
    }

    /// 挨着的两个、三个……加起来，和它们的平均。加不到一起的到那儿为止
    private static func runs(_ figures: [Figure]) -> [Double] {
        figures.indices.flatMap { start in
            let row = figures[start...], end = row.indices.first { at in !row[..<at].allSatisfy { $0.adds(to: row[at]) } } ?? row.endIndex
            var sum = 0.0
            return row[..<end].enumerated().flatMap { count, one in
                sum += one.value
                return count == 0 ? [] : [sum, sum / Double(count + 1)]
            }
        }
    }

    // MARK: - 认数

    private static let scales: [String: Double] = ["百": 100, "千": 1000, "k": 1000, "万": 1e4, "w": 1e4, "亿": 1e8]

    private static func figures(in text: String) -> [Figure] {
        let text = arabic(text, singles: true)
        return text.matches(of: /([0-9]+(?:,[0-9]{3})*)(\.[0-9]+)?\s?(百|千|万|亿|k|K|w|W)?\s?/).compactMap { match in
            let whole = match.output.1.filter { $0 != "," }, tail = match.output.2.map(String.init) ?? ""
            guard let value = Double(whole + tail) else { return nil }
            // 元和块是一样的；后面跟着标点、什么都没有的，不知道是什么
            let unit = text[match.range.upperBound...].first.flatMap { $0 == "元" ? "块" : $0.isLetter ? $0 : nil }
            let times = match.output.3.flatMap { scales[$0.lowercased()] } ?? 1, places = max(tail.count - 1, 0)
            return Figure(value: value * times, step: times / pow(10, Double(places)), unit: unit)
        }
    }

    /// 汉字写的数换成阿拉伯数字，认数的只追究后一种。「三四十」「二十多」是约数，「万一」「千万」不是数，都不动。
    /// singles：「六个」「三天」这样一个字的也换
    static func arabic(_ text: String, singles: Bool = false) -> String {
        text.replacing(/([零〇一二两三四五六七八九十百千万亿]+)(?:点[零〇一二三四五六七八九]+)?/) { match in
            let written = String(match.output.0), letters = Array(match.output.1), digits = "一二两三四五六七八九", starts = digits + "十"
            guard starts.contains(letters[0]), text[match.range.upperBound...].first.map({ !"几多来余".contains($0) }) ?? true else { return written }
            // 两个数字挨着的（三四十、九九八十一）说不准是几
            let isVague = zip(letters, letters.dropFirst()).contains { digits.contains($0) && digits.contains($1) }
            let isWhole = letters.count > 1 && !isVague && letters.contains { "十百千万亿".contains($0) }
            guard isWhole || singles && letters.count == 1, let value = SettleNumerals.spoken(match.output.0).last else { return written }
            return value == value.rounded() && value < 1e15 ? String(Int(value)) : String(value)
        }
    }
}
