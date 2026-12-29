import Foundation

/// 认数：正文里写成阿拉伯数字的，材料里有没有。
/// 来处那边认得宽：三十、两百五十、3 万、一成、一个半小时、英文的 two hundred 都换算成数；时间、容量、重量换一种单位写的也认。
struct SettleNumerals: Sendable {
    /// 0 和 1 到处都是（「从 0 开始」「1 个」），不追究
    private var known: Set<Double> = [0, 1]
    /// 材料里写着「一小时」「每天」这样的：换算时 1 才算数，不然「60 分钟」总对得上
    private let whole: Bool

    init(_ source: String) {
        whole = source.contains(/(?:1|一|每|整)\s?个?(?:小时|钟头|天|日|周|星期|礼拜|月|年|季|公斤|斤)/)
        for one in Self.figures(in: source) { add([one.value] + (one.scaled.map { [$0] } ?? [])) }
        for match in source.matches(of: /[零〇一二两俩三仨四五六七八九十百千万亿]+(?:点[零〇一二三四五六七八九]+)?/) { add(Self.spoken(match.output)) }
        // 三成是 30%；八五折是 85、也是便宜了 15
        for match in source.matches(of: /([0-9]+(?:\.[0-9]+)?|[一二两三四五六七八九]+)\s?([成折])/) {
            for value in Self.read(match.output.1) {
                let share = value <= 10 ? value * 10 : value
                add(match.output.2 == "折" ? [share, 100 - share] : [share])
            }
        }
        if source.contains("半") { add([0.5, 50]) }
        for match in source.matches(of: /([0-9]+|[一二两三四五六七八九十]+)\s?(?:个|年|天|点|周|小时|公斤|斤|倍|米|块|度|页|瓶|杯|碗|勺|圈)半/) {
            add(Self.read(match.output.1).map { $0 + 0.5 } + (match.output.0.hasSuffix("点半") ? [30] : []))
        }
        if source.contains(/翻[倍番]|翻了一[倍番]|加倍|双倍/) { add([2, 100]) }
        add(Self.english(in: source))
    }

    /// 还算来处的几个：几处来源、几条收藏，都是数出来的
    mutating func add(_ values: [Double]) { known.formUnion(values.map(Self.key)) }

