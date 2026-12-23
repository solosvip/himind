import Foundation

/// 整页打包里的样式（docs/adr/0019）改成放进框里也对的样子。只动三样，别的一个字不改：
///   - 地址：url(…)、@import 指的换成本地那一份；
///   - 跟屏幕高度走的尺寸（vh 这类）换成存的那一刻的屏幕：框和内容一样高，照框算会越撑越高；@media 里问屏幕多高、横竖的也照那一刻答；
///   - 字体（@font-face）：包里不带，挑一种格式补下，这一页用不到的那些字的不要。
/// 选择器一个字不碰（Tailwind 这类的类名里就写着 100vh）。
struct PageStyle {
    /// 存的那一刻网页那一块多宽多高
    struct Screen: Sendable, Equatable {
        var width: Double
        var height: Double
    }

    enum Use { case picture, sheet, font }

    let screen: Screen
    /// 样式里写的一个地址换成什么；nil 是照原样留着
    let swap: (String, Use) -> String?
    /// 这一页有没有用到 unicode-range 写的那些字
    let shows: ([ClosedRange<UInt32>]) -> Bool

    private typealias Bytes = [UInt8]

    /// 一整份样式表
    func sheet(_ text: String) -> String {
        let bytes = Bytes(text.utf8)
        var out = Bytes()
        out.reserveCapacity(bytes.count)
        var from = 0
        var at = 0
        var depth = 0
        while at < bytes.count {
            switch bytes[at] {
            case UInt8(ascii: "("), UInt8(ascii: "["): depth += 1; at += 1
            case UInt8(ascii: ")"), UInt8(ascii: "]"): depth = max(0, depth - 1); at += 1
            case UInt8(ascii: "{") where depth == 0:
                let head = bytes[from..<at]
                if Self.word(head) == "@font-face" {
                    let end = Self.blockEnd(bytes, at + 1)
                    out += head + Bytes("{".utf8) + face(bytes[(at + 1)..<end])
                    at = end
                } else {
                    out += Self.word(head).hasPrefix("@media") ? media(head) : Bytes(head)
                    out.append(bytes[at])
                    at += 1
                }
                from = at
            case UInt8(ascii: ";") where depth == 0, UInt8(ascii: "}") where depth == 0:
                // 开头写编码的那一句整个去掉，分号也不留：留着的话后面第一条规则就作废了
                if !Self.word(bytes[from..<at]).hasPrefix("@charset") { out += statement(bytes[from..<at]) + [bytes[at]] }
                at += 1
                from = at
            default: at = Self.skip(bytes, at)
            }
        }
        out += statement(bytes[from...])
        return String(decoding: out, as: UTF8.self)
    }

    /// 写在标签 style="…" 里的
    func inline(_ text: String) -> String {
        String(decoding: declaration(Bytes(text.utf8)[...]), as: UTF8.self)
    }

    // MARK: - 一句一句

    private func statement(_ piece: ArraySlice<UInt8>) -> Bytes {
        let word = Self.word(piece)
        guard word.hasPrefix("@import") else { return declaration(piece) }
        return replacing(piece, use: .sheet, strings: true)
    }

    private func declaration(_ piece: ArraySlice<UInt8>) -> Bytes { lengths(replacing(piece, use: .picture, strings: false)) }

    /// 一段里的 url(…) 换掉；strings：第一个引号里的也是地址（@import "a.css"）
    private func replacing(_ piece: ArraySlice<UInt8>, use: Use, strings: Bool) -> Bytes {
        var out = Bytes()
        var at = piece.startIndex
        var pending = strings
        while at < piece.endIndex {
            if let (address, end) = Self.address(piece, at) {
                out += Self.written(swap(address, use)) ?? Bytes(piece[at..<end])
                at = end
                pending = false
            } else if pending, let end = Self.stringEnd(piece, at) {
                out += Self.written(swap(Self.unescaped(piece[(at + 1)..<(end - 1)]), use)) ?? Bytes(piece[at..<end])
                at = end
                pending = false
            } else {
                let next = Self.skip(piece, at)
                out += piece[at..<next]
                at = next
            }
        }
        return out
    }

    // MARK: - 跟屏幕走的

    private static let heights: Set<String> = ["vh", "svh", "lvh", "dvh", "vb"]
    private static let least: Set<String> = ["vmin", "svmin", "lvmin", "dvmin"]
    private static let most: Set<String> = ["vmax", "svmax", "lvmax", "dvmax"]

