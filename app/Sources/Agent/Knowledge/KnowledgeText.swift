import Foundation

/// 一条收藏给 AI 看的全文，也是核对原话的底子。照 内容.md 同一趟算出来的字改写：
/// 图写成〔图 1〕，后面跟认出来的字；视频写成〔视频 1〕，下面是说的话；加粗、转义这些记号去掉，链接的网址挪到那一行末尾——
/// 这样 AI 照抄的一句，在原文里就是连着的一句。只有原文，没有译文：译文换个模型就变了，拿它当原话对不上。
struct KnowledgeText {
    /// 〔图 1〕〔视频 1〕各是哪个文件：url 是下载地址，换了编号也认得；视频的 cover 是它封面的地址
    struct Medium: Equatable {
        let kind: Knowledge.Media.Kind
        let n: Int
        let url: String
        var cover: String?
    }

    /// 正文里摆着的一张图：path 是它现在在收藏文件夹里的路径，url 是下载地址（没下下来的两样一样）
    struct Picture: Equatable {
        let path: String
        let url: String
    }

    /// 认图的结果放在收藏文件夹里：{"https://…/1.webp":"图里的字"}（认图那一步写，没有就是还没认）。
    /// 照下载地址记，不照文件名：重新抓取时中间多一张图，后面几张会改名，地址不变
    static let seenFile = ".图里的字.json"

    /// 这个收藏文件夹里认过的字；没有、读不懂当没认
    static func seen(in folder: URL) -> [String: String] {
        (try? Data(contentsOf: folder.appending(path: seenFile))).flatMap { try? JSONDecoder().decode([String: String].self, from: $0) } ?? [:]
    }

    private(set) var title = ""
    private(set) var body = ""
    private(set) var media: [Medium] = []
    /// 正文里摆着的图，或者这一条自己就是一张图（认图里的字认它们；视频封面不算）
    private(set) var pictures: [Picture] = []

    /// 原话在这里面找：标题也算原文
    var quotable: String { title.isEmpty ? body : title + "\n" + body }
    /// 原文的指纹：重新抓取改了字、转出了视频文字、认出了图里的字都会变；浏览数、译文变了不变
    var version: String { String(KnowledgeTable.digest(quotable).prefix(12)) }

    /// 给 AI 读的字、要认的图换成另一份的；核对原话、算指纹、第几张图是哪个文件照旧看整份
    mutating func keep(only other: KnowledgeText) { (readable, pictures) = (other.body, other.pictures) }
    private var readable: String?
    /// 给 AI 读的
    var reading: String { readable ?? body }

