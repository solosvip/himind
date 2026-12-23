import Foundation

// 读 multipart/form-data 的正文（本地模型共享第 04 张）：OpenAI 的转文字接口照这个交（file 是音频、model、language……各一段）。
// 只读交来的一段段：名字（name）、文件名（filename，有的才有）、类型（Content-Type）、内容；照 RFC 7578 的写法，
// 分隔线是 Content-Type 里的 boundary，每段的头和内容之间空一行。读不懂的整个算读不懂（回 nil），不猜。
enum FormData {
    struct Part: Equatable {
        var name: String
        var filename: String?
        var contentType: String?
        /// 正文里那一截，不另拷一份（音频最多几百 MB）：下标不从 0 起，别照 0 取
        var data: Data
    }

    /// contentType 是请求头的 Content-Type（要是 multipart/form-data、带 boundary）
    static func parse(_ body: Data, contentType: String?) -> [Part]? {
        guard let contentType, let boundary = boundary(of: contentType) else { return nil }
        let delimiter = Data("--\(boundary)".utf8)
        let lineBreak = Data("\r\n".utf8)
        let next = lineBreak + delimiter
        guard var at = body.range(of: delimiter)?.upperBound else { return nil }
        var parts: [Part] = []
        while true {
            // 分隔线后面紧跟 -- 是最后一条；不然换行，接着是这一段的头
            if body[at...].starts(with: Data("--".utf8)) { return parts }
            guard body[at...].starts(with: lineBreak) else { return nil }
            let start = at + lineBreak.count
            guard let headEnd = body.range(of: lineBreak + lineBreak, in: start..<body.endIndex),
                  let end = body.range(of: next, in: headEnd.upperBound..<body.endIndex),
                  let head = String(data: body[start..<headEnd.lowerBound], encoding: .utf8),
                  let part = part(head: head, data: body[headEnd.upperBound..<end.lowerBound]) else { return nil }
            parts.append(part)
            at = end.upperBound
        }
    }

    /// Content-Type 里的 boundary（可能带引号）
    static func boundary(of contentType: String) -> String? {
        let fields = parameters(contentType)
        guard fields.first?.key.lowercased() == "multipart/form-data", let value = fields.first(where: { $0.key.lowercased() == "boundary" })?.value,
              !value.isEmpty, value.count <= 70 else { return nil }
        return value
    }

    /// 一段的头：Content-Disposition 要写 form-data 和 name
    private static func part(head: String, data: Data) -> Part? {
        var disposition: [(key: String, value: String)] = []
        var type: String?
        for line in head.components(separatedBy: "\r\n") {
            guard let colon = line.firstIndex(of: ":") else { return nil }
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            switch line[..<colon].trimmingCharacters(in: .whitespaces).lowercased() {
            case "content-disposition": disposition = parameters(value)
            case "content-type": type = value
            default: continue
            }
        }
        guard disposition.first?.key.lowercased() == "form-data", let name = disposition.first(where: { $0.key == "name" })?.value else { return nil }
        let filename = disposition.first { $0.key == "filename" }?.value ?? disposition.first { $0.key == "filename*" }.flatMap { extended($0.value) }
        return Part(name: name, filename: filename, contentType: type, data: data)
    }

    /// 老的 Python 库（urllib3 1.x）把不是英文的文件名写成 RFC 2231 的样子：filename*=utf-8''%E4%BC%9A.mp3
    private static func extended(_ value: String) -> String? {
        guard let quote = value.range(of: "''"), value[..<quote.lowerBound].lowercased() == "utf-8" else { return nil }
        return value[quote.upperBound...].removingPercentEncoding
    }

    /// 「form-data; name="file"; filename="a;b.mp3"」→ [("form-data", ""), ("name", "file"), ("filename", "a;b.mp3")]：
    /// 分号分开，引号里的分号、等号不算，\" 是引号本身
    static func parameters(_ text: String) -> [(key: String, value: String)] {
        var fields: [(key: String, value: String)] = []
        var key = "", value = "", inValue = false, quoted = false, escaped = false
        func flush() {
            let name = key.trimmingCharacters(in: .whitespaces)
            if !name.isEmpty { fields.append((name, quoted ? value : value.trimmingCharacters(in: .whitespaces))) }
            (key, value, inValue, quoted) = ("", "", false, false)
        }
        var insideQuotes = false
        for char in text {
            if insideQuotes {
                switch (escaped, char) {
                case (true, _): (value, escaped) = (value + String(char), false)
                case (false, "\\"): escaped = true
                case (false, "\""): insideQuotes = false
                default: value.append(char)
                }
            } else if char == ";" {
                flush()
            } else if char == "=" && !inValue {
                inValue = true
            } else if char == "\"" && inValue && value.trimmingCharacters(in: .whitespaces).isEmpty {
                (insideQuotes, quoted, value) = (true, true, "")
            } else if inValue {
                value.append(char)
            } else {
                key.append(char)
            }
        }
        flush()
        return fields
    }
}
