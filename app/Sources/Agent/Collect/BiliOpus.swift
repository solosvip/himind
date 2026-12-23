import Foundation

/// 插件交来的一条哔哩哔哩图文（动态、专栏现在是同一种页面，哔哩哔哩这条线第 02 张）：raw 是 { opus: { id_str, modules } }，
/// 照 opus 页自带的那一份（__INITIAL_STATE__.detail，插件只留下用得上的几个模块）：
/// MODULE_TYPE_TITLE（module_title.text，动态常没有）、MODULE_TYPE_AUTHOR（module_author 的 mid、name、face、pub_ts）、
/// MODULE_TYPE_CONTENT（module_content.paragraphs：para_type 1 是字、2 是图；字在 text.nodes，每个节点 word.words、rich.text 或 formula.latex_content）、
/// MODULE_TYPE_STAT（module_stat 的 like、coin、favorite、forward、comment，每样一个 count）。
/// 字和图 2026-12-23 在没登录的真页面上核对过；富文本、公式、列表、代码那几种的字段名是照接口的惯例写的，没在真页面上看到过。
struct BiliOpus: Sendable {
    struct Image: Sendable, Equatable {
        let url: String
        let width: Int
        let height: Int
    }

    /// 正文照页面的先后：一段字，或一张图
    enum Piece: Sendable, Equatable {
        case text(String)
        case image(Image)
    }

    let id: String
    let title: String
    let authorId: String
    let authorName: String
    let avatar: String?
    let published: Date
    let pieces: [Piece]
    let likes: Int?
    let coins: Int?
    let favorites: Int?
    let forwards: Int?
    let comments: Int?

    var url: String { Self.page(id) }
    static func page(_ id: String) -> String { BiliFields.host + "/opus/" + id }

    var images: [Image] { pieces.compactMap { if case .image(let image) = $0 { image } else { nil } } }
    /// 全部的字，一段一行
    var text: String { pieces.compactMap { if case .text(let text) = $0 { text } else { nil } }.joined(separator: "\n") }

    init(_ raw: JSONValue) throws(Rejection) {
        let opus = raw["opus"]
        guard let id = BiliFields.number(opus["id_str"]) else { throw .badRequest("哔哩哔哩图文没有读到编号，请刷新页面后重试") }
        var modules: [String: JSONValue] = [:]
        for module in opus["modules"].array ?? [] {
            guard let type = module["module_type"].string else { continue }
            modules[type] = module["module_" + type.dropFirst("MODULE_TYPE_".count).lowercased()]
        }
        let author = modules["MODULE_TYPE_AUTHOR"] ?? .null
        guard let authorId = BiliFields.number(author["mid"]) else { throw .badRequest("哔哩哔哩图文没有读到作者，请刷新页面后重试") }
        guard let published = BiliFields.time(author["pub_ts"]) else { throw .badRequest("哔哩哔哩图文没有读到发布时间，请刷新页面后重试") }
        let pieces = (modules["MODULE_TYPE_CONTENT"]?["paragraphs"].array ?? []).flatMap(Self.pieces)
        let title = BiliFields.line(modules["MODULE_TYPE_TITLE"]?["text"] ?? .null)
        guard !pieces.isEmpty || !title.isEmpty else { throw .badRequest("这条哔哩哔哩图文没有读到内容，请刷新页面后重试") }
        self.id = id
        self.title = title
        self.authorId = authorId
        let name = BiliFields.line(author["name"])
        authorName = name.isEmpty ? "哔哩哔哩用户" : name
        avatar = BiliFields.image(author["face"])
        self.published = published
        self.pieces = pieces
        let stat = modules["MODULE_TYPE_STAT"] ?? .null
        likes = BiliFields.count(stat["like"]["count"])
        coins = BiliFields.count(stat["coin"]["count"])
        favorites = BiliFields.count(stat["favorite"]["count"])
        forwards = BiliFields.count(stat["forward"]["count"])
        comments = BiliFields.count(stat["comment"]["count"])
    }

    /// 一段变成几样：图段一张张图；列表一项一行；别的把节点里的字拼起来，空段不要
    private static func pieces(_ paragraph: JSONValue) -> [Piece] {
        if let pictures = paragraph["pic"]["pics"].array {
            return pictures.compactMap { picture in
                BiliFields.image(picture["url"]).map {
                    .image(Image(url: $0, width: BiliFields.count(picture["width"]) ?? 0, height: BiliFields.count(picture["height"]) ?? 0))
                }
            }
        }
        let lines: [String]
        if let items = paragraph["list"]["items"].array {
            lines = items.map { "· " + words($0["nodes"]) }
        } else if let code = paragraph["code"]["content"].string {
            lines = [code]
        } else {
            lines = [words(paragraph["text"]["nodes"].array == nil ? paragraph["heading"]["nodes"] : paragraph["text"]["nodes"])]
        }
        return lines.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty && $0 != "·" }.map(Piece.text)
    }

    private static func words(_ nodes: JSONValue) -> String {
        (nodes.array ?? []).map { node in
            node["word"]["words"].string ?? node["rich"]["text"].string ?? node["rich"]["orig_text"].string
                ?? node["formula"]["latex_content"].string ?? ""
        }.joined()
    }
}
