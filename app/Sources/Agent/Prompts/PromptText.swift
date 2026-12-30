import Foundation

/// 给圈提示词的模型看的原文，也是抄字的底子（提示词第 01 张，docs/adr/0027）。照 内容.md 同一趟算出来的字，一行一行编号：
/// 模型只报「第几行的哪几个字到第几行的哪几个字」，字从这里照抄，它写的字一个都不进提示词。
/// - himind 自己加的行（〔图 1〕、推文串的「2/5」、「引用 谁」……）给模型看，不编号，抄的时候跳过。
/// - 别人的评论不要，作者自己的要：提示词常常写在他自己的评论里。
/// 一行行怎么读进来在 PromptText+Reading。
struct PromptText: Sendable, Equatable {
    /// 字从哪来：作者写的；第几张图里认出来的；第几段视频里说的
    enum Origin: Codable, Sendable, Equatable {
        case written, picture(Int), video(Int)
    }

    struct Line: Sendable, Equatable {
        var text: String
        var origin = Origin.written
        /// 引用、转发的那一条是谁写的；这条收藏的作者写的是 nil
        var quoted: String?
        /// 拖进来的 MD 里带着引用号的（> ）：原样留着，一整段都带着才在抄的时候去掉
        var marked = false
    }

    enum Row: Sendable, Equatable {
        case words(Line)
        case blank
        /// himind 加的
        case note(String)
        /// 代码框的一头，pair 是另一头在第几行：两头都圈进来了才抄
        case fence(String, pair: Int)
    }

    /// 〔图 1〕〔视频 1〕各是哪个文件
    struct Medium: Sendable, Equatable {
        enum Kind: Sendable { case image, video }

        struct File: Sendable, Equatable {
            /// 下载地址，认文件照它
            let url: String
            /// 在收藏文件夹里的位置（图片/1.webp），没下下来的也照写；不存进资料库的（YouTube 的视频）是 nil
            let path: String?
        }

        let kind: Kind
        let n: Int
        /// 平台没给片子、只有封面的视频是 nil
        var file: File?
        /// 视频的封面
        var cover: File?
    }

    typealias Unwritten = (kind: Medium.Kind, file: Medium.File)

    private(set) var rows: [Row]
    let media: [Medium]
    /// 第 n 行（从 1 数）在 rows 里是第几个
    let numbers: [Int]
    private let order: [Int: Int]

    init(rows: [Row], media: [Medium]) {
        self.rows = rows
        self.media = media
        numbers = rows.indices.filter { if case .words = rows[$0] { true } else { false } }
        order = Dictionary(uniqueKeysWithValues: numbers.enumerated().map { ($1, $0 + 1) })
    }

    /// 一个字都没有
    var isEmpty: Bool { numbers.isEmpty }

    /// 原文的指纹：问到一半后台重开，回来时原文没变才接着问
    var version: String { String(KnowledgeTable.digest(shown(rows.indices)).prefix(12)) }

    /// 给模型看的样子：12｜这一行的字
    func shown(_ range: Range<Int>) -> String {
        range.map { index in
            switch rows[index] {
            case .words(let line): "\(order[index] ?? 0)｜\(line.text)"
            case .blank: ""
            case .note(let note): note
            case .fence(let mark, _): mark
            }
        }.joined(separator: "\n")
    }

    /// 最前面几行，不带行号：分几回问的，后面几回也知道这条收藏在说什么
    func opening(before end: Int, characters: Int) -> String {
        var shown: [String] = [], size = 0
        for row in rows[..<end] {
            switch row {
            case .words(let line): shown.append(String(line.text.prefix(characters - size)))
            case .note(let note): shown.append(note)
            case .blank, .fence: continue
            }
            size += shown.last?.count ?? 0
            if size >= characters { break }
        }
        return shown.joined(separator: "\n")
    }

    func line(_ row: Int) -> Line? { if case .words(let line) = rows[row] { line } else { nil } }

