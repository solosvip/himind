import Foundation

/// 随便一页网页上给人看的字，助手上网查的时候读（docs/adr/0032）：一块一行，列表带「- 」，表格一行用「 | 」隔开；脚本、样式、菜单、页脚不要。
/// 网页写成什么样的都有，标签没闭合也得读得出，所以一个标签一个标签往后走，不搭成树。
/// 收藏里的网页不走这里：插件存的时候已经整理过（HTMLToMarkdown）。
struct WebPageText: Equatable, Sendable {
    let title: String
    let text: String

    /// 正文那一块至少这么多字，不到的当没认出来，照整页的来；一页最多留这么多
    private static let enough = 300, longest = 200_000
    /// 菜单这几种，一直没闭合的有过这么多个，后面的不再找：每找一回都要走到页尾
    private static let mostOpen = 20
    /// 里面的字不是给人看的，或者是别处也有一份的
    private static let raw: Set<String> = ["script", "style", "noscript", "template", "svg", "iframe", "textarea", "select", "head"]
    private static let aside: Set<String> = ["nav", "footer", "aside", "button", "dialog"]
    private static let blocks: Set<String> = [
        "p", "div", "section", "article", "main", "header", "footer", "aside", "nav", "figure", "figcaption", "ul", "ol", "li",
        "dl", "dt", "dd", "blockquote", "pre", "table", "tr", "br", "hr", "h1", "h2", "h3", "h4", "h5", "h6", "details",
        "summary", "address", "form", "option",
    ]

    init(html: String) {
        let page = Array(html.utf8.prefix(WebQuotes.largest)), scan = Scan(page: page)
        title = scan.inside("title", from: 0).map { Self.line(scan.text(in: $0, skipping: false)) } ?? ""
        let whole = scan.inside("body", from: 0) ?? 0..<page.count
        // 写明了哪一块是正文的照它；一页好几篇的是一份名单，照整页
        let articles = scan.all("article", in: whole), main = scan.inside("main", from: whole.lowerBound)
        let marked = [articles.count == 1 ? articles.first : nil, main].compactMap(\.self)
            .map { Self.lines(scan.text(in: $0)) }
            .first { $0.count >= Self.enough }
        text = String((marked ?? Self.lines(scan.text(in: whole))).prefix(Self.longest))
    }

    init(title: String, text: String) { (self.title, self.text) = (Self.line(title), String(Self.lines(text).prefix(Self.longest))) }

    /// 一小截网页上的字，写成一行
    static func plain(_ html: some StringProtocol) -> String {
        let page = Array(html.utf8)
        return line(Scan(page: page).text(in: 0..<page.count))
    }

    private static func line(_ text: String) -> String { text.split(whereSeparator: \.isWhitespace).joined(separator: " ") }

    /// 一行一个链接的那种：先带着记号，看完是不是菜单再去掉
    private static let link: Character = "\u{1}"
    /// 挨着这么多个链接、平均不到这么多字，是菜单（选语言、选地区），不是正文里列的
    private static let menu = (count: 12, letters: 12)

    /// 每行的空白并成一个，空行去掉，挨着的两行一样的只留一行（手机、电脑各画一份的）
    private static func lines(_ text: String) -> String {
        var kept: [String] = [], links: [String] = []
        func settle() {
            if links.count < menu.count || links.reduce(0, { $0 + $1.count }) >= links.count * (menu.letters + 2) { kept += links }
            links = []
        }
        for one in text.split(whereSeparator: \.isNewline) {
            let isLink = one.contains(link), one = line(one.filter { $0 != link }).trimmingCharacters(in: CharacterSet(charactersIn: " |"))
            guard !one.isEmpty, one != "-", one != (links.last ?? kept.last) else { continue }
            if isLink { links.append(one) } else {
                settle()
                kept.append(one)
            }
        }
        settle()
        return kept.joined(separator: "\n")
    }

    // MARK: - 一个标签一个标签往后走

    private struct Tag {
        let name: String, closing: Bool
        /// 「>」后面那个字
        let end: Int
    }

