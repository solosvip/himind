import Foundation

/// AI 交回来的 JSON 有一个标点写坏了，整份就读不出来。不为一个标点叫它把两三万字重写一遍（知识库第 41 张）：认得准的几种自己补上再读。
/// 补这几种：字里的双引号没写成 \"，字里直接换了行，\ 后面跟了不该跟的，最后一格后面多一个逗号。
enum MendedJSON {
    static func parse(_ text: String) -> JSONValue? {
        (try? JSONValue.parse(Data(text.utf8))) ?? (try? JSONValue.parse(Data(mended(text).utf8)))
    }

    static func mended(_ text: String) -> String {
        let letters = Array(text)
        var out = "", inside = false, at = 0
        while at < letters.count {
            let letter = letters[at]
            defer { at += 1 }
            guard inside else {
                if letter == ",", let next = next(letters, at + 1), "]}".contains(letters[next]) { continue }
                inside = letter == "\""
                out.append(letter)
                continue
            }
            switch letter {
            case "\\":
                guard at + 1 < letters.count, "\"\\/bfnrtu".contains(letters[at + 1]) else {
                    out += "\\\\"
                    continue
                }
                out.append(letter)
                at += 1
                out.append(letters[at])
            case "\"" where closes(letters, at):
                inside = false
                out.append(letter)
            case "\"": out += "\\\""
            case _ where letter.isNewline: out += "\\n"
            case "\t": out += "\\t"
            default: out.append(letter)
            }
        }
        return out
    }

    /// 这个双引号是不是收尾的：后面接的是下一格、这一块的末尾。「他说"好", 然后走了」里的不是
    private static func closes(_ letters: [Character], _ at: Int) -> Bool {
        guard let after = next(letters, at + 1) else { return true }
        switch letters[after] {
        case "}", "]": return true
        case ",", ":": return next(letters, after + 1).map { "\"{[-0123456789tfn]}".contains(letters[$0]) } ?? true
        default: return false
        }
    }

    private static func next(_ letters: [Character], _ from: Int) -> Int? { letters[min(from, letters.count)...].firstIndex { !$0.isWhitespace } }
}
