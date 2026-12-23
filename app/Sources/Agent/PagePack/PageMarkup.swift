import Foundation

/// Chrome 写出来的网页（整页打包里的那几份）一个标签一个标签地读。浏览器自己序列化的：属性都带引号、标签都配对，
/// 不用照网页那一大套容错的规矩认；真遇到别的写法（不带引号、没收尾）也不会乱，多半是照字留下。
struct PageMarkup {
    struct Tag {
        /// 原来的写法（SVG 里分大小写：viewBox、linearGradient）
        let name: String
        var attributes: [(name: String, value: String)]
        let closed: Bool
        var key: String { name.lowercased() }

        subscript(_ name: String) -> String? { attributes.first { $0.name.lowercased() == name }?.value }
    }

    enum Token {
        case text(ArraySlice<UInt8>)
        case doctype(ArraySlice<UInt8>)
        case open(Tag)
        case close(String)
    }

    /// 里面的字不当标签读的
    private static let raw: Set<String> = ["script", "style", "xmp", "iframe", "noembed", "noframes", "noscript", "plaintext"]

    private let bytes: [UInt8]
    private var at = 0
    private var rawUntil: String?

    init(_ text: String) { bytes = Array(text.utf8) }

    mutating func next() -> Token? {
        while at < bytes.count {
            if let name = rawUntil {
                rawUntil = nil
                let end = closing(name)
                if end > at { defer { at = end }; return .text(bytes[at..<end]) }
            }
            guard bytes[at] == UInt8(ascii: "<"), at + 1 < bytes.count else { return text() }
            let next = bytes[at + 1]
            if next == UInt8(ascii: "!") {
                if starts("<!--") { skipComment(); continue }
                let end = through(UInt8(ascii: ">"))
                defer { at = end }
                return .doctype(bytes[at..<end])
            }
            if next == UInt8(ascii: "?") { at = through(UInt8(ascii: ">")); continue }
            if next == UInt8(ascii: "/") {
                let end = through(UInt8(ascii: ">"))
                defer { at = end }
                return .close(String(decoding: bytes[(at + 2)..<max(at + 2, end - 1)], as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
            }
            guard Self.letter(next) else { return text() }
            let tag = tag()
            if !tag.closed, Self.raw.contains(tag.key) { rawUntil = tag.key }
            return .open(tag)
        }
        return nil
    }

    private mutating func text() -> Token {
        let from = at
        at += 1
        while at < bytes.count, bytes[at] != UInt8(ascii: "<") { at += 1 }
        return .text(bytes[from..<at])
    }

    private mutating func tag() -> Tag {
        at += 1
        let name = word { !Self.space($0) && $0 != UInt8(ascii: ">") && $0 != UInt8(ascii: "/") }
        var attributes: [(String, String)] = []
        while at < bytes.count {
            while at < bytes.count,
                  Self.space(bytes[at]) || (bytes[at] == UInt8(ascii: "/") && !(at + 1 < bytes.count && bytes[at + 1] == UInt8(ascii: ">"))) { at += 1 }
            guard at < bytes.count else { break }
            if bytes[at] == UInt8(ascii: ">") { at += 1; return Tag(name: name, attributes: attributes, closed: false) }
            if bytes[at] == UInt8(ascii: "/") { at += 2; return Tag(name: name, attributes: attributes, closed: true) }
            let attribute = word { !Self.space($0) && $0 != UInt8(ascii: "=") && $0 != UInt8(ascii: ">") && $0 != UInt8(ascii: "/") }
            guard at < bytes.count, bytes[at] == UInt8(ascii: "=") else { attributes.append((attribute, "")); if attribute.isEmpty { at += 1 }; continue }
            at += 1
            attributes.append((attribute, Self.decoded(value())))
        }
        return Tag(name: name, attributes: attributes, closed: false)
    }

    private mutating func value() -> String {
        guard at < bytes.count else { return "" }
        let quote = bytes[at]
        guard quote == UInt8(ascii: "\"") || quote == UInt8(ascii: "'") else { return word { !Self.space($0) && $0 != UInt8(ascii: ">") } }
        at += 1
        let value = word { $0 != quote }
        at = min(at + 1, bytes.count)
        return value
    }

    private mutating func word(_ wanted: (UInt8) -> Bool) -> String {
        let from = at
        while at < bytes.count, wanted(bytes[at]) { at += 1 }
        return String(decoding: bytes[from..<at], as: UTF8.self)
    }

    private mutating func skipComment() {
        at += 4
        while at < bytes.count, !starts("-->") { at += 1 }
        at = min(at + 3, bytes.count)
    }

    private func through(_ byte: UInt8) -> Int { (bytes[at...].firstIndex(of: byte) ?? bytes.count - 1) + 1 }

    /// </name 在哪开始
    private func closing(_ name: String) -> Int {
        let wanted = Array(("</" + name).utf8)
        var found = at
        while found + wanted.count <= bytes.count {
            if bytes[found] == wanted[0], zip(bytes[found...], wanted).allSatisfy({ $0 == $1 || ($0 | 32) == $1 }) { return found }
            found += 1
        }
        return bytes.count
    }

    private func starts(_ text: String) -> Bool { bytes[at...].starts(with: text.utf8) }

    static func decoded(_ value: String) -> String {
        guard value.contains("&") else { return value }
        return value.replacing(/&(?:#x([0-9a-fA-F]{1,6})|#([0-9]{1,7})|(amp|lt|gt|quot|apos|nbsp));/) { match in
            if let code = match.1.flatMap({ UInt32($0, radix: 16) }) ?? match.2.flatMap({ UInt32($0) }) {
                return Unicode.Scalar(code).map { String(Character($0)) } ?? ""
            }
            return switch match.3 { case "amp": "&"; case "lt": "<"; case "gt": ">"; case "quot": "\""; case "apos": "'"; default: "\u{A0}" }
        }
    }

    private static func space(_ byte: UInt8) -> Bool { byte == 32 || (9...13).contains(byte) }
    private static func letter(_ byte: UInt8) -> Bool { (97...122).contains(byte | 32) }
}