    private final class Scan {
        let page: [UInt8]
        /// 脚本这几种，从哪儿往后再没有闭合的了：不记着，写坏的一页里每个都要走到页尾，几千个就把后台卡住
        private var unclosed: [String: Int] = [:]

        init(page: [UInt8]) { self.page = page }

        /// 从 at 起的那个标签；不是标签的是 nil。属性里带着「>」的，引号里的不算
        func tag(_ at: Int) -> Tag? {
            var index = at + 1
            guard page[at] == UInt8(ascii: "<"), index < page.count else { return nil }
            let closing = page[index] == UInt8(ascii: "/")
            if closing { index += 1 }
            let start = index
            while index < page.count, Self.isName(page[index]) { index += 1 }
            guard index > start, Self.isLetter(page[start]) else { return nil }
            let name = String(decoding: page[start..<index], as: UTF8.self).lowercased()
            var quote: UInt8?
            while index < page.count {
                let byte = page[index]
                index += 1
                if let open = quote { if byte == open { quote = nil } } else if byte == UInt8(ascii: "\"") || byte == UInt8(ascii: "'") {
                    // 只有等号后面的才是引号：「it's」这种漏在标签里的别当成一直没关
                    if page[index - 2] == UInt8(ascii: "=") { quote = byte }
                } else if byte == UInt8(ascii: ">") { break }
            }
            return Tag(name: name, closing: closing, end: index)
        }

        /// 注释、<!doctype> 这些到哪为止
        func mark(_ at: Int) -> Int? {
            guard at + 1 < page.count, page[at] == UInt8(ascii: "<"), page[at + 1] == UInt8(ascii: "!") || page[at + 1] == UInt8(ascii: "?") else { return nil }
            let dashes = Array("-->".utf8)
            guard page[at...].starts(with: Array("<!--".utf8)) else { return (page[at...].firstIndex(of: UInt8(ascii: ">")) ?? page.count - 1) + 1 }
            var index = at + 4
            while index + 3 <= page.count {
                if page[index] == dashes[0], page[index + 1] == dashes[1], page[index + 2] == dashes[2] { return index + 3 }
                index += 1
            }
            return page.count
        }

        /// 从 at 起头一个叫这个名字的，里面那一截；没有这样的、没有闭合的是 nil
        func inside(_ name: String, from at: Int) -> Range<Int>? { next(name, at, page.count) }

        func all(_ name: String, in range: Range<Int>) -> [Range<Int>] {
            var found: [Range<Int>] = [], at = range.lowerBound
            while let one = next(name, at, range.upperBound) {
                found.append(one)
                at = one.upperBound
            }
            return found
        }

        private func next(_ name: String, _ at: Int, _ end: Int) -> Range<Int>? {
            var index = at
            while index < end {
                if let after = mark(index) { index = after } else if let tag = tag(index) {
                    if tag.name == name, !tag.closing { return close(name, tag.end).map { tag.end..<$0.start } }
                    index = !tag.closing && WebPageText.raw.contains(tag.name) && tag.name != "head" ? close(tag.name, tag.end)?.end ?? tag.end : tag.end
                } else { index += 1 }
            }
            return nil
        }

        /// 和它配对的那个闭合标签从哪到哪。脚本里的字不当标签看，头一个闭合的就是
        private func close(_ name: String, _ at: Int) -> (start: Int, end: Int)? {
            var index = at, depth = 1
            if WebPageText.raw.contains(name) {
                if let from = unclosed[name], at >= from { return nil }
                let last = Array("</\(name)".utf8)
                while let found = page[index...].firstIndex(of: UInt8(ascii: "<")) {
                    if isSame(last, at: found), let tag = tag(found), tag.name == name { return (found, tag.end) }
                    index = found + 1
                }
                unclosed[name] = at
                return nil
            }
            while index < page.count {
                if let after = mark(index) { index = after } else if let tag = tag(index) {
                    if tag.name == name { depth += tag.closing ? -1 : 1 }
                    if depth == 0 { return (index, tag.end) }
                    index = tag.end
                } else { index += 1 }
            }
            return nil
        }

