import Foundation

/// AI 写给用户看的一两句话（说法、为什么、还缺什么），末尾的标点收拾成一个样：不然列在一起，有的带句号、有的不带、有的断在冒号上。
/// 照抄的原话、主题页的正文、用户自己写的字不经过这里。
enum KnowledgeWording {
    /// 断在这几样上的，后面本来还有话
    private static let open: Set<Character> = ["。", "；", "，", "、", "："]
    /// 自己就收得住尾的
    private static let closed: Set<Character> = ["！", "？", "!", "?", "…"]

    /// 只有一句的，末尾不带句号；里头分了几句的带上
    static func ended(_ text: String) -> String {
        let text = bare(text)
        guard let last = text.last, !closed.contains(last) else { return text }
        // 句号后面还有字，才算分了几句；后面只是引号、括号的，是引着的那句自己的
        return text.contains(/[。！？][^」』”’）)\]]/) ? text + "。" : text
    }

    /// 几截接成一句：每一截自己带的句末标点先去掉（不然接出来是「。；」）
    static func joined(_ parts: [String]) -> String {
        ended(parts.map(bare).filter { !$0.isEmpty }.joined(separator: "；"))
    }

    /// 待归类里的一摞为什么放在这儿：树上没有 AI 想放的那一处；没说想放哪的，也说一声
    static func homeless(_ wants: String?) -> String {
        wants.map { "现有的主干、分支里没有「\($0)」" } ?? "还没有合适的主干或分支"
    }

    /// 归在一页下面的几页，写在那一页里时叫什么：和它的名字、别的叫法重的开头不写，末尾括号里的不写。
    /// 「陆小满的过敏和忌口」在「陆小满」下面写「过敏和忌口」。名字后面接着「的」、冒号、空格、括号的才算重了开头：
    /// 「小林家河边的店面」在「小林」下面去掉两个字就念不通。剩下的认不出是什么、和旁边的一样的，照写全名（不在里面）
    static func shorts(_ pages: [(id: String, name: String)], under names: [String]) -> [String: String] {
        let shorts = pages.map { (id: $0.id, name: $0.name, short: short($0.name, under: names)) }
        let times = Dictionary(shorts.map { ($0.short, 1) }, uniquingKeysWith: +)
        return shorts.reduce(into: [:]) { found, one in if one.short != one.name, times[one.short] == 1 { found[one.id] = one.short } }
    }

    private static func short(_ name: String, under names: [String]) -> String {
        var short = name
        for above in names where !above.isEmpty && name.hasPrefix(above) {
            let after = name.dropFirst(above.count)
            guard let next = after.first, "的：: （".contains(next) else { continue }
            var rest = after.drop { "的：: ".contains($0) }
            if rest.first == "（", rest.last == "）", rest.count(where: { $0 == "（" }) == 1 { rest = rest.dropFirst().dropLast() }
            // 剩一个字、剩个英文词或者版本号的，单看认不出是什么
            guard rest.count > 1, rest.first.map({ $0.unicodeScalars.contains { $0.properties.isIdeographic } }) == true else { continue }
            short = String(rest)
            break
        }
        let bare = String(short.replacing(/（[^（）]*）$/, with: ""))
        return bare.count > 1 && !names.contains(bare) ? bare : short
    }

    /// 提到一句话只写开头：不超过 24 个汉字宽，英文、数字窄，两个抵一个。断在停顿的地方；停顿太靠前的不算，剩那几个字认不出是哪一句。
    /// 没有停顿的照宽度断，断在英文词、型号中间的退到它前面
    static func head(of text: String) -> String {
        let limit = 24.0
        guard width(text) > limit else { return text }
        var end = text.startIndex, wide = 1.0
        while end < text.endIndex, wide + width(text[end...end]) <= limit { (wide, end) = (wide + width(text[end...end]), text.index(after: end)) }
        let head = text[..<end], pause = head.lastIndex { "，。；：、！？".contains($0) }
        let split = head.last.map(isWord) == true && text[end...].first.map(isWord) == true
        let cuts = [pause, split ? head.lastIndex { !isWord($0) }.map(head.index(after:)) : nil].compactMap { $0.map { head[..<$0] } }
        return (cuts.first { width($0) * 2 >= limit } ?? head).trimmingCharacters(in: .whitespaces) + "…"
    }

    private static func width(_ text: Substring) -> Double { text.reduce(0) { $0 + (isNarrow($1) ? 0.5 : 1) } }
    private static func width(_ text: String) -> Double { width(text[...]) }
    private static func isNarrow(_ one: Character) -> Bool { (one.unicodeScalars.first?.value ?? 0) < 0x1100 }
    private static func isWord(_ one: Character) -> Bool { isNarrow(one) && !one.isWhitespace }

    /// 一回里动了哪几样，写成一行。挨着的同一个动作只写一遍：「补充「甲」」「补充「乙」」写成「补充「甲」「乙」」
    static func did(_ parts: [String]) -> String {
        func verb(_ part: String) -> Substring? { part.wholeMatch(of: /([^「」]+)(?:「[^「」]*」)+/)?.output.1 }
        var lines: [String] = []
        for part in parts {
            if let last = lines.last, let said = verb(part), verb(last) == said {
                lines[lines.count - 1] = last + part.dropFirst(said.count)
            } else {
                lines.append(part)
            }
        }
        return lines.joined(separator: "；")
    }

    private static func bare(_ text: String) -> String {
        var text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        while let last = text.last, open.contains(last) || last.isWhitespace { text.removeLast() }
        return text
    }
}

