import Foundation

// X 的长文（Article）：标题、封面、正文。正文是一段一段的（X 用的是 Draft.js 的 blocks 格式）：
// 每段有类型（普通段落、小标题、列表、引用、代码……），段里的链接记在 entityRanges 里，
// 位置按 UTF-16 算（网页里 JavaScript 字符串的算法）。插图、分隔线、嵌入的推文、贴进来的代码是单独一段（atomic），
// 内容记在 entityMap 里，插图的地址在 media_entities 里。首页只带标题和开头，没有正文（blocks 为空）；长文页才有全文。
struct XArticle: Sendable {
    enum Block: Sendable, Equatable {
        case paragraph(String)
        case heading(level: Int, String)
        case bullet(String)
        case numbered(String)
        case quote(String)
        case code(String)
        /// X 编辑器里贴进来的 Markdown（代码块多半是这样存的），原样写进 md
        case markdown(String)
        case media(XMedia)
        /// 长文里嵌入的一条推文，只记它的链接
        case tweet(url: String)
        case divider
    }

    let title: String
    let cover: XMedia?
    let blocks: [Block]

    /// tweetURL：长文所在推文的链接，长文里的视频没下载，写它让人去 X 上看
    init?(_ result: JSONValue, tweetURL: String) {
        guard result.isObject, let title = result["title"].string else { return nil }
        self.title = title
        cover = Self.media(result["cover_media"]["media_info"], tweetURL: tweetURL)
        let entities = Self.entities(result["content_state"]["entityMap"])
        let media = Dictionary((result["media_entities"].array ?? []).compactMap { entity -> (String, XMedia)? in
            guard let id = entity["media_id"].string, let media = Self.media(entity["media_info"], tweetURL: tweetURL) else { return nil }
            return (id, media)
        }, uniquingKeysWith: { first, _ in first })
        blocks = (result["content_state"]["blocks"].array ?? []).flatMap { Self.blocks(from: $0, entities: entities, media: media) }
    }

    /// 长文里的图（ApiImage）、动图（ApiGif，存 MP4）、视频（ApiVideo，只留链接）
    private static func media(_ info: JSONValue, tweetURL: String) -> XMedia? {
        let poster = info["preview_image"]["original_img_url"].string
        let result: XMedia? = switch info["__typename"].string {
        case "ApiGif": XMedia.sharpestMP4(info["variants"]).map { XMedia(kind: .gif, url: $0) }
        case "ApiVideo": XMedia(kind: .video, url: tweetURL, poster: poster)
        default: info["original_img_url"].string.map { XMedia(kind: .photo, url: XMedia.original($0)) }
        }
        guard var media = result else { return nil }
        media.width = Int(info["original_info"]["width"].int ?? info["original_img_width"].int ?? 0)
        media.height = Int(info["original_info"]["height"].int ?? info["original_img_height"].int ?? 0)
        return media
    }

    private static func blocks(from block: JSONValue, entities: [String: JSONValue], media: [String: XMedia]) -> [Block] {
        let ranges = block["entityRanges"].array ?? []
        if block["type"].string == "atomic" {
            let entity = ranges.first.flatMap { key($0["key"]) }.flatMap { entities[$0] } ?? .null
            let data = entity["data"]
            switch entity["type"].string {
            case "MEDIA":
                return (data["mediaItems"].array ?? []).compactMap { item in
                    (item["mediaId"].string ?? item["media_id"].string).flatMap { media[$0] }.map(Block.media)
                }
            case "DIVIDER": return [.divider]
            case "TWEET": return data["tweetId"].string.map { [.tweet(url: "https://x.com/i/status/\($0)")] } ?? []
            case "MARKDOWN": return data["markdown"].string.map { [.markdown($0)] } ?? []
            default: return []
            }
        }
        let text = linked(block["text"].string ?? "", ranges: ranges, entities: entities)
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return [] }
        switch block["type"].string {
        case "header-one": return [.heading(level: 1, text)]
        case "header-two": return [.heading(level: 2, text)]
        case "header-three": return [.heading(level: 3, text)]
        case "unordered-list-item": return [.bullet(text)]
        case "ordered-list-item": return [.numbered(text)]
        case "blockquote": return [.quote(text)]
        case "code-block": return [.code(text)]
        default: return [.paragraph(text)]
        }
    }

    /// 段里带链接的字写成 [字](链接)。从后往前换，前面的位置不受影响
    private static func linked(_ text: String, ranges: [JSONValue], entities: [String: JSONValue]) -> String {
        var result = text as NSString
        let links = ranges.compactMap { range -> (NSRange, String)? in
            guard let offset = range["offset"].int, let length = range["length"].int, let key = key(range["key"]),
                  entities[key]?["type"].string == "LINK", let url = entities[key]?["data"]["url"].string,
                  offset >= 0, length > 0, Int(offset + length) <= result.length else { return nil }
            return (NSRange(location: Int(offset), length: Int(length)), url)
        }
        for (range, url) in links.sorted(by: { $0.0.location > $1.0.location }) {
            result = result.replacingCharacters(in: range, with: "[\(result.substring(with: range))](\(url))") as NSString
        }
        return result as String
    }

    /// entityMap 有两种写法：数组 [{key, value}]，或者以 key 为名字的对象
    private static func entities(_ map: JSONValue) -> [String: JSONValue] {
        if let list = map.array {
            return Dictionary(list.compactMap { item in key(item["key"]).map { ($0, item["value"]) } }, uniquingKeysWith: { first, _ in first })
        }
        if case .object(let fields) = map { return fields }
        return [:]
    }

    /// entity 的 key 有时写成数字、有时写成字符串
    private static func key(_ value: JSONValue) -> String? {
        value.string ?? value.int.map(String.init)
    }
}
