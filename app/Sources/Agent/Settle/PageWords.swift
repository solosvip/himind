import Foundation

/// 一页上的字，拿来找一句照抄的话在不在。标签、空白、标点、看不见的空字都去掉再比：抄的时候最容易差这些。
/// 有两份：画出来的字；连脚本里的也算上的（有的网页把正文写在脚本里，打开了才画）。后一份只在前一份找不到时才算。
struct PageWords {
    /// 字不到这么多、又写着要验证的，是一张验证页，不是「这一页没有这句」；几乎没有字的，正文多半要跑过脚本才有
    static let few = 3000
    static let empty = 200
    /// 一个链接的网址最多这么长
    private static let longestLink = 1000

    private let page: [UInt8]
    private let shown: Data
    /// 打开来是登录、验证，或者是空的
    let blocked: Bool

    init(html: String) {
        page = Array(html.utf8)
        let text = Self.stripped(page, scripts: false)
        shown = Self.plain(text)
        let letters = String(decoding: shown, as: UTF8.self).unicodeScalars.count
        blocked = letters < Self.empty || (letters < Self.few && Self.wall(String(decoding: text, as: UTF8.self)))
    }

    /// 本来就是一段字的（PDF、纯文本）
    init(text: String) {
        page = []
        shown = Self.plain(Array(text.utf8))
        blocked = shown.isEmpty
    }

    /// 几句话各在不在。中间跳过的用「……」，前后分开找
    func has(_ quotes: [String]) -> [Bool] {
        let asked = quotes.map(Self.parts)
        var found = asked.map { Self.all($0, in: shown) }
        guard found.contains(false), !page.isEmpty else { return found }
        // 脚本里那一份常把标签也写成实体字（&lt;p&gt;），所以去两遍
        let whole = Self.plain(Self.stripped(Self.stripped(Self.unescaped(Self.unescaped(page)), scripts: true), scripts: true))
        for index in found.indices where !found[index] { found[index] = Self.all(asked[index], in: whole) }
        return found
    }

    private static func all(_ parts: [Data], in words: Data) -> Bool { !parts.isEmpty && parts.allSatisfy { words.range(of: $0) != nil } }

