import Foundation

/// 选题写着的时效大概到哪天（工单 知识库 25），写成「2026-12-20」。
/// 没写年份的取离写下这句那天最近的一次；只写到月份的算到月底；写了几个日子取最晚的。
/// 认不准的（节日、「下周三」、只写年份的）一律当没写：认错了，还能写的选题会被说成过时。
enum DueDay {
    /// 几个字里有一样，才可能写着到哪天：先照它在库里挑一遍，剩下的才一条条认
    static let hints = ["赶在", "截至", "止", "到期", "期限", "前"]
    /// 栏名就是在说到哪天的，光写一个日子也算
    private static let names = ["截止", "到期", "期限"]
    /// 「时效」里要有一样，才是过了那天就来不及
    private static let limits = ["赶在", "以前", "之前", "截止", "截至", "为止", "到期"]
    private static let always = ["一直能写", "一直都能写", "随时能写", "随时都能写", "长期有效"]

    /// written：写下这一栏的那天，也写成「2026-12-20」；不是说时效的那几栏用不着，不去算
    static func read(_ field: Knowledge.Field, written: @autoclosure () -> String) -> String? {
        let named = names.contains(where: field.name.contains)
        guard named || field.name.contains("时效") else { return nil }
        var reader = Reader(field.text, written())
        let found = reader.days()
        guard !found.isEmpty, !always.contains(where: field.text.contains),
              named || limits.contains(where: field.text.contains) || found.contains(where: \.before) else { return nil }
        return found.map(\.day).max()?.text
    }

    struct Day: Comparable {
        var year: Int, month: Int, day: Int

        /// 那个月没有这一天的，算到月底
        init(_ day: Int, _ month: Int, _ year: Int) {
            self.year = year
            self.month = month
            self.day = min(day, Self.last(of: month, in: year))
        }

        var text: String { String(format: "%04d-%02d-%02d", year, month, day) }

        static func < (a: Day, b: Day) -> Bool { (a.year, a.month, a.day) < (b.year, b.month, b.day) }

        static func last(of month: Int, in year: Int) -> Int {
            month == 2 ? (year % 4 == 0 && (year % 100 != 0 || year % 400 == 0) ? 29 : 28) : [4, 6, 9, 11].contains(month) ? 30 : 31
        }

        /// 只拿来比两天隔多远：按一个月 31 天排的号，差一两天不碍事
        var number: Int { (year * 12 + month) * 31 + day }
    }

    /// 从头扫到尾，把写着的日子一个个认出来。三千条选题要在开名单那一下全认完（KnowledgeScaleTests）：只在数字、「年」「月」上停下来认
    private struct Reader {
        private let text: [Unicode.Scalar]
        private let written: Day?
        private var at = 0

        init(_ text: String, _ written: String) {
            // 全角的数字当半角的看
            self.text = text.unicodeScalars.map { (0xFF10...0xFF19).contains($0.value) ? Unicode.Scalar(UInt8($0.value - 0xFF10 + 48)) : $0 }
            let parts = written.split(separator: "-").compactMap { Int($0) }
            self.written = parts.count == 3 ? Day(parts[2], parts[1], parts[0]) : nil
        }

        /// before：紧跟着写了「前」（「月底前」「20 日前」）
        mutating func days() -> [(day: Day, before: Bool)] {
            var found: [(day: Day, before: Bool)] = []
            while at < text.count {
                let start = at, digit = isDigit(at)
                if digit || text[at] == "年" || text[at] == "月", let day = digit ? dated() : ending() {
                    found.append((day, sees("前")))
                    continue
                }
                at = start + 1
                // 认不出来的一串数字整串跳过，不从半截再认
                while digit, isDigit(at) { at += 1 }
            }
            return found
        }

        // MARK: - 几种写法