    /// contents 要拿没有译文、没有视频文字的算；videos 照 内容.md 里的先后；seen 是图里认出来的字；own 是自己拖进来的那张图，正文里没有写着它；
    /// numbered 给了的，同一张图、同一个视频照它里面的编号写
    init(_ contents: Contents, videos: [String], transcripts: Transcripts, seen: [String: String], own: Picture? = nil, numbered: [Medium] = []) {
        let numbers = Dictionary(numbered.map { ($0.url, $0.n) }, uniquingKeysWith: { a, _ in a })
        let addresses = Dictionary(contents.files.map { ($0.kind.folder + "/" + $0.name, $0.url) }, uniquingKeysWith: { a, _ in a })
        var lines: [String] = [], code = false, cover: String?, images = 0, films = 0
        for raw in FrontMatter.split(contents.text).body.components(separatedBy: "\n") {
            if raw.drop(while: { $0 == " " || $0 == ">" }).hasPrefix("```") { code.toggle() }
            if code || raw.contains("```") {
                lines.append(raw)
                continue
            }
            if title.isEmpty, raw.hasPrefix("# ") {
                title = Self.plain(String(raw.dropFirst(2)))
                continue
            }
            // X 的视频下面另有一行「在 X 上看」，和正文无关
            if raw.contains("[视频（在 X 上看）](") { continue }
            var line = "", rest = raw.startIndex, below: [String] = []
            for match in raw.matches(of: /!\[([^\]]*)\]\(<?([^)>]*)>?\)/) {
                let note = String(match.output.1), target = String(match.output.2), address = addresses[target] ?? target
                var shown = ""
                switch note {
                case "视频封面": cover = address
                case "实况": break
                case _ where note == "视频" || target.hasPrefix("视频/"):
                    films += 1
                    let n = numbers[address] ?? films
                    media.append(Medium(kind: .video, n: n, url: address, cover: cover))
                    cover = nil
                    shown = "〔视频 \(n)〕"
                    if films <= videos.count { below += Self.said(videos[films - 1], transcripts) }
                default:
                    images += 1
                    let n = numbers[address] ?? images
                    media.append(Medium(kind: .image, n: n, url: address))
                    if !pictures.contains(where: { $0.url == address }) { pictures.append(.init(path: target, url: address)) }
                    shown = "〔图 \(n)〕" + (note == "动图" ? "" : note)
                    if let words = seen[address], !words.isEmpty { below.append(words) }
                }
                line += raw[rest..<match.range.lowerBound] + shown
                rest = match.range.upperBound
            }
            line += raw[rest...]
            let empty = line.allSatisfy { $0.isWhitespace || $0 == ">" }
            if !empty || raw.allSatisfy(\.isWhitespace) { lines.append(Self.plain(line)) }
            lines += below
        }
        // 正文里没写到的视频（电脑上的文件）：话接在最后
        for index in films..<max(films, videos.count) {
            let said = Self.said(videos[index], transcripts)
            if !said.isEmpty { lines += ["", "〔视频 \(index + 1)〕"] + said }
        }
        if let own {
            pictures.append(own)
            if let words = seen[own.url], !words.isEmpty { lines += ["", "〔图 1〕", words] }
        }
        body = Self.tidy(lines)
    }

    private static func said(_ video: String, _ transcripts: Transcripts) -> [String] {
        (transcripts[video] ?? []).map { $0.text.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// 两头的空行去掉，中间连着的只留一个
    private static func tidy(_ lines: [String]) -> String {
        var kept: [String] = []
        for line in lines where !(line.isEmpty && kept.last?.isEmpty ?? true) { kept.append(line) }
        while kept.last?.isEmpty == true { kept.removeLast() }
        return kept.joined(separator: "\n")
    }

    // MARK: - 一行里的记号

    private static let rules: [(pattern: String, template: String)] = [
        (#"(\*\*|__|~~)(?=\S)(.+?)(?<=\S)\1"#, "$2"),
        (#"(?<![\w*\\])\*(?=\S)([^*]+?)(?<=[^\s\\])\*(?![\w*])"#, "$1"),
        (#"(?<!`)`([^`]+)`(?!`)"#, "$1"),
        (#"\\([\\`*_{}\[\]()#+\-=.!|<>~])"#, "$1"),
    ]

    /// 标题、列表、引用的记号留着（看得出层次），一句话中间的去掉；链接只留字，网址写到行末
    private static func plain(_ line: String) -> String {
        var line = line, links: [String] = []
        for match in line.matches(of: /\[((?:\\.|[^\]\\])*)\]\(<?(\S*?)>?\)/).reversed() {
            let words = String(match.output.1), target = String(match.output.2)
            let web = target.hasPrefix("http")
            let itself = web && (words == target || target.hasSuffix(words))
            line.replaceSubrange(match.range, with: itself ? target : words)
            if web, !itself { links.insert(words + " " + target, at: 0) }
        }
        for rule in rules where line.contains(where: { "*_~`\\".contains($0) }) {
            line = line.replacingOccurrences(of: rule.pattern, with: rule.template, options: .regularExpression)
        }
        while line.last?.isWhitespace == true { line.removeLast() }
        return links.isEmpty ? line : line + " 〔链接：" + links.joined(separator: "；") + "〕"
    }
}