        /// 从 at 起头一样东西是不是链接
        private func opensLink(_ at: Int) -> Bool {
            let next = page[at...].prefix(400).firstIndex { ![0x20, 0x0A, 0x09, 0x0D].contains($0) }
            return next.flatMap(tag)?.name == "a"
        }

        /// 从 at 起是不是这几个字，大小写不分
        private func isSame(_ word: [UInt8], at: Int) -> Bool {
            at + word.count <= page.count
                && word.indices.allSatisfy { page[at + $0] == word[$0] || (Self.isLetter(word[$0]) && page[at + $0] | 0x20 == word[$0]) }
        }

        /// 这一截里的字，块和块之间换行。skipping 是菜单、页脚这些要不要跳过
        func text(in range: Range<Int>, skipping: Bool = true) -> String {
            var out: [UInt8] = [], at = range.lowerBound, open = 0
            out.reserveCapacity(range.count / 3)
            while at < range.upperBound {
                switch page[at] {
                case UInt8(ascii: "<"):
                    if let after = mark(at) { at = after } else if let tag = tag(at) {
                        at = tag.end
                        let isRaw = WebPageText.raw.contains(tag.name), skips = !tag.closing && (isRaw || (skipping && WebPageText.aside.contains(tag.name)))
                        // 一直没闭合的不跳：跳了后面的正文就都没了
                        if skips, isRaw || open < WebPageText.mostOpen {
                            if let end = close(tag.name, tag.end)?.end { at = end } else { open += 1 }
                        }
                        if WebPageText.blocks.contains(tag.name) || skips { out.append(UInt8(ascii: "\n")) }
                        if !tag.closing, tag.name == "li" { out += (opensLink(at) ? "\(WebPageText.link)- " : "- ").utf8 }
                        if tag.closing, tag.name == "td" || tag.name == "th" { out += " | ".utf8 }
                    } else {
                        out.append(page[at])
                        at += 1
                    }
                case UInt8(ascii: "&"):
                    let (letters, end) = WebPageText.entity(page, at)
                    out += letters
                    at = end
                // 源码里的换行不是给人看的换行
                case UInt8(ascii: "\n"), UInt8(ascii: "\r"), UInt8(ascii: "\t"):
                    out.append(UInt8(ascii: " "))
                    at += 1
                default:
                    out.append(page[at])
                    at += 1
                }
            }
            return String(decoding: out, as: UTF8.self)
        }

        private static func isLetter(_ byte: UInt8) -> Bool { (0x61...0x7A).contains(byte | 0x20) }
        private static func isName(_ byte: UInt8) -> Bool {
            isLetter(byte) || (0x30...0x39).contains(byte) || byte == UInt8(ascii: "-") || byte == UInt8(ascii: ":")
        }
    }

    /// 标点、钱的符号照原样换回来；别的（字母带的声调、写成数字的）和查证那边用同一份
    private static func entity(_ page: [UInt8], _ at: Int) -> ([UInt8], Int) {
        if let end = page[at...].prefix(10).firstIndex(of: UInt8(ascii: ";")), let one = marks[String(decoding: page[(at + 1)..<end], as: UTF8.self)] {
            return (Array(one.utf8), end + 1)
        }
        return PageWords.entity(page, at)
    }

    private static let marks = [
        "nbsp": " ", "ensp": " ", "emsp": " ", "quot": "\"", "apos": "'", "ldquo": "“", "rdquo": "”", "lsquo": "‘", "rsquo": "’", "laquo": "«",
        "raquo": "»", "mdash": "—", "ndash": "–", "hellip": "…", "middot": "·", "bull": "•", "yen": "¥", "euro": "€", "pound": "£",
        "cent": "¢", "copy": "©", "reg": "®", "trade": "™", "deg": "°", "times": "×", "divide": "÷", "plusmn": "±", "frac12": "½",
        "sup2": "²", "sup3": "³", "micro": "µ", "rarr": "→", "larr": "←",
    ]
}
