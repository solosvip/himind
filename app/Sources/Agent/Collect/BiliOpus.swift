import Foundation

/// 插件交来的一条哔哩哔哩图文（动态、专栏现在是同一种页面，哔哩哔哩这条线第 02 张）：raw 是 { opus: { id_str, basic, modules }, comments }
/// （comments 不在这里读，见 BiliComments）。opus 照 opus 页自带的那一份（__INITIAL_STATE__.detail，插件只留下用得上的几个模块）：
/// MODULE_TYPE_TITLE（module_title.text，动态常没有）、MODULE_TYPE_AUTHOR（module_author 的 mid、name、face、pub_ts）、
/// MODULE_TYPE_TOP（module_top.display.album.pics：摆在最上面的图，专栏的头图、有一种动态的图只在这里，有的就是正文里那几张）、
/// MODULE_TYPE_CONTENT（module_content.paragraphs，一段段怎么读在 BiliParagraphs）、
/// MODULE_TYPE_EXTEND（module_extend.items 的 text，标签）、MODULE_TYPE_TOPIC（module_topic.name，话题）、
/// MODULE_TYPE_COLLECTION（module_collection.name，收录在哪个文集）、
/// MODULE_TYPE_STAT（module_stat 的 like、coin、favorite、forward、comment，每样一个 count）。2026-12-24 在没登录的七个真页面上核对过。
/// basic 说评论归在哪一处（comment_type、comment_id_str）：专栏的是 12，编号就是老网址 /read/cv… 里那个（第 10 张起有）。
struct BiliOpus: Sendable {
    struct Image: Sendable, Equatable {
        let url: String
        let width: Int
        let height: Int
    }

    let id: String
    /// 专栏在老网址里的编号（cv…）；动态、第 10 张以前存的没有。有它的是专栏，窗口里排成一篇文章（第 07 张）
    let column: String?
    let title: String
    let authorId: String
    let authorName: String
    let avatar: String?
    let published: Date
    /// 正文照页面的先后；只摆在最上面、正文里没有的图排在前头
    let pieces: [BiliParagraphs.Piece]
    let tags: [String]
    /// 收录在哪个文集；没有是 nil
    let collection: String?
    let likes: Int?
    let coins: Int?
    let favorites: Int?
    let forwards: Int?
    let comments: Int?

    var url: String { Self.page(id) }
    static func page(_ id: String) -> String { BiliFields.host + "/opus/" + id }

    var images: [Image] { pieces.compactMap { if case .image(let image) = $0 { image } else { nil } } }
    /// 全部的字，一段一行
    var text: String { pieces.compactMap(BiliParagraphs.text).joined(separator: "\n") }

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
        let body = (modules["MODULE_TYPE_CONTENT"]?["paragraphs"].array ?? []).flatMap { BiliParagraphs.pieces($0) }
        let shown = Set(body.compactMap { if case .image(let image) = $0 { image.url } else { nil } })
        let top = BiliParagraphs.images(modules["MODULE_TYPE_TOP"]?["display"]["album"]["pics"].array ?? []).filter { !shown.contains($0.url) }
        let pieces = top.map(BiliParagraphs.Piece.image) + body
        let title = BiliFields.line(modules["MODULE_TYPE_TITLE"]?["text"] ?? .null)
        guard !pieces.isEmpty || !title.isEmpty else { throw .badRequest("这条哔哩哔哩图文没有读到内容，请刷新页面后重试") }
        self.id = id
        column = opus["basic"]["comment_type"].int == 12 ? BiliFields.number(opus["basic"]["comment_id_str"]).map(BiliLink.column) : nil
        self.title = title
        self.authorId = authorId
        let name = BiliFields.line(author["name"])
        authorName = name.isEmpty ? "哔哩哔哩用户" : name
        avatar = BiliFields.image(author["face"])
        self.published = published
        self.pieces = pieces
        var tags: [String] = []
        for tag in (modules["MODULE_TYPE_EXTEND"]?["items"].array ?? []).map({ $0["text"] }) + [modules["MODULE_TYPE_TOPIC"]?["name"] ?? .null] {
            let name = BiliFields.line(tag)
            if !name.isEmpty, !tags.contains(name) { tags.append(name) }
        }
        self.tags = tags
        let collection = BiliFields.line(modules["MODULE_TYPE_COLLECTION"]?["name"] ?? .null)
        self.collection = collection.isEmpty ? nil : collection
        let stat = modules["MODULE_TYPE_STAT"] ?? .null
        likes = BiliFields.count(stat["like"]["count"])
        coins = BiliFields.count(stat["coin"]["count"])
        favorites = BiliFields.count(stat["favorite"]["count"])
        forwards = BiliFields.count(stat["forward"]["count"])
        comments = BiliFields.count(stat["comment"]["count"])
    }
}
