import Foundation

/// 哔哩哔哩图文正文里的一段段怎么读、怎么写进 内容.md（哔哩哔哩这条线第 05 张）。
/// 照 module_content.paragraphs，字段 2026-12-24 在没登录的七个真页面上核对过：
/// 字和小标题在 text.nodes、heading.nodes（heading.level 是第几级，最大的是 2），每个节点是 word.words、rich（text 加 jump_url）或 formula.latex_content；
/// 图在 pic.pics；代码在 code（content、lang）；链接卡在 link_card.card，哪种卡就在哪一格里（都有 title、jump_url）。
/// 引用和列表有两种写法：opus 页自带的一层层套着（blockquote.children、list.children 每项自己的 children，里面又是一段段），
/// 哔哩哔哩的读接口回的摊平了（引用是 para_type 4 的 text，列表项的字直接在 list.items 的 nodes 里）。list.style 1 编号、2 圆点，每项有 order、level。
/// 不认的种类（分隔线、投票）里没有字，跳过。
enum BiliParagraphs {
    /// 一小截字；带网址的（别的视频、专栏、网页）是链接，# 话题只指向搜索，当普通字
    struct Span: Sendable, Equatable {
        let text: String
        var link: String?
    }

    enum Shape: Sendable, Equatable {
        case plain
        case heading(Int)
        case quote
        /// 列表的一项：记号（「1.」或「·」）和第几层（从 1 起）
        case item(String, level: Int)
    }

    enum Piece: Sendable, Equatable {
        case words([Span], Shape)
        case code(String, language: String)
        case image(BiliOpus.Image)
    }

    static func pieces(_ paragraph: JSONValue, shape: Shape = .plain) -> [Piece] {
        if let pictures = paragraph["pic"]["pics"].array { return images(pictures).map(Piece.image) }
        if let children = paragraph["blockquote"]["children"].array { return children.flatMap { pieces($0, shape: .quote) } }
        if let items = paragraph["list"]["children"].array ?? paragraph["list"]["items"].array {
            return items.enumerated().flatMap { item($1, at: $0, numbered: paragraph["list"]["style"].int == 1) }
        }
        if let code = paragraph["code"]["content"].string {
            let text = code.trimmingCharacters(in: .newlines)
            return text.isEmpty ? [] : [.code(text, language: BiliFields.line(paragraph["code"]["lang"]))]
        }
        if let card = card(paragraph["link_card"]["card"]) { return [.words([card], shape)] }
        if let nodes = paragraph["heading"]["nodes"].array {
            return words(nodes, .heading(max(Int(paragraph["heading"]["level"].int ?? 2), 2)))
        }
        return words(paragraph["text"]["nodes"].array ?? [], paragraph["para_type"].int == 4 ? .quote : shape)
    }

    static func images(_ pictures: [JSONValue]) -> [BiliOpus.Image] {
        pictures.compactMap { picture in
            BiliFields.image(picture["url"]).map {
                BiliOpus.Image(url: $0, width: BiliFields.count(picture["width"]) ?? 0, height: BiliFields.count(picture["height"]) ?? 0)
            }
        }
    }

    /// 列表的一项：头一段字带上记号，后面的（同一项里的图、第二段字）照原样跟着
    private static func item(_ item: JSONValue, at index: Int, numbered: Bool) -> [Piece] {
        var found = words(item["nodes"].array ?? [], .plain) + (item["children"].array ?? []).flatMap { pieces($0) }
        let level = max(Int(item["level"].int ?? 1), 1)
        for (at, piece) in found.enumerated() {
            guard case .words(var spans, .plain) = piece else { continue }
            // 圆点列表里作者又自己打了一个圆点的，只留一个
            if !numbered, let first = spans.first, let mark = first.text.first, "・·•●".contains(mark), first.text.count > 1 {
                spans[0] = Span(text: String(first.text.dropFirst().drop(while: \.isWhitespace)), link: first.link)
            }
            found[at] = .words(spans, .item(numbered ? "\(item["order"].int ?? Int64(index + 1))." : "·", level: level))
            break
        }
        return found
    }