    /// 从 start 起、不超过 limit 个字的一块到哪为止；一行就超了的也算一块
    func block(from start: Int, limit: Int) -> Range<Int> {
        var size = 0, end = start
        while end < rows.count {
            if let line = line(end) { size += line.text.count + 5 }
            if size > limit, end > start { break }
            end += 1
        }
        return start..<end
    }

    /// 往回带多少字：从 row 往前数够 characters 个字的那一行
    func back(from row: Int, characters: Int) -> Int {
        var size = 0, at = row
        while at > 0, size < characters {
            at -= 1
            size += line(at)?.text.count ?? 0
        }
        return at
    }

    // MARK: - 找地方

    /// 原文里的一处：rows 的第几个、那一行第几个字（按 Unicode 字符数）
    struct Spot: Codable, Sendable, Equatable {
        let row: Int
        let at: Int
    }

    /// 要那几个字的头还是尾
    enum Edge { case head, tail }

    enum Found: Equatable {
        case spot(Spot)
        /// 这一行里有好几处，分不出是哪处
        case many(Int)
        case none
    }

    /// 第 number 行里 words 在哪。那一行没有、range 里只有一处的，就是那一处（行号报错了）
    func find(_ words: String, number: Int, edge: Edge, in range: Range<Int>) -> Found {
        let pieces = words.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let home = numbers.indices.contains(number - 1) ? numbers[number - 1] : nil
        // 没抄字：整行
        guard let piece = edge == .head ? pieces.first : pieces.last else {
            return home.flatMap { row in line(row).map { .spot(.init(row: row, at: edge == .head ? 0 : $0.text.unicodeScalars.count)) } } ?? .none
        }
        if let home, let line = line(home) {
            let places = Self.places(of: piece, in: line.text)
            if let one = Self.pick(places, edge, in: line.text) { return .spot(.init(row: home, at: one)) }
            if !places.isEmpty { return .many(places.count) }
            // 它把两行连着抄了：这一行整个在它抄的字的头上（尾上）
            if Self.covers(piece, line.text, edge) { return .spot(.init(row: home, at: edge == .head ? 0 : line.text.unicodeScalars.count)) }
        }
        var seen: [Spot] = []
        for row in range where row != home {
            guard let line = line(row) else { continue }
            seen += Self.places(of: piece, in: line.text).map { .init(row: row, at: edge == .head ? $0.lowerBound : $0.upperBound) }
            if seen.count > 1 { return .none }
        }
        return seen.first.map { .spot($0) } ?? .none
    }

    /// 只有一处的就是它；好几处的，开头那几个字正在行首、末尾那几个字正在行尾的才认
    private static func pick(_ places: [Range<Int>], _ edge: Edge, in text: String) -> Int? {
        guard let first = places.first, let last = places.last else { return nil }
        if places.count == 1 { return edge == .head ? first.lowerBound : first.upperBound }
        let indent = text.unicodeScalars.prefix { $0.properties.isWhitespace }.count
        return edge == .head ? (first.lowerBound <= indent ? first.lowerBound : nil)
            : (last.upperBound == text.unicodeScalars.count ? last.upperBound : nil)
    }

    /// 一行里的几处。先一字不差地找；没有再去掉空白、统一标点和大小写找（QuoteFinder.Squeezed），压完不到两个字的不找
    static func places(of piece: String, in text: String) -> [Range<Int>] {
        let whole = Array(text.unicodeScalars), wanted = Array(piece.unicodeScalars)
        let exact = starts(of: wanted, in: whole).map { $0..<($0 + wanted.count) }
        guard exact.isEmpty else { return exact }
        let squeezed = QuoteFinder.Squeezed(wanted).letters
        guard squeezed.count > 1 else { return [] }
        let line = QuoteFinder.Squeezed(whole)
        return starts(of: squeezed, in: line.letters).map { line.at[$0]..<(line.at[$0 + squeezed.count - 1] + 1) }
    }