// MARK: - 是谁说的

/// 树上一句凭什么站得住，没有 AI 写的理由时 himind 自己写的那几种
extension KnowledgeWording {
    /// 只有一处来源的：是谁说的；不知道是谁的只说一处。hazy：还有几处也这么说，可没写是谁，算不出是不是另一个人
    static func alone(_ name: String?, hazy: Bool = false) -> String {
        guard let name, !name.isEmpty else { return hazy ? "几处都没写是谁说的" : "仅一处来源" }
        return amid("仅", name, hazy ? "一处写明是谁说的" : "一处来源")
    }

    /// 是上面 hazy 的那两种：不止一处这么说，有的没写是谁，认不出是不是同一个人
    static func isHazy(_ why: String) -> Bool { why == alone(nil, hazy: true) || (why.hasPrefix("仅") && why.hasSuffix("一处写明是谁说的")) }

    /// 没有一处直接这么说，是照别的一条推出来的：why 是推的理由
    static func derived(_ why: String) -> String {
        let why = ended(why)
        return why.isEmpty ? "由 AI 推断，原文没有直接说" : "由 AI 推断，原文没有直接说：" + why
    }

    /// 几个不相干的人都这么说：写头两个
    static func agreed(_ names: [String]) -> String {
        names.count > 2 ? names.prefix(2).joined(separator: "、") + "等 \(names.count) 人都这么说" : amid("", names.joined(separator: "、"), "都这么说")
    }

    /// 一句看法是谁的。转述别人的写那个人，发帖人只写成转述；那个人常记成「某某的推文」「某某专访」，所以是「出自」，不接「的」
    static func opinion(of author: String, relayed: Bool, who: String?) -> String {
        guard relayed else { return author.isEmpty ? "个人观点" : amid("", author, "的个人观点") }
        let who = who ?? ""
        return ["个人观点", who.isEmpty ? "" : amid("出自", who, ""), author.isEmpty || author == who ? "" : amid("", author, "转述")]
            .filter { !$0.isEmpty }.joined(separator: "，")
    }

    /// 以前写下的，照现在的写法重写一遍；不是上面那几种的（AI 写的、用户改的）是 nil
    static func renamed(_ why: String, author: String, relayed: Bool, who: String?) -> String? {
        if why == (author.isEmpty ? "个人观点" : "\(author)的个人观点") { return opinion(of: author, relayed: relayed, who: who) }
        for name in [author, who ?? ""] where !name.isEmpty {
            let old = "仅\(name)一处来源"
            if why.hasPrefix(old) { return alone(name) + why.dropFirst(old.count) }
        }
        return nil
    }

    /// 名字夹在一句汉字里：英文、数字打头收尾的，和挨着的汉字空一格；挨着标点的不空。名字里头照他自己写的，不动
    private static func amid(_ before: String, _ name: String, _ after: String) -> String {
        before + gap(before.last, name.first) + name + gap(after.first, name.last) + after
    }

    private static func gap(_ word: Character?, _ edge: Character?) -> String {
        guard let word, let edge else { return "" }
        return ChineseText.hasHan(String(word)) && isWord(edge) ? " " : ""
    }
}
