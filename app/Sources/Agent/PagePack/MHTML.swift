import Foundation

/// Chrome 整页打包（MHTML，docs/adr/0019）拆成一份一份：第一份是网页自己，后面是样式、图、页内的框。
/// 只管照包的写法分开、把编码解回原来的字节；换地址、清理在 PagePack。
struct MHTML: Sendable {
    struct Part: Sendable {
        /// 小写，不带后面的参数（text/html）
        let type: String
        let location: String
        /// 包里互相指的编号（cid:…），没有是 nil
        let id: String?
        let data: Data
    }

    struct Unreadable: Error {}

    /// 存的是哪一页
    let location: String
    let parts: [Part]

    init(_ data: Data) throws(Unreadable) {
        let bytes = [UInt8](data)
        guard let (head, start) = Self.headers(bytes, from: 0), let boundary = Self.parameter("boundary", in: head["content-type"] ?? "") else {
            throw Unreadable()
        }
        let mark = Array(("--" + boundary).utf8)
        guard var at = Self.find(mark, in: bytes, from: start) else { throw Unreadable() }
        var parts: [Part] = []
        // 收尾那一条后面跟着两条横线；没等到收尾的是没传全的
        while !bytes[min(at + mark.count, bytes.count)...].starts(with: Array("--".utf8)) {
            guard let next = Self.find(mark, in: bytes, from: at + mark.count),
                  let (head, body) = Self.headers(bytes, from: Self.nextLine(bytes, at + mark.count)) else {
                throw Unreadable()
            }
            let end = max(body, next - 2)  // 分隔前面那一个换行不算内容
            parts.append(Part(type: (head["content-type"] ?? "").prefix { $0 != ";" }.trimmingCharacters(in: .whitespaces).lowercased(),
                              location: head["content-location"] ?? "", id: head["content-id"]?.trimmingCharacters(in: CharacterSet(charactersIn: "<> ")),
                              data: Self.decoded(bytes[body..<end], (head["content-transfer-encoding"] ?? "").lowercased())))
            at = next
        }
        guard parts.first?.type == "text/html" || parts.first?.type == "application/xhtml+xml" else { throw Unreadable() }
        location = head["snapshot-content-location"] ?? parts[0].location
        self.parts = parts
    }

    /// 一段头（名字转小写，折行的接上），和它后面内容从哪开始；没有空行收尾是 nil
    private static func headers(_ bytes: [UInt8], from start: Int) -> ([String: String], Int)? {
        var found: [String: String] = [:]
        var last: String?
        var at = start
        while at < bytes.count {
            let next = nextLine(bytes, at)
            let line = String(decoding: bytes[at..<next], as: UTF8.self).trimmingCharacters(in: .newlines)
            at = next
            if line.isEmpty { return (found, at) }
            if line.first!.isWhitespace, let last {
                found[last]! += " " + line.trimmingCharacters(in: .whitespaces)
            } else if let colon = line.firstIndex(of: ":") {
                last = line[..<colon].lowercased()
                found[last!] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            }
        }
        return nil
    }

    private static func parameter(_ name: String, in value: String) -> String? {
        guard let range = value.range(of: name + "=", options: .caseInsensitive) else { return nil }
        let rest = value[range.upperBound...]
        let found = rest.hasPrefix("\"") ? rest.dropFirst().prefix { $0 != "\"" } : rest.prefix { $0 != ";" && !$0.isWhitespace }
        return found.isEmpty ? nil : String(found)
    }

    private static func nextLine(_ bytes: [UInt8], _ at: Int) -> Int {
        var at = at
        while at < bytes.count, bytes[at] != UInt8(ascii: "\n") { at += 1 }
        return min(at + 1, bytes.count)
    }

    private static func find(_ needle: [UInt8], in bytes: [UInt8], from: Int) -> Int? {
        guard from < bytes.count else { return nil }
        return bytes.withUnsafeBytes { all in
            guard let base = all.baseAddress, let hit = memmem(base + from, all.count - from, needle, needle.count) else { return nil }
            return UnsafeRawPointer(hit) - base
        }
    }

    private static func decoded(_ bytes: ArraySlice<UInt8>, _ encoding: String) -> Data {
        switch encoding {
        case "base64": Data(base64Encoded: Data(bytes), options: .ignoreUnknownCharacters) ?? Data()
        case "quoted-printable": quotedPrintable(bytes)
        default: Data(bytes)
        }
    }

    /// =XX 是一个字节；行尾的 = 是折行，不算内容
    private static func quotedPrintable(_ bytes: ArraySlice<UInt8>) -> Data {
        var out: [UInt8] = []
        out.reserveCapacity(bytes.count)
        var at = bytes.startIndex
        while at < bytes.endIndex {
            guard bytes[at] == UInt8(ascii: "=") else { out.append(bytes[at]); at += 1; continue }
            if at + 2 < bytes.endIndex, let high = hex(bytes[at + 1]), let low = hex(bytes[at + 2]) {
                out.append(high << 4 | low)
                at += 3
            } else {
                at += 1
                if at < bytes.endIndex, bytes[at] == UInt8(ascii: "\r") { at += 1 }
                if at < bytes.endIndex, bytes[at] == UInt8(ascii: "\n") { at += 1 }
            }
        }
        return Data(out)
    }

    private static func hex(_ byte: UInt8) -> UInt8? {
        switch byte {
        case 48...57: byte - 48
        case 65...70: byte - 55
        case 97...102: byte - 87
        default: nil
        }
    }
}
