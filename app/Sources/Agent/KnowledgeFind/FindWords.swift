import Foundation

// 知识库「找」按字那一路怎么切（工单 知识库 06）：英文、数字整个词，中文两个字一段。和定下做法时量的那次一样：
// 一整句问话拆开以后，对上一两段的也找得到，像不像由 SQLite FTS5 自带的 bm25 排（不像收藏列表的按字搜索只管有没有）。
// 索引里另存一份单个汉字：只打一个字时也找得到。全角半角、大小写不分。
enum FindWords {
    /// 一段问话最多拿几个词去问：拿一大段话来找时（归到哪个主题）够用，SQLite 也不会太慢
    static let most = 64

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

    private static func pairs(_ run: String) -> [String] {
        let characters = Array(run)
        guard characters.count > 1 else { return [run] }
        return (0..<(characters.count - 1)).map { String(characters[$0...($0 + 1)]) }
    }

    /// 索引里存的那一串：词和词空格隔开
    static func indexed(_ text: String) -> String {
        runs(text).flatMap { run -> [String] in
            guard run.han else { return [run.text] }
            return run.text.count > 1 ? pairs(run.text) + run.text.map(String.init) : [run.text]
        }.joined(separator: " ")
    }

    /// 拿去问 FTS5 的：几个词有一个就算。英文、数字两个字母起也认开头（词还没打完就找得到）；没有可找的是 nil
    static func query(_ text: String) -> String? {
        var seen: Set<String> = [], terms: [String] = []
        for run in runs(text) {
            for word in run.han ? pairs(run.text) : [run.text] where terms.count < most && seen.insert(word).inserted {
                terms.append("\"" + word + "\"" + (!run.han && word.count > 1 ? "*" : ""))
            }
        }
        return terms.isEmpty ? nil : terms.joined(separator: " OR ")
    }
}
