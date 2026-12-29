import Foundation

// 把 内容.md（没带译文、视频文字的那一趟）读成一行行（PromptText）。照各来源写它的样子认：
// - 推文、拖进来的 MD 是原样写的，里面的星号、反引号都是作者打的；别的来源写的时候字里的记号转了义，没转义的就是排版带来的。
// - 只有封面的视频（X 常常不给片子地址）也算一段视频，封面后面跟着片子的并成一段。
// 正则写在函数里的，每回都要从头建一遍，比照着找还慢得多：一行一行都要过的，先看有没有它要的那几个字，有才用。
extension PromptText {
    /// unwritten 是正文里没写到的图和视频：公众号原版里的视频，拖进来的那个文件自己
    init(_ contents: Contents, source: Source, unwritten: [Unwritten], transcripts: Transcripts, seen: [String: String]) {
        var reader = Reader(contents, source: source, transcripts: transcripts, seen: seen)
        let (head, body) = FrontMatter.split(contents.text)
        let lines = body.components(separatedBy: "\n"), author = Self.author(head)
        let comments = Self.comments(in: lines)
        reader.add(Array(lines[..<(comments ?? lines.count)]))
        if let comments { reader.add(comments: Array(lines[(comments + 1)...]), by: author) }
        reader.add(unwritten)
        self.init(rows: reader.trimmed, media: reader.media)
    }

    /// 开头那几行里的作者
    private static func author(_ head: [String]) -> String {
        let value = head.first { $0.hasPrefix("作者: ") }.map { String($0.dropFirst("作者: ".count)) } ?? ""
        guard value.hasPrefix("\""), let plain = try? JSONDecoder().decode(String.self, from: Data(value.utf8)) else { return value }
        return plain
    }

    /// 评论那一节从第几行起；没有是 nil。正文里自己写了「评论」这么个小标题的不算：评论那一节下面紧跟着「- **名字**」
    private static func comments(in lines: [String]) -> Int? {
        guard let at = lines.lastIndex(of: "## 评论"),
              let first = lines[(at + 1)...].first(where: { !$0.isEmpty && $0.wholeMatch(of: /共 \d+ 条，已保存 \d+ 条。/) == nil }),
              first.wholeMatch(of: Reader.commenter) != nil else { return nil }
        return at
    }

    private struct Reader {
        /// 一条评论开头那行：「- **名字** · 时间」，回复一层缩两格
        static var commenter: Regex<(Substring, Substring, Substring, Substring?)> { /( *)- \*\*(.+?)\*\*( · .*)?/ }
        private static let owners = ["（作者）", "（楼主）", "（UP 主）", "（频道主）"]

        let source: Source
        /// 作者打的记号原样留着的来源
        let typed: Bool
        /// 拖进来的 MD：连引用号都原样留着
        let markdown: Bool
        let transcripts: Transcripts
        let seen: [String: String]
        let files: [String: Contents.File]
        private(set) var rows: [Row] = []
        private(set) var media: [Medium] = []
        /// 正在引用谁
        private var quoted: String?
        /// 刚写了封面、还没写片子的那段视频是 media 的第几个
        private var opened: Int?
        /// 图里的字写过了的那几张
        private var spelled: Set<Int> = []

        init(_ contents: Contents, source: Source, transcripts: Transcripts, seen: [String: String]) {
            self.source = source
            self.transcripts = transcripts
            self.seen = seen
            files = Dictionary(contents.files.map { ($0.kind.folder + "/" + $0.name, $0) }, uniquingKeysWith: { a, _ in a })
            let name = source.local ? FrontMatter.split(contents.text).lines.first { $0.hasPrefix("文件: ") } ?? "" : ""
            markdown = [".md\"", ".markdown\""].contains { name.lowercased().hasSuffix($0) }
            typed = source == .x || markdown
        }

        /// 两头的空行去掉
        var trimmed: [Row] {
            guard let first = rows.firstIndex(where: { $0 != .blank }), let last = rows.lastIndex(where: { $0 != .blank }) else { return [] }
            return rows[first...last].map { row in
                if case .fence(let mark, let pair) = row { .fence(mark, pair: pair - first) } else { row }
            }
        }

        // MARK: 正文