    private func lengths(_ bytes: Bytes) -> Bytes {
        var out = Bytes()
        out.reserveCapacity(bytes.count)
        var at = 0
        while at < bytes.count {
            let byte = bytes[at]
            let starts = Self.digit(byte) || (byte == UInt8(ascii: ".") && at + 1 < bytes.count && Self.digit(bytes[at + 1]))
            guard starts, !Self.inName(bytes, before: at) else {
                let next = Self.skip(bytes[...], at)
                // 名字里的数字（grid-2vh）整个名字一起跳过
                out += bytes[at..<next]
                at = next
                continue
            }
            var end = at
            while end < bytes.count, Self.digit(bytes[end]) || bytes[end] == UInt8(ascii: ".") { end += 1 }
            var unitEnd = end
            while unitEnd < bytes.count, Self.letter(bytes[unitEnd]) { unitEnd += 1 }
            let unit = String(decoding: bytes[end..<unitEnd], as: UTF8.self).lowercased()
            let side: Double? = Self.heights.contains(unit) ? screen.height
                : Self.least.contains(unit) ? min(screen.width, screen.height) : Self.most.contains(unit) ? max(screen.width, screen.height) : nil
            if let side, let value = Double(String(decoding: bytes[at..<end], as: UTF8.self)) {
                out += Bytes((String(format: "%g", value * side / 100) + "px").utf8)
            } else {
                out += bytes[at..<unitEnd]
            }
            at = unitEnd
        }
        return out
    }

    /// 这个数字前面连着名字（grid-2、#a1、\31）：不是一个长度。前面是正负号的看符号再前面
    private static func inName(_ bytes: Bytes, before at: Int) -> Bool {
        guard at > 0 else { return false }
        let last = bytes[at - 1]
        if last == UInt8(ascii: "-") || last == UInt8(ascii: "+") { return at > 1 && (named(bytes[at - 2]) || bytes[at - 2] == UInt8(ascii: "-")) }
        return named(last)
    }

    /// @media 里问屏幕多高、横竖的：照存的那一刻答
    private func media(_ head: ArraySlice<UInt8>) -> Bytes {
        let yes = "(min-width:0px)", no = "(max-width:0px)"
        var text = String(decoding: head, as: UTF8.self)
        text = text.replacing(/(?i)\(\s*(min|max)-(?:device-)?height\s*:\s*([\d.]+)(px|em|rem)\s*\)/) { match in
            let asked = (Double(match.2) ?? 0) * (match.3.lowercased() == "px" ? 1 : 16)
            return (match.1.lowercased() == "min" ? screen.height >= asked : screen.height <= asked) ? yes : no
        }
        text = text.replacing(/(?i)\(\s*orientation\s*:\s*(portrait|landscape)\s*\)/) { match in
            (match.1.lowercased() == "portrait") == (screen.height >= screen.width) ? yes : no
        }
        return Bytes(text.utf8)
    }

    // MARK: - 字体

