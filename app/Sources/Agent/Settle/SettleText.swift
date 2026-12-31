import Foundation

/// 沉淀三步（放哪、查证、写成一页）拼给 AI 的话、读它交回来的，共用的小件。
enum SettleText {
    /// 接着上一回再问一句：上一回交的原样带上（几条消息会接成一段，不带上它不知道是自己说的）
    struct Again: Sendable, Equatable {
        var answer: String
        var ask: String
        /// 带上的是上一回的哪些
        var lead = "你上一回交的是："
        /// 只带不对的那几处时这么说
        static let onlyWrong = "你上一回交的，别的都收下了，只有这几处不对："

        /// 读不出样子的、总共就几行的：说清错在哪，整份重交。能分出是哪几条不对的，只要那几条（StudyPatch、Writer、Verifier）
        static func wrong(_ answer: String, _ troubles: [String]) -> Again {
            .init(answer: answer, ask: "这几处不对：\n" + troubles.map { "- " + $0 }.joined(separator: "\n") + "\n\n照上面的说明改好，整份重新交一遍，别的话不写。")
        }
    }

    /// 一问：说明书在前，材料放在 <材料> 里
    static func question(_ guide: String, _ material: String, again: Again? = nil) -> String {
        let text = guide + "\n\n=====\n<材料>\n" + material + "\n</材料>"
        guard let again else { return text }
        return text + "\n\n=====\n\(again.lead)\n<上一回>\n" + sealed(again.answer) + "\n</上一回>\n\n" + again.ask
    }