        /// 「2026-12-20」「2026 年 12 月 20 日」「12 月 20 日」「12 月上旬」「2026 年底」
        private mutating func dated() -> Day? {
            if let year = number(4), (2000...2099).contains(year) {
                if take("年") {
                    if take("年底", "底", "年末", "末") { return Day(31, 12, year) }
                    guard let month = month(), let day = rest() else { return nil }
                    return Day(day, month, year)
                }
                guard let mark = text[safe: at], mark == "-" || mark == "/" || mark == "." else { return nil }
                at += 1
                guard let month = number(1, 2), (1...12).contains(month) else { return nil }
                guard text[safe: at] == mark, isDigit(at + 1) else { return Day(31, month, year) }
                at += 1
                return number(1, 2).flatMap(real).map { Day($0, month, year) }
            }
            let told = year(before: at)
            guard !ends("每年", before: spaced(at)), let month = month(), let day = rest() else { return nil }
            if let told { return Day(day, month, told) }
            guard let written else { return nil }
            // 没写年份：今年、去年、明年里离写下那天最近的一次
            return [0, -1, 1].map { Day(day, month, written.year + $0) }.min { abs($0.number - written.number) < abs($1.number - written.number) }
        }

        /// 「12 月」
        private mutating func month() -> Int? {
            guard let month = number(1, 2), (1...12).contains(month), take("月份", "月") else { return nil }
            return month
        }

        /// 月份后面的：几号、几号到几号、上旬、月底；没写到哪天的算到月底（31）
        private mutating func rest() -> Int? {
            let start = at
            if let first = number(1, 2) {
                let whole = take("日", "号"), end = at
                if take("-", "–", "—", "~", "～", "至", "到"), let later = number(1, 2), take("日", "号") { return real(later) }
                at = end
                if whole || sees("以前", "之前", "前", "截止", "止") { return real(first) }
                at = start
            }
            if take("初", "上旬") { return 10 }
            if take("中旬") { return 20 }
            _ = take("底", "末", "下旬")
            return 31
        }

        /// 前面没写是哪一年、哪个月的「年底」「月底」
        private mutating func ending() -> Day? {
            let start = spaced(at)
            guard let written, start == 0 || !"一二三四五六七八九十〇零".unicodeScalars.contains(text[start - 1]) else { return nil }
            if take("年底", "年末") {
                guard !ends("每", "每年", "去", "去年", "前", "前年", before: start) else { return nil }
                return Day(31, 12, written.year + (ends("明", "明年", before: start) ? 1 : 0))
            }
            guard take("月底", "月末"), !ends("每", "每个", "上", "上个", before: start) else { return nil }
            let next = ends("下", "下个", before: start)
            return Day(31, next ? written.month % 12 + 1 : written.month, next && written.month == 12 ? written.year + 1 : written.year)
        }

        /// 月份前面写着「明年」「今年」「去年」
        private func year(before index: Int) -> Int? {
            guard let written else { return nil }
            return [("明年", 1), ("今年", 0), ("去年", -1)].first { ends($0.0, before: spaced(index)) }.map { written.year + $0.1 }
        }

        // MARK: - 小件

        private func real(_ day: Int) -> Int? { (1...31).contains(day) ? day : nil }

        private func isDigit(_ index: Int) -> Bool { text[safe: index].map { $0 >= "0" && $0 <= "9" } ?? false }

        /// 几位数：多一位少一位都不算
        private mutating func number(_ least: Int, _ most: Int? = nil) -> Int? {
            let start = skipped(at)
            var end = start, value = 0
            while isDigit(end) {
                value = end - start < 5 ? value * 10 + Int(text[end].value) - 48 : value
                end += 1
            }
            guard (least...(most ?? least)).contains(end - start) else { return nil }
            at = end
            return value
        }

        /// 接着就是这几个词之一：吃掉它
        private mutating func take(_ words: String...) -> Bool {
            let start = skipped(at)
            guard let word = words.first(where: { starts($0, at: start) }) else { return false }
            at = start + word.unicodeScalars.count
            return true
        }

        private func sees(_ words: String...) -> Bool {
            let start = skipped(at)
            return words.contains { starts($0, at: start) }
        }

        private func skipped(_ index: Int) -> Int {
            var index = index
            while text[safe: index] == " " { index += 1 }
            return index
        }

        /// 往回跳过空格
        private func spaced(_ index: Int) -> Int {
            var index = index
            while index > 0, text[index - 1] == " " { index -= 1 }
            return index
        }

        private func starts(_ word: String, at index: Int) -> Bool {
            var index = index
            for one in word.unicodeScalars {
                guard text[safe: index] == one else { return false }
                index += 1
            }
            return true
        }

        private func ends(_ words: String..., before index: Int) -> Bool {
            words.contains { starts($0, at: index - $0.unicodeScalars.count) }
        }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