    /// 一种字体写了几种格式的，只要一种（woff2 最小，苹果内核都认）；写了管哪些字、这一页一个都没有的不下
    private func face(_ body: ArraySlice<UInt8>) -> Bytes {
        let text = String(decoding: body, as: UTF8.self)
        if let range = text.firstMatch(of: /(?i)unicode-range\s*:\s*([^;}]+)/), !shows(Self.ranges(String(range.1))) { return Bytes(body) }
        var found: [(String, Int)] = []
        var at = body.startIndex
        while at < body.endIndex {
            guard let (address, end) = Self.address(body, at) else { at = Self.skip(body, at); continue }
            let tail = String(decoding: body[end..<min(end + 24, body.endIndex)], as: UTF8.self).lowercased()
            found.append((address, Self.rank(address.lowercased(), tail)))
            at = end
        }
        guard let best = found.min(by: { $0.1 < $1.1 }), let local = swap(best.0, .font) else { return Bytes(body) }
        // 只留挑中的那一种：别的地址都在网上，框里读不到
        let kept = text.replacing(/(?i)(^|;)\s*src\s*:[^;]*(?:;(?=base64)[^;]*)*/) { String($0.1) }
        return Bytes("src:url(\"\(local)\");".utf8) + Bytes(kept.trimmingCharacters(in: CharacterSet(charactersIn: "; \n\t")).utf8)
    }

    private static func rank(_ address: String, _ tail: String) -> Int {
        for (rank, kind) in ["woff2", "woff", "truetype", "opentype"].enumerated()
            where tail.drop(while: { $0 == " " }).hasPrefix("format(\"\(kind)\")") { return rank }
        for (rank, ending) in [".woff2", ".woff", ".ttf", ".otf"].enumerated() where address.contains(ending) { return rank }
        return 9
    }

    static func ranges(_ text: String) -> [ClosedRange<UInt32>] {
        text.split(separator: ",").compactMap { one in
            let value = one.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            guard value.hasPrefix("U+") else { return nil }
            let ends = value.dropFirst(2).split(separator: "-")
            guard let first = ends.first, let low = UInt32(first.replacing("?", with: "0"), radix: 16),
                  let high = UInt32((ends.count > 1 ? ends[1] : first).replacing("?", with: "F"), radix: 16), low <= high else { return nil }
            return low...high
        }
    }

    // MARK: - 认字

    /// 开头第一个词（小写），前面的空白、注释不算
    private static func word(_ piece: ArraySlice<UInt8>) -> String {
        var at = piece.startIndex
        while at < piece.endIndex {
            if space(piece[at]) { at += 1 } else if comment(piece, at) { at = skip(piece, at) } else { break }
        }
        let end = piece[at...].firstIndex { space($0) || $0 == UInt8(ascii: "\"") || $0 == UInt8(ascii: "(") } ?? piece.endIndex
        return String(decoding: piece[at..<min(end, at + 24)], as: UTF8.self).lowercased()
    }

    /// 从 at 起整个跳过的：一段注释、一对引号、一个 url(…)、一个转义；别的走一个字节
    private static func skip(_ bytes: ArraySlice<UInt8>, _ at: Int) -> Int {
        if comment(bytes, at) {
            var end = at + 2
            while end + 1 < bytes.endIndex, !(bytes[end] == UInt8(ascii: "*") && bytes[end + 1] == UInt8(ascii: "/")) { end += 1 }
            return min(end + 2, bytes.endIndex)
        }
        if let end = stringEnd(bytes, at) { return end }
        if let (_, end) = address(bytes, at) { return end }
        return min(at + (bytes[at] == UInt8(ascii: "\\") ? 2 : 1), bytes.endIndex)
    }

    private static func skip(_ bytes: Bytes, _ at: Int) -> Int { skip(bytes[...], at) }

    private static func comment(_ bytes: ArraySlice<UInt8>, _ at: Int) -> Bool {
        bytes[at] == UInt8(ascii: "/") && at + 1 < bytes.endIndex && bytes[at + 1] == UInt8(ascii: "*")
    }

    /// 一对引号到哪为止；at 不是引号是 nil
    private static func stringEnd(_ bytes: ArraySlice<UInt8>, _ at: Int) -> Int? {
        let quote = bytes[at]
        guard quote == UInt8(ascii: "\"") || quote == UInt8(ascii: "'") else { return nil }
        var end = at + 1
        while end < bytes.endIndex, bytes[end] != quote { end += bytes[end] == UInt8(ascii: "\\") ? 2 : 1 }
        return min(end + 1, bytes.endIndex)
    }

    /// at 起是 url(…)：里面的地址、到哪为止
    private static func address(_ bytes: ArraySlice<UInt8>, _ at: Int) -> (String, Int)? {
        guard at + 4 <= bytes.endIndex, bytes[at] | 32 == UInt8(ascii: "u"), bytes[at + 1] | 32 == UInt8(ascii: "r"),
              bytes[at + 2] | 32 == UInt8(ascii: "l"), bytes[at + 3] == UInt8(ascii: "("), at == bytes.startIndex || !named(bytes[at - 1]) else { return nil }
        var from = at + 4
        while from < bytes.endIndex, space(bytes[from]) { from += 1 }
        guard from < bytes.endIndex else { return nil }
        if let end = stringEnd(bytes, from) {
            let close = bytes[end...].firstIndex(of: UInt8(ascii: ")")) ?? (bytes.endIndex - 1)
            return (unescaped(bytes[(from + 1)..<max(from + 1, end - 1)]), close + 1)
        }
        var end = from
        while end < bytes.endIndex, bytes[end] != UInt8(ascii: ")") { end += bytes[end] == UInt8(ascii: "\\") ? 2 : 1 }
        end = min(end, bytes.endIndex)
        return (unescaped(bytes[from..<end]).trimmingCharacters(in: .whitespacesAndNewlines), min(end + 1, bytes.endIndex))
    }

    /// 样式里的转义（\26 、\)）解回来
    private static func unescaped(_ bytes: ArraySlice<UInt8>) -> String {
        let text = String(decoding: bytes, as: UTF8.self)
        guard text.contains("\\") else { return text }
        return text.replacing(/\\(?:([0-9a-fA-F]{1,6})\s?|(.))/) { match in
            if let code = match.1 { return UInt32(code, radix: 16).flatMap(Unicode.Scalar.init).map { String(Character($0)) } ?? "" }
            return match.2.map(String.init) ?? ""
        }
    }

    private static func written(_ local: String?) -> Bytes? { local.map { Bytes("url(\"\($0)\")".utf8) } }

    /// 一对花括号从里面的 from 起到哪收（收的那个的位置）
    private static func blockEnd(_ bytes: Bytes, _ from: Int) -> Int {
        var at = from
        while at < bytes.count, bytes[at] != UInt8(ascii: "}") { at = skip(bytes, at) }
        return min(at, bytes.count)
    }

    private static func space(_ byte: UInt8) -> Bool { byte == 32 || (9...13).contains(byte) }
    private static func digit(_ byte: UInt8) -> Bool { (48...57).contains(byte) }
    private static func letter(_ byte: UInt8) -> Bool { (97...122).contains(byte | 32) }
    /// 名字里能用的字
    private static func named(_ byte: UInt8) -> Bool { digit(byte) || letter(byte) || byte == UInt8(ascii: "_") || byte == UInt8(ascii: "\\") || byte >= 0x80 }
}