    /// 没有来处的几个，照它写的样子、带上后面两三个字
    func unknown(in text: String) -> [String] {
        // 行首的 1. 2、 3）和「第 2 步」是排的号
        var text = text.split(separator: "\n").map { $0.replacing(/^[\s>*•-]*[0-9]{1,2}[.、)）](?![0-9])/, with: "") }.joined(separator: "\n")
            .replacing(/第\s?[0-9]+\s?(?:步|条|点|种|个|段|档|层|样)/, with: "")
        // 日子差了一个数的，报整个日子：光说一个「17」，它不知道是哪一处
        var days: [String] = []
        text = text.replacing(/[0-9]{4}\s?[-\/年]\s?[0-9]{1,2}\s?[-\/月]\s?[0-9]{1,2}(?:\s?日)?|[0-9]{1,2}\s?月\s?[0-9]{1,2}\s?日/) { match in
            if match.output.matches(of: /[0-9]+/).contains(where: { !known.contains(Self.key(Double($0.output) ?? 0)) }) { days.append(String(match.output)) }
            return " "
        }
        return days + Self.figures(in: text).filter { !has($0) && !$0.isCount && !converts($0) }.map(\.shown)
    }

    private func has(_ figure: Figure) -> Bool { [figure.value, figure.scaled].contains { $0.map { known.contains(Self.key($0)) } ?? false } }

    /// 小数点后四位以外的不比：1.15 × 1000 算出来会差一点点
    private static func key(_ value: Double) -> Double { (value * 10_000).rounded() }

    // MARK: - 换单位

    private static let units: [(names: [String], factors: [Double])] = [
        (["秒", "分", "小时", "个小时", "钟头", "个钟头", "天", "日", "周", "星期", "个星期", "礼拜", "个礼拜", "个月", "年"], [60, 3600, 24, 1440, 7, 30, 12, 365, 52]),
        (["B", "K", "M", "G", "T", "字节", "兆"], [1000, 1024, 1_000_000, 1_048_576]),
        (["克", "千克", "公斤", "斤", "两", "kg", "g", "毫升", "升", "ml", "L", "米", "厘米", "毫米", "公里", "里"], [2, 10, 50, 100, 500, 1000]),
    ]

    /// 90 分钟就是一个半小时
    private func converts(_ figure: Figure) -> Bool {
        guard let factors = Self.units.first(where: { $0.names.contains(where: figure.after.hasPrefix) })?.factors else { return false }
        return factors.contains { factor in
            [figure.value / factor, figure.value * factor].contains { ($0 != 1 || whole) && $0 != 0 && known.contains(Self.key($0)) }
        }
    }

    // MARK: - 阿拉伯数字

    private struct Figure {
        var value: Double
        /// 「3 万」是 30000
        var scaled: Double?
        /// 紧跟着的几个字
        var after: Substring
        var shown: String

        /// 「3 步」「2 种」：数的是自己分了几样，不是材料里的数。「3 个鸡蛋」不算
        var isCount: Bool {
            value <= 10 && value == value.rounded() && scaled == nil
                && after.prefixMatch(of: /(?:步|种|样|条|类|层|段|招|档|项|件事|个(?:办法|方面|步骤|地方|条件|原因|部分|阶段|问题|选择|选项|做法|方法|例子|要点))/) != nil
        }
    }

    private static let scales: [(name: String, times: Double)] = [
        ("百万", 1e6), ("千万", 1e7), ("万亿", 1e12), ("十亿", 1e9), ("百亿", 1e10), ("千亿", 1e11), ("百", 100), ("千", 1000), ("万", 1e4), ("亿", 1e8),
        ("thousand", 1000), ("million", 1e6), ("billion", 1e9), ("k", 1000), ("w", 1e4), ("m", 1e6), ("b", 1e9),
    ]

    private static func figures(in text: String) -> [Figure] {
        text.matches(of: /([0-9]+(?:,[0-9]{3})+(?![0-9])|[0-9]+)(\.[0-9]+)?/).compactMap { match in
            guard let value = Double(match.output.1.filter { $0 != "," } + (match.output.2 ?? "")) else { return nil }
            let rest = text[match.range.upperBound...].prefix(24), after = rest.first == " " ? rest.dropFirst() : rest, small = after.lowercased()
            let scale = scales.first { scale in
                guard small.hasPrefix(scale.name) else { return false }
                // 英文的倍数后面不能还接着字母：3 MB 不是三百万
                return !scale.name.allSatisfy(\.isASCII) || small.dropFirst(scale.name.count).first.map { !($0.isASCII && $0.isLetter) } ?? true
            }
            let tail = rest.prefix { !$0.isNewline && !"，。；、,;！？!?）)」”*`[".contains($0) }.prefix(4)
            return Figure(value: value, scaled: scale.map { value * $0.times }, after: after,
                          shown: (match.output.0 + tail).trimmingCharacters(in: .whitespaces))
        }
    }

    // MARK: - 汉字写的

    private static let digits: [Character: Double] = [
        "零": 0, "〇": 0, "一": 1, "二": 2, "两": 2, "俩": 2, "三": 3, "仨": 3, "四": 4, "五": 5, "六": 6, "七": 7, "八": 8, "九": 9,
    ]
    private static let tens: [Character: Double] = ["十": 10, "百": 100, "千": 1000]

    private static func read(_ word: Substring) -> [Double] { Double(word).map { [$0] } ?? spoken(word) }

    /// 两百五十、三点五、二〇二六；「三五」这种读得出几个的，几个都给
    private static func spoken(_ word: Substring) -> [Double] {
        let halves = word.split(separator: "点"), letters = Array(halves[0]), values = letters.compactMap { digits[$0] }
        let plain = values.count == letters.count, whole = plain ? values.reduce(0) { $0 * 10 + $1 } : counted(letters)
        let tail = halves.count > 1 ? halves[1].compactMap { digits[$0] } : []
        return (plain ? values : []) + tail + [whole, zip(tail, 1...).reduce(whole) { $0 + $1.0 / pow(10, Double($1.1)) }]
    }

    private static func counted(_ letters: [Character]) -> Double {
        var total = 0.0, section = 0.0, digit: Double?, unit = 1.0, zero = false
        for letter in letters {
            if let value = digits[letter] {
                if value == 0 { zero = true } else { digit = value }
                continue
            }
            if let ten = tens[letter] {
                section += (digit ?? 1) * ten
                unit = ten
            } else {
                section += digit ?? 0
                unit = letter == "万" ? 1e4 : 1e8
                total = letter == "万" ? total + (section == 0 ? 1 : section) * unit : max(total + section, 1) * unit
                section = 0
            }
            (digit, zero) = (nil, false)
        }
        // 两百五是 250，一百零五是 105
        if let digit { section += zero || unit < 100 ? digit : digit * unit / 10 }
        return total + section
    }

    // MARK: - 英文写的

    private static let words: [String: Double] = [
        "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12,
        "thirteen": 13, "fourteen": 14, "fifteen": 15, "sixteen": 16, "seventeen": 17, "eighteen": 18, "nineteen": 19, "twenty": 20, "thirty": 30,
        "forty": 40, "fifty": 50, "sixty": 60, "seventy": 70, "eighty": 80, "ninety": 90, "hundred": 100, "thousand": 1000, "million": 1e6, "billion": 1e9,
        "half": 0.5, "dozen": 12, "twice": 2, "double": 2, "couple": 2,
    ]

    /// 网页上的原话多半是英文：two hundred and fifty、twenty-five、three thousand。一路读一路记，读到一半的数也算上
    private static func english(in text: String) -> [Double] {
        // total 是读过了的几千几百万，section 是正在读的一千以内
        var found: [Double] = [], total = 0.0, section: Double?
        for match in text.lowercased().matches(of: /[a-z]+/) {
            let word = String(match.output)
            if word == "and" { continue }
            guard let value = words[word] else {
                (total, section) = (0, nil)
                continue
            }
            if value >= 1000 {
                (total, section) = (total + (section ?? 1) * value, nil)
            } else if word == "hundred" || word == "dozen" {
                section = (section ?? 1) * value
            } else if let before = section {
                let tail = before.truncatingRemainder(dividingBy: 100)
                let follows = tail == 0 || (tail >= 20 && tail.truncatingRemainder(dividingBy: 10) == 0 && value < 10)
                (total, section) = follows ? (total, before + value) : (0, value)
            } else {
                section = value
            }
            found += [value, total + (section ?? 0)]
        }
        return found
    }
}
