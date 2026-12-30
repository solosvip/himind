import Foundation

// 知识库「找」按字那一路怎么切（工单 知识库 06）：英文、数字整个词，中文两个字一段；单个汉字另存一栏，分量小一些。
// 一整句问话拆开以后，对上一两段的也找得到，像不像由 SQLite FTS5 自带的 bm25 排（不像收藏列表的按字搜索只管有没有）。
// 只按两个字一段时，换个语序就对不上（「盐什么时候放」对「放盐」），单字补上这个；可一个「子」字撞上也算数，
// 所以按意思那一路出得来时不用单字（和定下做法时量的一样），只能按字时才用。
// 2026-12-23 量过（只按字、前五个里有对的）：主题少时多找到几个百分点，主题多到几百个时持平。全角半角、大小写不分。
enum FindWords {
    /// 一段问话最多拿几个词去问：拿一大段话来找时（归到哪个主题）够用，SQLite 也不会太慢
    static let most = 64
    /// 单个汉字那一路的分量（两个字一段的是 1）
    static let singleWeight = 0.6
    /// 问话里哪儿都有的字，单独拿来当线索只添乱
    static let filler = Set("的了么怎吗呢吧啊是在有和与把要能不会个这那一什就也都很太被让给到得着过从对为以及或还再更最才只又先后上下里中多少几可用")

    /// 比名字、存名字时的写法：全角换半角、不分大小写、去掉头尾空白
    static func plain(_ text: String) -> String {
        text.precomposedStringWithCompatibilityMapping.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 一串连着的汉字，或者一个英文、数字的词；别的字符（标点、空格）只当分开用
    private static func runs(_ text: String) -> [(han: Bool, text: String)] {
        var runs: [(han: Bool, text: String)] = []
        var open = false
        for character in plain(text) {
            let han = character.unicodeScalars.first.map(isHan) ?? false
            guard han || character.isLetter || character.isNumber else {
                open = false
                continue
            }
            if open, runs[runs.count - 1].han == han { runs[runs.count - 1].text.append(character) } else { runs.append((han, String(character))) }
            open = true
        }
        return runs
    }

    private static func isHan(_ scalar: Unicode.Scalar) -> Bool {
        (0x3400...0x9FFF).contains(scalar.value) || (0xF900...0xFAFF).contains(scalar.value) || (0x20000...0x3FFFF).contains(scalar.value)
    }

    /// 一份字里每个词（英文、数字整个词，中文两个字一段）各出现几回
    static func counted(_ text: String) -> [String: Int] {
        runs(text).reduce(into: [:]) { counts, run in
            for word in run.han ? pairs(run.text) : [run.text] { counts[word, default: 0] += 1 }
        }
    }

    private static func pairs(_ run: String) -> [String] {
        let characters = Array(run)
        guard characters.count > 1 else { return [run] }
        return (0..<(characters.count - 1)).map { String(characters[$0...($0 + 1)]) }
    }

    /// 索引里存的两栏：词和两字一段、单个汉字，各自空格隔开
    static func indexed(_ text: String) -> (pairs: String, chars: String) {
        let runs = runs(text)
        return (runs.flatMap { $0.han ? pairs($0.text) : [$0.text] }.joined(separator: " "),
                runs.filter(\.han).flatMap { $0.text.map(String.init) }.joined(separator: " "))
    }

    /// 拿去问 FTS5 的：空格隔开的每一截都要连着写在里面（中间隔着的标点、空格不管），英文、数字的末尾没打完也算；没有可找的是 nil
    static func whole(_ text: String) -> String? {
        let parts = plain(text).split(whereSeparator: \.isWhitespace).map { runs(String($0)) }.filter { !$0.isEmpty }
        guard !parts.isEmpty else { return nil }
        return parts.map { runs in
            let words = runs.flatMap { $0.han ? pairs($0.text) : [$0.text] }
            let last = runs[runs.count - 1], lone = runs.count == 1 && last.han && last.text.count == 1
            return "(\(lone ? "chars" : "pairs") : \"" + words.joined(separator: " ") + "\"" + (last.han || last.text.count == 1 ? "" : "*") + ")"
        }.joined(separator: " AND ")
    }

    /// 拿去问 FTS5 的：几个词有一个就算。英文、数字两个字母起也认开头（词还没打完就找得到）；没有可找的是 nil。
    /// singles 是单个汉字算不算；整句只打了单个的字时照样算，不然什么都找不到
    static func query(_ text: String, singles: Bool) -> String? {
        let runs = runs(text)
        var seen: Set<String> = [], words: [String] = []
        for run in runs {
            for word in run.han ? pairs(run.text) : [run.text] where words.count < most && seen.insert(word).inserted {
                words.append("\"" + word + "\"" + (!run.han && word.count > 1 ? "*" : ""))
            }
        }
        guard !words.isEmpty else { return nil }
        let paired = "pairs : (" + words.joined(separator: " OR ") + ")"
        let lone = runs.allSatisfy { $0.text.count == 1 }
        guard singles || lone else { return paired }
        var all: [String] = []
        for character in runs.filter(\.han).flatMap(\.text) where !all.contains(String(character)) { all.append(String(character)) }
        // 只打了一个虚字时照样找它
        let telling = all.filter { !filler.contains(Character($0)) }
        let characters = (telling.isEmpty && lone ? all : telling).prefix(most).map { "\"" + $0 + "\"" }
        return characters.isEmpty ? paired : paired + " OR chars : (" + characters.joined(separator: " OR ") + ")"
    }
}
