import Foundation

/// 转发的动态里的原动态（哔哩哔哩这条线第 11 张）：插件放在 raw.orig，是 { type, id_str, opus, card }。
/// opus 和转发的那条自己一个写法（{ id_str, basic, modules }，BiliOpus 开头写着）：图文、专栏、纯文字的是全文；视频、番剧、直播这些只有作者和配的字，
/// 东西本身在 card（title、cover、jump_url，视频多 bvid、duration_text），himind 只存封面和标题，不另存成一条。
/// type 是 DYNAMIC_TYPE_NONE 的已经删了、看不到了。2026-12-24 在登录着的真页面上核对过八条（图文、视频、番剧），已删的没碰到过真的。
enum BiliOriginal: Sendable {
    case gone
    case post(Post)

    struct Post: Sendable {
        let authorName: String
        /// 和评论里的人一样只记地址，不下到本机
        let avatar: String?
        let published: Date?
        /// 原动态在哪看：视频的就是那条视频
        let url: String
        /// 专栏：窗口里照原来的先后排
        let isColumn: Bool
        let title: String
        let pieces: [BiliParagraphs.Piece]
        let card: Card?

        var images: [BiliOpus.Image] { BiliOpus.images(pieces) }
        var text: String { BiliOpus.text(pieces) }
        /// 转发的人没写字时，列表里拿它当标题
        var headline: String { [title, text, card?.title ?? ""].first { !$0.isEmpty } ?? "" }
        /// 搜得到的字
        var words: [String] { [authorName, title, text, card?.title ?? ""].filter { !$0.isEmpty } }
    }

    struct Card: Sendable {
        let title: String
        let url: String
        let cover: String?
        let duration: String?
        let isVideo: Bool
        /// 页面上没写封面多大：哔哩哔哩的封面都是 16:9
        static let size = (width: 1280, height: 720)
    }

    /// 存的图从第几张往下编号、写哪个地址由外面定
    enum Picture {
        case image(BiliOpus.Image)
        case cover(String, isVideo: Bool)
    }

    var post: Post? { if case .post(let post) = self { post } else { nil } }

    /// 不是转发的回 nil
    init?(_ orig: JSONValue) throws(Rejection) {
        guard orig.isObject else { return nil }
        if orig["type"].string == "DYNAMIC_TYPE_NONE" {
            self = .gone
            return
        }
        let opus = orig["opus"], modules = BiliOpus.modules(opus)
        guard let author = modules["MODULE_TYPE_AUTHOR"], let id = BiliFields.number(orig["id_str"]) else {
            throw .badRequest("没有读到转发的原动态，请刷新页面后重试")
        }
        let name = BiliFields.line(author["name"]), card = Card(orig["card"])
        self = .post(Post(
            authorName: name.isEmpty ? "哔哩哔哩用户" : name, avatar: BiliFields.image(author["face"]),
            published: BiliFields.time(author["pub_ts"]), url: card?.isVideo == true ? card!.url : BiliOpus.dynamicPage(id),
            isColumn: BiliOpus.column(opus) != nil, title: BiliFields.line(modules["MODULE_TYPE_TITLE"]?["text"] ?? .null),
            pieces: BiliOpus.pieces(modules), card: card))
    }

    /// 内容.md 里「原动态」那一节：谁在哪天发的、标题、照原来先后的字和图（小标题降一级，不和这一节的平起平坐）、视频这些的封面和标题
    func markdown(timeZone: TimeZone, picture: (Picture) -> String) -> [String] {
        guard case .post(let post) = self else { return ["", "## 原动态", "", "原动态已不可访问"] }
        let day = post.published.map { " · " + LocalTime.minute($0, timeZone) } ?? ""
        var lines = ["", "## 原动态", "", "[\(HTMLToMarkdown.escaped(post.authorName))](\(HTMLToMarkdown.linkTarget(post.url)))" + day]
        if !post.title.isEmpty { lines += ["", "**\(HTMLToMarkdown.escaped(post.title))**"] }
        let pieces = post.pieces.map { piece in
            if case .words(let spans, .heading(let level)) = piece { BiliParagraphs.Piece.words(spans, .heading(level + 1)) } else { piece }
        }
        lines += BiliParagraphs.markdown(pieces) { picture(.image($0)) }
        guard let card = post.card else { return lines }
        if let cover = card.cover { lines += ["", picture(.cover(cover, isVideo: card.isVideo))] }
        return lines + ["", "[\(HTMLToMarkdown.escaped(card.title))](\(HTMLToMarkdown.linkTarget(card.url)))" + (card.duration.map { " · " + $0 } ?? "")]
    }
}

extension BiliOriginal.Card {
    /// 没有标题、没有地址的不算
    init?(_ raw: JSONValue) {
        let title = BiliFields.line(raw["title"]), video = BiliFields.line(raw["bvid"])
        isVideo = video.wholeMatch(of: /BV[A-Za-z0-9]{10}/) != nil
        guard !title.isEmpty, let url = isVideo ? BiliVideo.watch(video) : BiliFields.image(raw["jump_url"]) else { return nil }
        self.title = title
        self.url = url
        cover = BiliFields.image(raw["cover"])
        let duration = BiliFields.line(raw["duration_text"])
        self.duration = duration.isEmpty ? nil : duration
    }
}
