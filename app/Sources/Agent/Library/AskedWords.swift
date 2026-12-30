import Foundation

// 打的是一句话时怎么找（搜索第 10 张）：「旧自行车改电动要花多少钱」中间没有空格，照一字不差找，哪条收藏里都没有。
// 拆开来找：汉字两个字一截，英文、数字整个词，和知识库的「找」一个拆法（FindWords）；两个字都是虚字的（「怎么」）不要。
// 对上几截算几截，越少见的那截分量越重。ItemPages+Asked 拿它找收藏，SemanticSearch 拿它从一段里截出答案前后那几句。
// 一两个词、人名、@账号不算一句话，照原来的一字不差找。
struct AskedWords: Sendable, Equatable {
    /// 拆成这么多截才算一句话。窗口那边（web/src/search 的 query.ts）照同一个数
    static let enough = 5
    /// 太长的只拿前面这么多截去找
    static let most = 40

    /// 去找的几截，英文都是小写
    let words: [String]
    /// 单个的汉字：换了个说法、两字一截对不上时，在一篇里定位靠它，分量小一些
    let singles: [String]

    /// 不是一句话的回 nil
    init?(_ query: String) {
        let split = FindWords.indexed(query)
        let pieces = split.pairs.split(separator: " ").map(String.init)
        guard pieces.count >= Self.enough else { return nil }
        var seen: Set<String> = []
        words = Array(pieces.filter { !$0.allSatisfy(FindWords.filler.contains) && seen.insert($0).inserted }.prefix(Self.most))
        singles = Array(split.chars.split(separator: " ").map(String.init)
            .filter { !$0.allSatisfy(FindWords.filler.contains) && seen.insert($0).inserted }.prefix(Self.most))
        guard !words.isEmpty else { return nil }
    }

    // MARK: - 一段字里对得上最多的那一小截

    /// 一小截多宽：一百来个汉字。按 UTF-8 的字节算，一个汉字三个
    static let window = 300
    /// 单个汉字的分量（两字一截的是 1）
    static let singleWeight = 0.35

    /// 一小截：对上的分量加起来多少、对上几截、在哪儿（字节）
    struct Spot: Equatable {
        var weight = 0.0
        var words = 0
        var range = 0..<0
    }

    /// 对得上最重的那一小截；一截都没对上是空的一截。text 要先变小写（ItemSearch.asciiLower，字节数不变）
    static func spot(in text: [UInt8], _ weights: [String: Double], window: Int = window) -> Spot {
        var hits: [(at: Int, word: Int)] = []
        let words = weights.filter { $0.value > 0 }.map { (bytes: Array($0.key.utf8), weight: $0.value) }
        for (index, word) in words.enumerated() { hits += places(of: word.bytes, in: text).map { ($0, index) } }
        hits.sort { $0 < $1 }
        var best = Spot(), have = [Int](repeating: 0, count: words.count), weight = 0.0, count = 0, first = 0
        for hit in hits {
            have[hit.word] += 1
            if have[hit.word] == 1 { (weight, count) = (weight + words[hit.word].weight, count + 1) }
            while hit.at - hits[first].at > window {
                let gone = hits[first].word
                have[gone] -= 1
                if have[gone] == 0 { (weight, count) = (weight - words[gone].weight, count - 1) }
                first += 1
            }
            if weight > best.weight + 1e-9 { best = Spot(weight: weight, words: count, range: hits[first].at..<hit.at + words[hit.word].bytes.count) }
        }
        return best
    }

    /// 一个词在一段字里的每一处
    static func places(of word: [UInt8], in text: [UInt8]) -> [Int] {
        guard !word.isEmpty, word.count <= text.count else { return [] }
        var found: [Int] = []
        text.withUnsafeBufferPointer { text in
            word.withUnsafeBufferPointer { word in
                // 汉字的头两个字节大多一样，先比第三个，省得每处都从头比
                let tell = min(2, word.count - 1), key = word[tell]
                for at in 0...(text.count - word.count) where text[at + tell] == key {
                    if (0..<word.count).allSatisfy({ text[at + $0] == word[$0] }) { found.append(at) }
                }
            }
        }
        return found
    }

    /// 从一段字里截出答案前后那几句，最多 length 个字，两头截了的写「…」；一截都没对上是 nil。
    /// 篇名那几个字整篇都是，靠它定位会落在开头：在这一篇里越少见的分量越重。skipping 里的几行（作者名字、@账号）不算
    func excerpt(of text: String, length: Int, skipping: Set<String> = []) -> String? {
        let text = skipping.isEmpty ? text : text.split(separator: "\n").filter { !skipping.contains(String($0)) }.joined(separator: "\n")
        let bytes = Array(ItemSearch.asciiLower(text).utf8)
        let long = max(1, Double(bytes.count) / Double(Self.window))
        var weights: [String: Double] = [:]
        for (some, share) in [(words, 1), (singles, Self.singleWeight)] {
            for word in some {
                let count = Self.places(of: Array(word.utf8), in: bytes).count
                if count > 0 { weights[word] = share * log(1 + long / Double(count)) }
            }
        }
        let spot = Self.spot(in: bytes, weights, window: min(Self.window, length * 3 / 2))
        guard spot.weight > 0 else { return nil }
        return Self.cut(text, around: spot.range, length: length)
    }

    /// 从 range 前后截 length 个字：前面留三分之一的余地，能从一句的开头起就从那儿起
    private static func cut(_ text: String, around range: Range<Int>, length: Int) -> String {
        guard text.count > length else { return text.split(whereSeparator: \.isNewline).joined(separator: " ") }
        let from = text.utf8.index(text.startIndex, offsetBy: range.lowerBound), to = text.utf8.index(text.startIndex, offsetBy: range.upperBound)
        let room = max(0, length - text.distance(from: from, to: to))
        var start = text.index(from, offsetBy: -(room / 3), limitedBy: text.startIndex) ?? text.startIndex
        if start > text.startIndex, let stop = text[start..<from].firstIndex(where: { "。！？!?；;\n".contains($0) }) { start = text.index(after: stop) }
        let end = text.index(start, offsetBy: length, limitedBy: text.endIndex) ?? text.endIndex
        let part = text[start..<end].split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return (start > text.startIndex ? "…" : "") + part.joined(separator: " ") + (end < text.endIndex ? "…" : "")
    }
}
