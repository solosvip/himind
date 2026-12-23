import Foundation

/// Word 的样式表：一个样式跟着它的「基于」一路找下去
struct WordStyles {
    private var styles: [String: WordNode] = [:]

    init(_ root: WordNode?) {
        for style in root?.children ?? [] where style.tag == "style" {
            if let id = style.attr("styleId") { styles[id] = style }
        }
    }

    /// 从这个样式起，一直到最底下那个
    private func chain(_ id: String?) -> [WordNode] {
        var chain: [WordNode] = [], seen: Set<String> = []
        var next = id
        // Word 自己最多套十来层；多给一些，互相当底的、几万层的到此为止
        while chain.count < 32, let id = next, seen.insert(id).inserted, let style = styles[id] {
            chain.append(style)
            next = style.val("basedOn")
        }
        return chain
    }

    private func name(_ style: WordNode) -> String { style.val("name")?.lowercased() ?? "" }

    /// 几级标题（1 起）；不是标题是 nil。outline：这一段自己写的大纲级别
    func heading(_ id: String?, outline: String?) -> Int? {
        if let outline = outline.flatMap({ Int($0) }) { return outline < 9 ? outline + 1 : nil }
        for style in chain(id) {
            let named = name(style)
            if named == "title" { return 1 }
            if named.hasPrefix("heading "), let level = Int(named.dropFirst(8)) { return level }
            if let outline = style.first("pPr")?.val("outlineLvl").flatMap({ Int($0) }) { return outline < 9 ? outline + 1 : nil }
        }
        return nil
    }

    /// 目录页的那几行（带着旧页码，正文里的标题都在，不要）
    func isContents(_ id: String?) -> Bool { chain(id).first.map { name($0).hasPrefix("toc ") } ?? false }

    /// 样式里带的编号（List Bullet 这些）
    func numbering(_ id: String?) -> (id: String?, level: Int?) {
        var found: (id: String?, level: Int?) = (nil, nil)
        for properties in chain(id).compactMap({ $0.first("pPr")?.first("numPr") }) {
            found.id = found.id ?? properties.val("numId")
            found.level = found.level ?? properties.val("ilvl").flatMap { Int($0) }
        }
        return found
    }

    /// 样式里写的开关（加粗、斜体这些）
    func toggle(_ id: String?, _ kind: String) -> Bool? {
        chain(id).lazy.compactMap { $0.first("rPr")?.toggle(kind) }.first
    }
}