    /// 原话照「……」分成几段。抄的时候写成 MD 链接的，只留字
    private static func parts(_ quote: String) -> [Data] {
        quote.replacing(/\]\([^)]*\)/, with: "]").split(separator: /…+|\.{3,}/).map { plain(Array($0.utf8)) }.filter { !$0.isEmpty }
    }

    /// 只留字和数；[12] 这种脚注号、MD 链接的网址也不要：网页的原文里写着短网址，抄下来的写全了
    private static func plain(_ text: [UInt8]) -> Data {
        var kept: [UInt8] = [], at = 0
        kept.reserveCapacity(text.count)
        while at < text.count {
            let end: Int? = switch text[at] {
            case UInt8(ascii: "["): noteEnd(text, at)
            case UInt8(ascii: "]"): linkEnd(text, at)
            default: nil
            }
            if let end { at = end } else {
                kept.append(text[at])
                at += 1
            }
        }
        return Data(SettleText.letters(String(decoding: kept, as: UTF8.self)).utf8)
    }

    private static func noteEnd(_ text: [UInt8], _ start: Int) -> Int? {
        var at = start + 1, digits = 0
        while at < text.count, at - start < 12 {
            switch text[at] {
            case UInt8(ascii: "0")...UInt8(ascii: "9"): digits += 1
            case UInt8(ascii: " "): break
            case UInt8(ascii: "]"): return (1...3).contains(digits) ? at + 1 : nil
            default: return nil
            }
            at += 1
        }
        return nil
    }

    /// [说明](https://……) 里从 ] 到 ) 的那一截
    private static func linkEnd(_ text: [UInt8], _ start: Int) -> Int? {
        guard start + 1 < text.count, text[start + 1] == UInt8(ascii: "(") else { return nil }
        let end = text[start...].prefix(longestLink).firstIndex { $0 == UInt8(ascii: ")") || $0 == UInt8(ascii: "\n") }
        return end.flatMap { text[$0] == UInt8(ascii: ")") ? $0 + 1 : nil }
    }

    private static func wall(_ text: String) -> Bool {
        let text = text.lowercased()
        return ["captcha", "checking your browser", "client challenge", "just a moment", "enable javascript", "verify you are human", "unusual traffic",
                "access denied", "log in to continue", "sign in to continue", "不是机器人", "安全验证", "环境异常", "访问过于频繁", "登录后查看", "请先登录"]
            .contains { text.contains($0) }
    }

    // MARK: - 去标签

    /// 标签、注释换成一个空格，实体字换回来。scripts 是脚本、样式里的字留不留
    static func stripped(_ page: [UInt8], scripts: Bool) -> [UInt8] {
        var text: [UInt8] = [], at = 0
        text.reserveCapacity(page.count / 2)
        while at < page.count {
            switch page[at] {
            case UInt8(ascii: "<") where at + 1 < page.count && opens(page[at + 1]):
                if starts(page, at, "<!--") {
                    at = after("-->", page, at + 4) ?? page.count
                } else {
                    let name = scripts ? nil : ["script", "style"].first { isTag(page, at + 1, $0) }
                    guard let end = after(">", page, at) else { return text }
                    at = name.map { after("</" + $0, page, end).flatMap { after(">", page, $0) } ?? page.count } ?? end
                }
                text.append(UInt8(ascii: " "))
            case UInt8(ascii: "&"):
                let (letters, end) = entity(page, at)
                text += letters
                at = end
            default:
                text.append(page[at])
                at += 1
            }
        }
        return text
    }

    private static func opens(_ byte: UInt8) -> Bool { isLetter(byte) || "/!?".utf8.contains(byte) }

    /// 是 <style …>，不是 <style-guide>
    private static func isTag(_ page: [UInt8], _ at: Int, _ name: String) -> Bool {
        let next = at + name.utf8.count
        return next < page.count && starts(page, at, name) && !isLetter(page[next]) && page[next] != UInt8(ascii: "-")
    }

    private static func isLetter(_ byte: UInt8) -> Bool { (0x61...0x7A).contains(byte | 0x20) }

    /// 从 at 开始是不是这几个字，大小写不分
    private static func starts(_ page: [UInt8], _ at: Int, _ word: String) -> Bool {
        let word = Array(word.utf8)
        guard at + word.count <= page.count else { return false }
        return word.indices.allSatisfy { page[at + $0] == word[$0] || (isLetter(word[$0]) && page[at + $0] | 0x20 == word[$0]) }
    }

    /// 这几个字往后头一回出现，到它后面为止
    private static func after(_ word: String, _ page: [UInt8], _ start: Int) -> Int? {
        let first = word.utf8.first!, count = word.utf8.count
        var at = start
        while at + count <= page.count {
            if page[at] == first, starts(page, at, word) { return at + count }
            at += 1
        }
        return nil
    }

    /// &#27700; 换成「水」，&eacute; 换成 é；别的标点、符号比的时候反正不要，换成空格。不是实体字的，那个 & 照留
    private static func entity(_ page: [UInt8], _ at: Int) -> ([UInt8], Int) {
        guard let end = page[at...].prefix(12).firstIndex(of: UInt8(ascii: ";")), end > at + 1 else { return ([page[at]], at + 1) }
        let name = String(decoding: page[(at + 1)..<end], as: UTF8.self)
        guard name.wholeMatch(of: /#?[A-Za-z0-9]+/) != nil else { return ([page[at]], at + 1) }
        if name.hasPrefix("#") {
            let number = name.dropFirst(), hex = number.first == "x" || number.first == "X"
            return (UInt32(hex ? number.dropFirst() : number, radix: hex ? 16 : 10).flatMap(Unicode.Scalar.init).map(bytes) ?? [], end + 1)
        }
        if let one = ["amp": "&", "lt": "<", "gt": ">"][name] { return (Array(one.utf8), end + 1) }
        let marks: [String: Unicode.Scalar] = ["grave": "\u{300}", "acute": "\u{301}", "circ": "\u{302}", "tilde": "\u{303}", "uml": "\u{308}",
                                               "ring": "\u{30A}", "cedil": "\u{327}", "caron": "\u{30C}"]
        guard let mark = marks[String(name.dropFirst())] else { return ([UInt8(ascii: " ")], end + 1) }
        return ([page[at + 1]] + bytes(mark), end + 1)
    }

    private static func bytes(_ scalar: Unicode.Scalar) -> [UInt8] { Array(String(scalar).utf8) }

    // MARK: - 脚本里的字

    /// 脚本里的字写成 \u6c34、\n、\/ 这样，换回来。有的包了两层，所以要过两遍
    static func unescaped(_ page: [UInt8]) -> [UInt8] {
        guard page.contains(UInt8(ascii: "\\")) else { return page }
        var text: [UInt8] = [], at = 0
        text.reserveCapacity(page.count)
        while at < page.count {
            guard page[at] == UInt8(ascii: "\\"), at + 1 < page.count else {
                text.append(page[at])
                at += 1
                continue
            }
            let (letters, count) = escape(page, at)
            text += letters
            at += count
        }
        return text
    }

    /// 一个转义写的是什么、占几个字
    private static func escape(_ page: [UInt8], _ at: Int) -> ([UInt8], Int) {
        let next = page[at + 1]
        guard next == UInt8(ascii: "u"), let one = hex(page, at + 2) else { return ("nrt".utf8.contains(next) ? [UInt8(ascii: " ")] : [next], 2) }
        // 一个字写成前后两截的（表情、生僻字）
        if (0xD800..<0xDC00).contains(one), starts(page, at + 6, "\\u"), let two = hex(page, at + 8), (0xDC00..<0xE000).contains(two) {
            return (Unicode.Scalar(0x10000 + (one - 0xD800) << 10 + (two - 0xDC00)).map(bytes) ?? [], 12)
        }
        return (Unicode.Scalar(one).map(bytes) ?? [], 6)
    }

    private static func hex(_ page: [UInt8], _ at: Int) -> UInt32? {
        guard at + 4 <= page.count else { return nil }
        return UInt32(String(decoding: page[at..<(at + 4)], as: UTF8.self), radix: 16)
    }
}
