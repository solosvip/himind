import Foundation

/// 「查证」交回来的：一句一段（记号、为什么、查过、原来那句、改成），末尾一行总评。这里只管读；记号和凭据配不配，在 VerifyReader 里看。
struct VerifyAnswer: Sendable, Equatable {
    /// 查过的一处
    struct Page: Sendable, Hashable {
        var url: String
        /// 那一页上照抄的一句
        var quote: String
        /// 它说的是什么；原话就是中文的不写
        var says = ""
        /// 原始出处，还是第三方；叫什么
        var role: Knowledge.Check.Role?
        var name = ""
    }

    /// 收藏里原来的几句差在哪
    struct Remark: Sendable, Equatable {
        /// C1、C2
        var places: [String]
        var fault: Knowledge.Fault
        var note: String
    }

    /// 总评：短的一句，和一两句话
    struct Review: Sendable, Equatable {
        var text: String
        var why: String
    }

    struct Line: Sendable, Equatable {
        /// 六种记号里的哪一种；没写、写了别的是 nil，原样在 said 里
        var mark: Mark?
        var said = ""
        var why = ""
        var text: String?
        var pages: [Page] = []
        /// 「查过」没照样子写的几行
        var garbled: [String] = []
        var remarks: [Remark] = []
        /// 「原来那句」没照样子写的几行
        var blurred: [String] = []
        /// 它自己写的这一段，退回去时带上
        var raw: [String] = []
    }

    enum Mark: String, Sendable, CaseIterable {
        case confirmed = "已证实", single = "单一来源", disputed = "有争议", wrong = "有误", opinion = "观点", unchecked = "没查"

        /// 树上的标记；没查的没有
        var kept: Knowledge.Mark? {
            switch self {
            case .confirmed: .confirmed
            case .single: .single
            case .disputed: .disputed
            case .wrong: .wrong
            case .opinion: .opinion
            case .unchecked: nil
            }
        }
    }

    /// S1 → 它那一段
    var lines: [String: Line] = [:]
    var review: Review?

    private static let labels = ["记号", "为什么", "查过", "原来那句", "改成", "总评"]

    static func read(_ answer: String) -> VerifyAnswer {
        var read = VerifyAnswer(), code: String?, last = ""
        for line in SettleText.lines(answer) {
            var line = line
            if let match = line.prefixMatch(of: /(S\d+)(?![\d.A-Za-z])[*\s：:]*/) {
                code = String(match.output.1)
                read.lines[code!] = read.lines[code!] ?? Line()
                last = ""
                line = String(line[match.range.upperBound...])
            }
            guard !line.isEmpty else { continue }
            if let (name, value) = SettleText.labelled(line, labels) {
                last = name
                if name == "总评" {
                    read.review = Review(value) ?? read.review
                    continue
                }
                if let code { read.lines[code]?.take(name, value) }
            } else if (last == "查过" && line.contains("http")) || (last == "原来那句" && line.starts(with: /〔?C\d/)), let code {
                // 几处写在一个「查过」「原来那句」下面
                read.lines[code]?.take(last, line)
            } else {
                continue
            }
            if let code { read.lines[code]?.raw.append(line) }
        }
        return read
    }

    /// 这几句它原来怎么写的
    func raw(_ codes: [String]) -> String {
        codes.compactMap { code in lines[code].map { ([code] + $0.raw).joined(separator: "\n") } }.joined(separator: "\n")
    }
}

private extension VerifyAnswer.Line {
    /// 用不着的那一行，有时写个「无」
    static let nothing: Set<String> = ["", "无", "没有", "不用", "不用改", "无需", "用不着", "不改", "对得上", "都对得上", "一致"]

    mutating func take(_ name: String, _ value: String) {
        let empty = Self.nothing.contains(SettleText.letters(value))
        switch name {
        case "记号":
            said = value
            mark = VerifyAnswer.Mark.allCases.first { value.hasPrefix($0.rawValue) }
        case "为什么": why = value
        case "改成": text = empty ? nil : value
        case "原来那句" where !empty:
            if let one = VerifyAnswer.Remark(value) { remarks.append(one) } else if !value.contains("对得上") { blurred.append(value) }
        case "查过" where !empty:
            if let page = VerifyAnswer.Page(value) { pages.append(page) } else { garbled.append(value) }
        default: break
        }
    }
}