    private static func covers(_ piece: String, _ text: String, _ edge: Edge) -> Bool {
        let wanted = QuoteFinder.Squeezed(Array(piece.unicodeScalars)).letters, line = QuoteFinder.Squeezed(Array(text.unicodeScalars)).letters
        guard line.count > 1, line.count < wanted.count else { return false }
        return edge == .head ? wanted.starts(with: line) : wanted.suffix(line.count).elementsEqual(line)
    }

    private static func starts<Letter: Equatable>(of piece: [Letter], in whole: [Letter]) -> [Int] {
        guard let lead = piece.first, whole.count >= piece.count else { return [] }
        var found: [Int] = [], start = 0
        while start <= whole.count - piece.count {
            if whole[start] == lead, whole[start..<(start + piece.count)].elementsEqual(piece) {
                found.append(start)
                start += piece.count
            } else {
                start += 1
            }
        }
        return found
    }

    // MARK: - 抄

    /// 从 start 抄到 end（最后一个字的后面）。只抄和开头那一行同一个来路的：正文中间夹着图时，图里认出来的字不进去
    func copy(from start: Spot, to end: Spot) -> String {
        guard let first = line(start.row), start.row <= end.row else { return "" }
        let range = start.row...end.row, inside = range.compactMap(line).filter { $0.origin == first.origin }
        let quoted = inside.allSatisfy(\.marked)
        var out: [String] = [], skipped = false
        for row in range {
            switch rows[row] {
            case .words(let line) where line.origin == first.origin:
                let scalars = Array(line.text.unicodeScalars), upper = row == end.row ? min(end.at, scalars.count) : scalars.count
                let lower = row == start.row ? min(start.at, upper) : 0
                let text = Self.string(scalars[lower..<upper])
                out.append(quoted && lower == 0 ? Self.unquoted(text) : text)
                skipped = false
            case .blank:
                // himind 加的那一行前后各空着一行：拿掉以后只留一行
                if !(skipped && out.last?.isEmpty == true) { out.append("") }
            case .fence(let mark, let pair) where range.contains(pair):
                out.append(mark)
                skipped = false
            case .words, .note, .fence: skipped = true
            }
        }
        return out.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 从一个代码框里一直圈到了后面另一个框里（提示词第 20 张）：框和框中间是作者讲给读者听的。照框断开，一个框一截，
    /// 紧挨在框上面的小标题（「### 第二步：列大纲」）跟着那一截，看得出哪截是哪截。别的照原样一截
    func apart(from start: Spot, to end: Spot) -> [(start: Spot, end: Spot)] {
        let boxes = rows.indices.compactMap { at in if case .fence(_, let pair) = rows[at], pair > at { at..<pair } else { nil } }
        guard let first = boxes.firstIndex(where: { $0.contains(start.row) }), let last = boxes.firstIndex(where: { $0.contains(end.row) }), first < last,
              let origin = line(start.row)?.origin else { return [(start, end)] }
        return (first...last).compactMap { n in
            let lines = boxes[n].filter { line($0)?.origin == origin }
            guard let head = lines.first, let tail = lines.last else { return nil }
            let from = n == first ? start : Spot(row: title(above: boxes[n].lowerBound) ?? head, at: 0)
            return (from, n == last ? end : Spot(row: tail, at: line(tail)?.text.unicodeScalars.count ?? 0))
        }
    }

    /// 紧挨在这一行上面的小标题在第几行，中间只许空着
    private func title(above row: Int) -> Int? {
        guard let above = rows[..<row].lastIndex(where: { $0 != .blank }), line(above)?.text.hasPrefix("#") == true else { return nil }
        return above
    }

    private static func string(_ scalars: ArraySlice<Unicode.Scalar>) -> String {
        var view = String.UnicodeScalarView()
        view.append(contentsOf: scalars)
        return String(view)
    }

    static func unquoted(_ line: String) -> String {
        guard line.hasPrefix(">") else { return line }
        let rest = line.dropFirst()
        return String(rest.hasPrefix(" ") ? rest.dropFirst() : rest)
    }
}