    /// 收藏里的字放进材料：压成一行，也写不出 </材料> 来。它跳不出材料那一块，也装不成材料里的另一段
    static func line(_ text: String, limit: Int = 2000) -> String {
        let flat = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " ")
        return sealed(flat.count > limit ? flat.prefix(limit) + "……" : flat)
    }

    /// 我们自己围材料的几个标签，字里写着的换成全角
    static func sealed(_ text: String) -> String {
        text.replacing(/<(\/?(?:材料|上一回))/) { "＜\($0.output.1)" }
    }

    // MARK: - 读回话

    /// 整个包在 ``` 里交回来的，去掉外面那一层
    static func unwrapped(_ answer: String) -> String {
        let text = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.hasPrefix("```"), text.hasSuffix("```"), text.count > 6, let first = text.firstIndex(of: "\n") else { return text }
        let inside = text[text.index(after: first)...].dropLast(3)
        // 里头自己还有一对对的代码块：外面那两个不是一对，不动
        return inside.contains("\n```") ? text : inside.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 一行行，行首的 - > # 和加粗的星号去掉
    static func lines(_ answer: String) -> [String] {
        unwrapped(answer).split(whereSeparator: \.isNewline).map(bare).filter { !$0.isEmpty }
    }

    static func bare(_ line: some StringProtocol) -> String {
        var line = line.trimmingCharacters(in: .whitespaces)
        while let first = line.first, "-*>#•".contains(first) || first.isWhitespace { line.removeFirst() }
        return line
    }

    /// 「归到：放进 T3 › 水温」是（归到，放进 T3 › 水温）。冒号全角半角都认；names 里没有的不算
    static func labelled(_ line: String, _ names: [String]) -> (name: String, value: String)? {
        guard let colon = line.firstIndex(where: { "：:".contains($0) }) else { return nil }
        let name = String(line[..<colon].filter { $0 != "*" && !$0.isWhitespace })
        guard names.contains(name) else { return nil }
        var value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        if value.hasPrefix("**") { value = value.dropFirst(2).trimmingCharacters(in: .whitespaces) }
        return (name, stripped(value))
    }

    /// 说明书里的〔……〕照抄回来的，去掉那一对。「〔名字〕｜收：〔……〕」头一个和最后一个不是一对，不动，拆开以后各段自己去
    static func stripped(_ value: String) -> String {
        guard value.hasPrefix("〔"), value.hasSuffix("〕") else { return value }
        let inside = value.dropFirst().dropLast()
        return inside.contains { "〔〕".contains($0) } ? value : inside.trimmingCharacters(in: .whitespaces)
    }

    /// 照「｜」分开，半角的也认
    static func parts(_ value: String) -> [String] {
        value.split(omittingEmptySubsequences: false) { "｜|".contains($0) }.map { $0.trimmingCharacters(in: .whitespaces) }
    }

    /// 「收：……」「不收：……」去掉前头那几个字
    static func value(_ part: String, _ name: String) -> String? {
        for colon in ["：", ":"] where part.hasPrefix(name + colon) { return part.dropFirst(name.count + 1).trimmingCharacters(in: .whitespaces) }
        return nil
    }

    // MARK: - 代码块

    /// 一行行，各在不在代码块里；``` 那两行算在里头
    static func fenced(_ text: String) -> [(line: Substring, inside: Bool)] {
        var open = false
        return text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map { line in
            let mark = isFence(line), inside = open || mark
            if mark { open.toggle() }
            return (line, inside)
        }
    }

    static func isFence(_ line: some StringProtocol) -> Bool {
        let line = line.drop(while: \.isWhitespace)
        return line.hasPrefix("```") || line.hasPrefix("~~~")
    }

    // MARK: - 一句一句

    /// 正文切成一句句，句号后面的 [^S12] 跟着那一句；换行自己算一截，接起来一字不差
    static func sentences(_ text: String) -> [String] {
        text.matches(of: /[^。！？\n]+[。！？]*(?:\[\^[^\]\s]+\])*|[。！？]+(?:\[\^[^\]\s]+\])*|\n/).map { String($0.output) }
    }

    // MARK: - 比

    /// 去掉空白和标点，大小写、全角半角都统一：比抄的那几个字、比名字是不是同一个。两个数中间的小数点留着，3.5 不是 35；
    /// 中间隔着空白、看不见的空字也认得（网页上的价钱常把 35 和 .99 拆成两截写）
    static func letters(_ text: String) -> String {
        var view = String.UnicodeScalarView(), digit = false, dot = false
        for scalar in text.precomposedStringWithCompatibilityMapping.lowercased().unicodeScalars {
            let number = ("0"..."9").contains(scalar), about = scalar.properties
            if number || about.isAlphabetic || about.numericType != nil {
                if dot, number { view.append(".") }
                (digit, dot) = (number, false)
                view.append(scalar)
            } else if scalar == "." {
                (digit, dot) = (false, digit)
            } else if !about.isWhitespace, about.generalCategory != .format {
                (digit, dot) = (false, false)
            }
        }
        return String(view)
    }

    /// 占几个字：汉字一个算一个，英文词、数一个算两个
    static func width(_ text: String) -> Int {
        text.replacing(/[A-Za-z0-9.]+/, with: "字字").filter { !$0.isWhitespace }.count
    }
}

/// 一问里临时编的号（A1、T3、S12、W2）各叫什么：真的号太长，AI 容易抄错，材料里用短的。
/// 说明书说了给用户看的话里别写号，它还是会写一两回，照这里换成那一处的名字。
struct SettleNumbers: Sendable, Equatable {
    private var calls: [String: String] = [:]

    mutating func add(_ code: String, call: String) { calls[code] = call }

    /// 主干的号：A、B……AA、AB。面 F、还缺 G、新主题 N、新格子 P、说法 S、主题 T、待归类 W 各有各的用处，不拿来当主干；I、O 像数字，也不用
    static func trunk(_ index: Int) -> String {
        let letters = Array("ABCDEHJKLMQRUVXYZ"), last = String(letters[index % letters.count])
        return index < letters.count ? last : trunk(index / letters.count - 1) + last
    }