extension VerifyAnswer.Remark {
    /// C2 有遗漏｜差在哪。几处差得一样的写在一起：C1、C2 有误｜……
    init?(_ value: String) {
        guard let match = value.prefixMatch(of: /((?:〔?C\d+〕?[\s、,，和]*)+)[：:\s〔]*(?:有遗漏|遗漏|有误|错误|已过时|过时)[〕\s]*/) else { return nil }
        let head = match.output.0, fault: Knowledge.Fault = head.contains("遗漏") ? .missing : head.contains("过时") ? .outdated : .wrong
        let note = value[match.range.upperBound...].drop { "｜|：:，,。".contains($0) || $0.isWhitespace }
        self.init(places: match.output.1.matches(of: /C\d+/).map { String($0.output) }, fault: fault, note: SettleText.stripped(String(note)))
    }
}

extension VerifyAnswer.Review {
    init?(_ value: String) {
        let parts = SettleText.parts(value.replacing("**", with: "")).map(SettleText.stripped).filter { !$0.isEmpty }
        guard let text = parts.first else { return nil }
        self.init(text: text, why: parts.dropFirst().joined(separator: "，"))
    }
}

extension VerifyAnswer.Page {
    private static let quotes: [Character: Character] = ["「": "」", "“": "”", "\"": "\"", "『": "』"]

    /// 出处｜叫什么｜网址｜「原话」｜说的是什么。前两截没写的也认；网址写成 MD 链接、套着尖括号和〔〕的也认；
    /// 原话里自己有引号、竖线的，找后面跟着竖线或到头的那个收尾
    init?(_ value: String) {
        guard let link = value.firstMatch(of: /https?:\/\/[^\s｜|「」“”"<>〔〕]+/) else { return nil }
        var url = String(link.output)
        while url.last == ")", url.count(where: { $0 == ")" }) > url.count(where: { $0 == "(" }) { url.removeLast() }
        let rest = value[link.range.upperBound...].drop { ")>）〕｜|：:，,".contains($0) || $0.isWhitespace }
        guard let open = rest.first, let close = Self.quotes[open] else { return nil }
        let inside = rest.dropFirst()
        var end: Substring.Index?
        for at in inside.indices where inside[at] == close {
            let after = inside[inside.index(after: at)...].drop(while: \.isWhitespace)
            end = at
            if after.first.map({ "｜|".contains($0) }) ?? true { break }
        }
        guard let end, end > inside.startIndex else { return nil }
        let says = inside[inside.index(after: end)...].drop { "｜|".contains($0) || $0.isWhitespace }
        self.init(url: url, quote: String(inside[..<end]), says: SettleText.stripped(says.trimmingCharacters(in: .whitespaces)))
        (role, name) = Self.head(value[..<link.range.lowerBound])
    }

    private static let roles: [(word: String, role: Knowledge.Check.Role)] = [("原始出处", .origin), ("出处", .origin), ("第三方", .third)]
    private static let edges = CharacterSet(charactersIn: "[]()<>（）〔〕：: ")

    /// 照交回来的样子写：再问时带上
    var written: String { [role.map { $0 == .third ? "第三方" : "出处" } ?? "", name, url, "「\(quote)」", says].filter { !$0.isEmpty }.joined(separator: "｜") }

    /// 网址前面那两截：哪种、叫什么
    private static func head(_ text: Substring) -> (Knowledge.Check.Role?, String) {
        var parts = SettleText.parts(String(text)).map { $0.trimmingCharacters(in: edges) }.filter { !$0.isEmpty && $0 != "网址" }
        guard let first = parts.first, let found = roles.first(where: { first.hasPrefix($0.word) }) else { return (nil, whole(parts.first ?? "")) }
        parts[0] = first.dropFirst(found.word.count).trimmingCharacters(in: edges)
        return (found.role, whole(parts.first { !$0.isEmpty } ?? ""))
    }

    /// 两头的括号是一起去掉的，名字自己带的那一对（「某某文档（测的是原版）」）少了半个，补回来
    private static func whole(_ name: String) -> String {
        var name = name
        for (open, close) in ["（": "）", "(": ")", "〔": "〕", "[": "]"] as [Character: Character] {
            var inside = 0, bare = 0
            for one in name {
                if one == open { inside += 1 } else if one == close { if inside > 0 { inside -= 1 } else { bare += 1 } }
            }
            name = String(repeating: open, count: bare) + name + String(repeating: close, count: inside)
        }
        return name
    }
}