    /// 只有空白的一段不要；前后的空白、换行去掉
    private static func words(_ nodes: [JSONValue], _ shape: Shape) -> [Piece] {
        var spans = nodes.compactMap(span)
        while let first = spans.first {
            let text = String(first.text.drop(while: \.isWhitespace))
            if text.isEmpty { spans.removeFirst(); continue }
            spans[0] = Span(text: text, link: first.link)
            break
        }
        while let last = spans.last {
            let text = String(last.text.reversed().drop(while: \.isWhitespace).reversed())
            if text.isEmpty { spans.removeLast(); continue }
            spans[spans.count - 1] = Span(text: text, link: last.link)
            break
        }
        return spans.isEmpty ? [] : [.words(spans, shape)]
    }

    private static func span(_ node: JSONValue) -> Span? {
        let rich = node["rich"]
        let text = node["word"]["words"].string ?? rich["text"].string ?? rich["orig_text"].string ?? node["formula"]["latex_content"].string
        return text.flatMap { $0.isEmpty ? nil : Span(text: $0, link: link(rich["jump_url"])) }
    }

    /// 网址照原样留（外面的网站有的只有 http）；话题指向的搜索页不要
    private static func link(_ value: JSONValue) -> String? {
        guard var text = value.string else { return nil }
        if text.hasPrefix("//") { text = "https:" + text }
        guard let url = URL(string: text), ["http", "https"].contains(url.scheme), let host = url.host, host != "search.bilibili.com" else { return nil }
        return text
    }

    private static func card(_ card: JSONValue) -> Span? {
        guard case .object(let kinds) = card else { return nil }
        return kinds.sorted { $0.key < $1.key }.lazy.compactMap { _, kind in
            let title = BiliFields.line(kind["title"])
            return title.isEmpty ? nil : link(kind["jump_url"]).map { Span(text: title, link: $0) }
        }.first
    }

    // MARK: 写出来

    /// 纯文字（详情、搜索、按意思搜）：链接在后面括号里写网址，字就是网址的不重写
    static func text(_ piece: Piece) -> String? {
        switch piece {
        case .image: return nil
        case .code(let code, _): return code
        case .words(let spans, let shape):
            let words = spans.map { span in span.link.map { span.text.contains("://") ? span.text : "\(span.text)（\($0)）" } ?? span.text }.joined()
            guard case .item(let mark, let level) = shape else { return words }
            return String(repeating: "  ", count: level - 1) + mark + " " + words
        }
    }

    /// 一整篇照先后写成 MD：给 AI 读的 内容.md 和窗口里的专栏正文同一份写法，只有图写哪个地址不一样（image）
    static func markdown(_ pieces: [Piece], image: (BiliOpus.Image) -> String) -> [String] {
        var lines: [String] = []
        var before: Piece?
        for piece in pieces {
            lines += gap(before, piece) + markdown(piece)
            if case .image(let picture) = piece { lines.append(image(picture)) }
            before = piece
        }
        return lines
    }

    /// 一段的几行；图由上面那个写，这里没有
    private static func markdown(_ piece: Piece) -> [String] {
        switch piece {
        case .image: return []
        case .code(let code, let language):
            var fence = "```"
            while code.contains(fence) { fence += "`" }
            return [fence + (language == "plaintext" ? "" : language)] + code.components(separatedBy: .newlines) + [fence]
        case .words(let spans, let shape):
            let plain = spans.map(markdown).joined().components(separatedBy: .newlines)
            if case .heading(let level) = shape { return [String(repeating: "#", count: min(level, 6)) + " " + plain.joined(separator: " ")] }
            let lines = plain.map(HTMLToMarkdown.safeStart)
            switch shape {
            case .plain, .heading: return lines
            case .quote: return lines.map { "> " + $0 }
            case .item(let mark, let level):
                let indent = String(repeating: "    ", count: level - 1)
                return lines.enumerated().map { indent + ($0 == 0 ? (mark == "·" ? "-" : mark) + " " : "  ") + $1 }
            }
        }
    }

    /// 两样挨着时中间写什么：同一个列表的几项紧挨着，同一段引用空一行「>」，别的空一行
    private static func gap(_ before: Piece?, _ after: Piece) -> [String] {
        switch (before, after) {
        case (.words(_, .item), .words(_, .item)): []
        case (.words(_, .quote), .words(_, .quote)): [">"]
        default: [""]
        }
    }

    private static func markdown(_ span: Span) -> String {
        guard let link = span.link else { return HTMLToMarkdown.escaped(span.text) }
        return span.text.contains("://") ? span.text : "[\(HTMLToMarkdown.escaped(span.text))](\(HTMLToMarkdown.linkTarget(link)))"
    }
}
