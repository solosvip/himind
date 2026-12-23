import Foundation

/// docx 包里用得着的几份：正文、样式、编号、脚注尾注和各自的链接表
struct WordPackage {
    struct Part {
        let root: WordNode
        /// 这一份里的链接编号 → 网址（只认网页和邮件）
        let links: [String: String]
    }

    let body: WordNode
    let links: [String: String]
    let styles: WordStyles
    let numbering: WordNumbering
    let footnotes: Part?
    let endnotes: Part?

    /// 正文、脚注最多解开这么大；样式这些小得多
    private static let textLimit = 48 << 20
    private static let tableLimit = 16 << 20

    init(_ data: Data) throws {
        let zip = try ZipArchive(data)
        let main = try Self.relations(zip, of: "").first { $0.type == "officeDocument" }?.target ?? "word/document.xml"
        guard let document = try Self.root(zip, main, limit: Self.textLimit), let body = document.first("body") else {
            throw ZipArchive.Failure.broken
        }
        self.body = body
        let relations = try Self.relations(zip, of: main)
        links = Self.links(relations)
        func related(_ type: String, limit: Int) throws -> (path: String, root: WordNode)? {
            guard let path = relations.first(where: { $0.type == type })?.target,
                  let root = try Self.root(zip, path, limit: limit) else { return nil }
            return (path, root)
        }
        func notes(_ type: String) throws -> Part? {
            guard let found = try related(type, limit: Self.textLimit) else { return nil }
            return Part(root: found.root, links: Self.links(try Self.relations(zip, of: found.path)))
        }
        styles = WordStyles(try related("styles", limit: Self.tableLimit)?.root)
        numbering = WordNumbering(try related("numbering", limit: Self.tableLimit)?.root)
        footnotes = try notes("footnotes")
        endnotes = try notes("endnotes")
    }

    private static func root(_ zip: ZipArchive, _ name: String, limit: Int) throws -> WordNode? {
        try zip.part(name, limit: limit).map(WordNode.parse)
    }

    private struct Relation {
        let id: String
        let type: String
        let target: String
        let external: Bool
    }

    /// part 这一份的关系表（"" 是整个包的）；包里的目标换成从包根算起的名字
    private static func relations(_ zip: ZipArchive, of part: String) throws -> [Relation] {
        let folder = part.split(separator: "/").dropLast().map(String.init)
        let file = part.split(separator: "/").last.map(String.init) ?? ""
        let path = (folder + ["_rels", file + ".rels"]).joined(separator: "/")
        guard let root = try root(zip, path, limit: tableLimit) else { return [] }
        return root.children.compactMap { element in
            guard let id = element.attr("Id"), let type = element.attr("Type"), let target = element.attr("Target") else { return nil }
            let external = element.attr("TargetMode") == "External"
            var path: [String] = target.hasPrefix("/") ? [] : folder
            for piece in target.split(separator: "/").map(String.init) {
                if piece == ".." { _ = path.popLast() } else if piece != "." { path.append(piece) }
            }
            return Relation(id: id, type: String(type.split(separator: "/").last ?? ""),
                            target: external ? target : path.joined(separator: "/"), external: external)
        }
    }

    private static func links(_ relations: [Relation]) -> [String: String] {
        Dictionary(relations.filter { $0.external && $0.type == "hyperlink" && WordText.isLink($0.target) }.map { ($0.id, $0.target) },
                   uniquingKeysWith: { first, _ in first })
    }
}