        mutating func add(_ lines: [String]) {
            let fences = Self.fences(lines, stops: { source == .x && note($0) != nil })
            // 这一批的第几行写到了 rows 的第几个：代码框的两头要互相记着
            var placed: [Int: Int] = [:], start = source.local ? file(lines) : 0
            while start < lines.count {
                let raw = lines[start]
                if let pair = fences.pairs[start] {
                    placed[start] = rows.count
                    rows.append(.fence(Self.fence(raw)?.mark ?? "```", pair: pair))
                } else if let indent = fences.inside[start] {
                    write(Self.dedented(raw, indent), quoted: quoted)
                } else {
                    add(raw)
                }
                start += 1
            }
            for (_, row) in placed {
                if case .fence(let mark, let pair) = rows[row] { rows[row] = .fence(mark, pair: placed[pair] ?? row) }
            }
            opened = nil
        }

        /// 电脑上的文件开头两样是 himind 写的：标题、指向原文件的链接。回正文从第几行起
        private mutating func file(_ lines: [String]) -> Int {
            guard let link = lines.prefix(4).firstIndex(where: { $0.wholeMatch(of: /\[.*\]\(<.*>\)/) != nil }), lines[0].hasPrefix("# ") else { return 0 }
            rows.append(.note("〔文件：\(Self.plain(String(lines[0].dropFirst(2))))〕"))
            return link + 1
        }