    /// 给用户看的话里写了号的，换成它的叫法。原文里本来就有的字（S3 存储、T3 航站楼）不动
    func spoken(_ text: String, source: String = "") -> String {
        var shown = "", rest = text.startIndex
        for match in text.matches(of: /[A-Z]+[0-9]+(?:\.[0-9]+)?/) {
            let code = String(match.output), range = match.range
            guard let call = calls[code], !Self.stands(code, in: source) else { continue }
            if range.lowerBound > text.startIndex, Self.joins(text[text.index(before: range.lowerBound)]) { continue }
            if range.upperBound < text.endIndex, Self.joins(text[range.upperBound]) { continue }
            shown += text[rest..<range.lowerBound].trimming(suffix: " ")
            rest = range.upperBound
            while rest < text.endIndex, text[rest] == " " { rest = text.index(after: rest) }
            shown += shown.last == "「" ? call : "「" + call + "」"
        }
        return shown + text[rest...]
    }

    private static func joins(_ letter: Character) -> Bool { letter.isASCII && (letter.isLetter || letter.isNumber) }

    /// 原文里有没有这几个字，前后不连着别的字母、数
    private static func stands(_ code: String, in source: String) -> Bool {
        source.ranges(of: code).contains { range in
            (range.lowerBound == source.startIndex || !joins(source[source.index(before: range.lowerBound)]))
                && (range.upperBound == source.endIndex || !joins(source[range.upperBound]))
        }
    }
}

private extension Substring {
    func trimming(suffix letter: Character) -> Substring {
        var text = self
        while text.last == letter { text.removeLast() }
        return text
    }
}

/// 挑最像的几处：汉字两个两个地比，英文、数一个词一个词地比，少见的对上算得多。
/// 只用来挑给 AI 看什么，不拿分数自动合并。知识库的「找」做好以后，按意思找的和这个合着挑。
struct SettleSimilar: Sendable {
    private let pieces: [[UInt64]]
    private let lengths: [Int]
    /// 每一样在几句里有
    private var seen: [UInt64: Int] = [:]

    init(_ texts: [String]) {
        pieces = texts.map(Self.pieces)
        lengths = texts.map(\.count)
        for one in pieces { for piece in one { seen[piece, default: 0] += 1 } }
    }

    /// 最像的几句是第几个，像的在前。只对上一样的不算：那多半是「可以」「一个」这种
    func best(_ asked: String, _ limit: Int) -> [Int] {
        let asked = Set(Self.pieces(asked))
        guard !asked.isEmpty, limit > 0 else { return [] }
        var found: [(index: Int, score: Double)] = []
        for (index, one) in pieces.enumerated() {
            var shared = 0, score = 0.0
            for piece in one where asked.contains(piece) {
                shared += 1
                score += 1 / Double(seen[piece] ?? 1)
            }
            if shared > 1 { found.append((index, score / Double(20 + lengths[index]).squareRoot())) }
        }
        return found.sorted { ($1.score, $0.index) < ($0.score, $1.index) }.prefix(limit).map(\.index)
    }

    /// 一句话拆成一样样，不重复
    private static func pieces(_ text: String) -> [UInt64] {
        var found: Set<UInt64> = [], last: UInt64?, word: UInt64 = 0, inWord = false
        for scalar in text.lowercased().unicodeScalars {
            let value = UInt64(scalar.value)
            if scalar.isASCII, scalar.properties.isAlphabetic || (48...57).contains(value) {
                word = (word ^ value) &* 0x100_0000_01B3 &+ 0xCBF2_9CE4
                inWord = true
                last = nil
                continue
            }
            if inWord { found.insert(word | 1 << 63) }
            (word, inWord) = (0, false)
            guard scalar.properties.isAlphabetic else {
                last = nil
                continue
            }
            if let last { found.insert(last << 32 | value) }
            last = value
        }
        if inWord { found.insert(word | 1 << 63) }
        return Array(found)
    }
}