        private mutating func add(_ raw: String) {
            if raw.contains("[视频（在 X 上看）](") { return }
            if let note = note(raw) {
                quoted = note.quoted ?? quoted
                rows.append(.note(note.shown))
                return
            }
            if source == .x, !raw.hasPrefix(">") { quoted = nil }
            var rest = raw
            for match in raw.contains("![") ? raw.matches(of: /!\[((?:\\.|[^\]\\])*)\]\(<?([^)>]*)>?\)/) : [] {
                let label = String(match.output.1), target = String(match.output.2)
                guard picture(label, target) else { continue }
                rest = rest.replacingOccurrences(of: String(match.output.0), with: "")
            }
            let text = markdown ? rest : typed ? Self.typed(rest) : Self.plain(rest)
            if text.contains(where: { !$0.isWhitespace && $0 != ">" }) {
                opened = nil
                write(text, quoted: quoted, marked: markdown && text.hasPrefix(">"))
            } else if rest == raw {
                rows.append(.blank)
            }
        }

        private mutating func write(_ text: String, origin: Origin = .written, quoted: String? = nil, marked: Bool = false) {
            var text = text
            while text.last?.isWhitespace == true { text.removeLast() }
            rows.append(text.isEmpty ? .blank : .words(Line(text: text, origin: origin, quoted: quoted, marked: marked)))
        }

        /// himind 自己写的行：给模型看什么；引用、转发的带上是谁写的
        private func note(_ raw: String) -> (shown: String, quoted: String?)? {
            let line = String(raw.drop { $0 == ">" || $0 == " " })
            if source == .x {
                if line.hasPrefix("## 推文串"), line.wholeMatch(of: /## 推文串（共 \d+ 条，上面是第 1 条）/) != nil { return ("〔作者接着发的〕", nil) }
                if line.hasPrefix("**"), let part = line.wholeMatch(of: /\*\*(\d+)\/\d+\*\*( · .*)?/) { return ("〔第 \(part.output.1) 条〕", nil) }
                if raw.hasPrefix(">"), line.hasPrefix("引用 "), let who = line.wholeMatch(of: /引用 (.+?（@\w+）)( · .*)?/) {
                    return ("〔引用 \(who.output.1) 的推文〕", String(who.output.1))
                }
                return line.hasPrefix("[嵌入的推文](") && line.hasSuffix(")") ? ("〔嵌入的推文〕", nil) : nil
            }
            if source == .bili {
                if line == "## 原动态" { return ("〔转发的原动态〕", "") }
                if quoted == "", line.hasPrefix("["), let who = line.wholeMatch(of: /\[(.+?)\]\(.*\)( · .*)?/) {
                    let name = Self.plain(String(who.output.1))
                    return ("〔\(name) 发的〕", name)
                }
            }
            if source.local, line.hasPrefix("## 第"), let page = line.wholeMatch(of: /## 第 (\d+) 页/) { return ("〔第 \(page.output.1) 页〕", nil) }
            return !typed && line == "---" ? ("———", nil) : nil
        }

        // MARK: 图、视频

        /// 正文里摆着的一张图、一段视频：编上号，后面跟着图里的字、视频里说的话。不是存下来的图（MD 里自己写的地址）回 false，那一行照原样留着
        private mutating func picture(_ label: String, _ target: String) -> Bool {
            guard !markdown || files[target] != nil else { return false }
            let file = files[target].map { Medium.File(url: $0.url, path: target) }
            switch label {
            case "视频封面":
                media.append(Medium(kind: .video, n: count(.video) + 1, cover: file ?? .init(url: target, path: nil)))
                opened = media.count - 1
                rows.append(.note("〔视频 \(media[media.count - 1].n)〕"))
            case "实况": break
            case _ where label == "视频" || label.hasPrefix("视频 P") || target.hasPrefix("视频/") || files[target]?.kind == .clip:
                let one = file ?? .init(url: target, path: nil)
                if let opened {
                    media[opened].file = one
                } else {
                    media.append(Medium(kind: .video, n: count(.video) + 1, file: one))
                    rows.append(.note("〔视频 \(media[media.count - 1].n)〕"))
                }
                said(one.url, media[opened ?? media.count - 1].n)
                opened = nil
            default:
                guard let file else { return false }
                opened = nil
                if let known = media.first(where: { $0.kind == .image && $0.file == file }) {
                    rows.append(.note("〔图 \(known.n)〕"))
                } else {
                    media.append(Medium(kind: .image, n: count(.image) + 1, file: file))
                    spell(media[media.count - 1])
                }
                let caption = Self.plain(label)
                if !caption.isEmpty, caption != "评论里的图" { write(caption, quoted: quoted) }
            }
            return true
        }

        private func count(_ kind: Medium.Kind) -> Int { media.filter { $0.kind == kind }.count }

        private mutating func spell(_ picture: Medium) {
            let words = picture.file.flatMap { seen[$0.url] } ?? ""
            rows.append(.note("〔图 \(picture.n)〕" + (words.isEmpty ? "" : "图里的字：")))
            guard !words.isEmpty else { return }
            for line in words.components(separatedBy: "\n") { write(line, origin: .picture(picture.n)) }
            rows.append(.note("〔图 \(picture.n) 完〕"))
        }

        private mutating func said(_ video: String, _ n: Int) {
            let words = (transcripts[video] ?? []).map { $0.text.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            guard !words.isEmpty else { return }
            rows.append(.note("〔视频 \(n) 里说的话〕"))
            for line in words { write(line, origin: .video(n)) }
            rows.append(.note("〔视频 \(n) 完〕"))
        }

        /// 接在最后
        mutating func add(_ unwritten: [Unwritten]) {
            for one in unwritten where !media.contains(where: { $0.file?.url == one.file.url }) {
                let medium = Medium(kind: one.kind, n: count(one.kind) + 1, file: one.file)
                media.append(medium)
                if one.kind == .image {
                    spell(medium)
                } else {
                    rows.append(.note("〔视频 \(medium.n)〕"))
                    said(one.file.url, medium.n)
                }
            }
        }

        // MARK: 作者自己的评论

        mutating func add(comments lines: [String], by author: String) {
            var own: [String] = [], indent = 0, mine = false
            func handle(_ name: String) -> Substring? { name.firstMatch(of: /（(@\w+)）$/)?.output.1 }
            func flush(_ reader: inout Self) {
                while own.last?.isEmpty == true { own.removeLast() }
                guard own.contains(where: { !$0.isEmpty }) else { return }
                reader.quoted = nil
                if reader.rows.last != .blank { reader.rows.append(.blank) }
                reader.rows.append(.note("〔作者自己的评论〕"))
                reader.add(own)
                own = []
            }
            for line in lines {
                if line.contains("- **"), let head = line.wholeMatch(of: Self.commenter), source != .x || handle(String(head.output.2)) != nil {
                    flush(&self)
                    let name = Self.plain(String(head.output.2))
                    mine = source == .x ? handle(name) == handle(author) : Self.owners.contains(where: name.hasSuffix)
                    indent = head.output.1.count + 2
                } else if mine, !line.contains("- （还有") || line.wholeMatch(of: /\s*- （还有 \d+ 条回复，存的时候页面上没展开）/) == nil {
                    own.append(Self.dedented(line, indent))
                }
            }
            flush(&self)
        }

        // MARK: 代码框

        /// 一行是不是代码框的一头：几个反引号、前面缩了几格
        private static func fence(_ line: String) -> (mark: String, ticks: Int, indent: Int, bare: Bool)? {
            let rest = line.drop { $0 == " " || $0 == ">" }, ticks = rest.prefix { $0 == "`" }.count
            guard ticks >= 3 else { return nil }
            return (String(rest), ticks, line.count - rest.count, rest.count == ticks)
        }

        /// 哪几行是代码框的头尾、哪几行在框里（框前面缩了几格）。只有一头的（作者自己打了三个反引号）不算
        /// stops：到这一行就不往下找另一头了（推文和推文之间）
        private static func fences(_ lines: [String], stops: (String) -> Bool) -> (pairs: [Int: Int], inside: [Int: Int]) {
            var pairs: [Int: Int] = [:], inside: [Int: Int] = [:], at = 0
            while at < lines.count {
                defer { at += 1 }
                guard let open = fence(lines[at]) else { continue }
                var end = at + 1
                while end < lines.count, !stops(lines[end]) {
                    if let close = fence(lines[end]), close.bare, close.ticks >= open.ticks { break }
                    end += 1
                }
                guard end < lines.count, !stops(lines[end]) else { continue }
                (pairs[at], pairs[end]) = (end, at)
                for line in (at + 1)..<max(at + 1, end) { inside[line] = open.indent }
                at = end
            }
            return (pairs, inside)
        }

        /// 去掉前面外框带来的几格空格、引用号；自己缩进的留着
        private static func dedented(_ line: String, _ indent: Int) -> String {
            var rest = Substring(line), left = indent
            while left > 0, let first = rest.first, first == " " || first == ">" {
                rest = rest.dropFirst()
                left -= 1
            }
            return String(rest)
        }

        // MARK: 一行里的记号

        /// 推文：引用号去掉，长文里带着网址的字只留字，别的一个不动
        static func typed(_ line: String) -> String {
            var rest = line
            while rest.hasPrefix(">") { rest = PromptText.unquoted(rest) }
            guard rest.contains("](http") else { return rest }
            return rest.replacing(/\[([^\]\n]+)\]\(https?:\/\/[^)\s]*\)/) { $0.output.1 }
        }

        /// 别的来源：排版带来的记号去掉，转了义的还原。字里的星号、波浪号、方括号写进去时都转过，没转的就是记号
        static func plain(_ line: String) -> String {
            var rest = Substring(line)
            let indent = rest.prefix { $0 == " " }
            rest = rest.dropFirst(indent.count)
            while rest.hasPrefix(">") { rest = Substring(PromptText.unquoted(String(rest))) }
            if rest.first == "#", let heading = rest.prefixMatch(of: /[#]{1,6}\s/) { rest = rest[heading.range.upperBound...] }
            return String(indent) + unmarked(rest)
        }

        private static func unmarked(_ text: Substring) -> String {
            var out = "", rest = text
            while let first = rest.first {
                if first == "\\", let next = rest.dropFirst().first, next.isASCII, next.isPunctuation || next.isSymbol {
                    out.append(next)
                    rest = rest.dropFirst(2)
                } else if first == "`", let code = code(rest) {
                    out += code.text
                    rest = rest.dropFirst(code.length)
                } else if first == "[", let link = rest.prefixMatch(of: /\[((?:\\.|[^\]\\])*)\]\(<?(\S*?)>?\)/) {
                    out += unmarked(link.output.1)
                    rest = rest[link.range.upperBound...]
                } else if first == "h", rest.hasPrefix("http"), let address = rest.prefixMatch(of: /https?:\/\/[^\s\\*\[\]<>()（）「」，。、；！？]+/) {
                    out += address.output
                    rest = rest[address.range.upperBound...]
                } else {
                    if first != "*", first != "~" { out.append(first) }
                    rest = rest.dropFirst()
                }
            }
            return out
        }

        /// 一段行内代码：里面的字原样
        private static func code(_ text: Substring) -> (text: String, length: Int)? {
            let ticks = text.prefix { $0 == "`" }, body = text.dropFirst(ticks.count)
            guard let close = body.range(of: String(ticks)) else { return nil }
            var words = body[..<close.lowerBound]
            if words.contains("`"), words.hasPrefix(" "), words.hasSuffix(" ") { words = words.dropFirst().dropLast() }
            return (String(words), ticks.count * 2 + body[..<close.lowerBound].count)
        }
    }
}
