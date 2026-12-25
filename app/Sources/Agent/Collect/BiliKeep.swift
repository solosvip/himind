import Foundation

/// himind 自己向哔哩哔哩问来的那一份（BiliClient），只留和插件交来的一样的几样（浏览器插件/平台/哔哩哔哩 的 视频数据.js、图文数据.js 里那两张单子）：
/// 存下的原始数据不管是谁去取的都一个样。写法是「叫这个名字的一层里面留哪几样」，一串的每一个照这一串的名字算；没写到的整层照留。
enum BiliKeep {
    private static let size = ["width", "height", "rotate"]
    private static let paragraph = ["para_type", "text", "heading", "pic", "blockquote", "code", "list", "link_card"]
    private static let count = ["count"]

    private static let keys: [String: [String]] = [
        // 视频
        "videoData": ["bvid", "title", "desc", "pubdate", "duration", "pic", "redirect_url", "owner", "stat", "dimension", "pages", "ugc_season"],
        "owner": ["mid", "name", "face"],
        "stat": ["view", "danmaku", "reply", "like", "coin", "favorite", "share"],
        "dimension": size,
        "pages": ["cid", "page", "part", "duration", "dimension"],
        "ugc_season": ["id", "title"],
        "tags": ["tag_name"],
        // 动态、专栏
        "opus": ["id_str", "basic", "modules"],
        "basic": ["comment_type", "comment_id_str"],
        "modules": ["module_type"] + ["title", "top", "author", "collection", "topic", "content", "extend", "stat"].map { "module_" + $0 },
        "module_title": ["text"],
        "module_top": ["display"], "display": ["album"], "album": ["pics"], "pics": ["url", "width", "height"],
        "module_author": ["mid", "name", "face", "pub_ts"],
        "module_collection": ["id", "name"],
        "module_topic": ["id", "name"],
        "module_content": ["paragraphs"], "paragraphs": paragraph,
        "module_extend": ["items"],
        "module_stat": ["like", "coin", "favorite", "forward", "comment"],
        "like": count, "coin": count, "favorite": count, "forward": count, "comment": count,
        // 正文的一段
        "text": ["nodes"], "heading": ["level", "nodes"], "nodes": ["word", "rich", "formula"],
        "word": ["words"], "rich": ["type", "text", "orig_text", "jump_url"], "formula": ["latex_content"],
        "pic": ["pics"], "blockquote": ["children"], "code": ["lang", "content"], "list": ["style", "children", "items"],
        // 列表的一项和引用里的一段叫一个名字；标签那一串也叫 items
        "children": ["level", "order", "nodes", "children"] + paragraph, "items": ["level", "order", "nodes", "children", "text"],
        "link_card": ["card"],
    ]
    /// 这几个模块要，别的（分享、版权、充电）整个不要
    private static let modules = Set(["TITLE", "TOP", "AUTHOR", "COLLECTION", "TOPIC", "CONTENT", "EXTEND", "STAT"].map { "MODULE_TYPE_" + $0 })

    static func trimmed(_ value: JSONValue, as name: String) -> JSONValue {
        if let list = value.array {
            let wanted = name == "modules" ? list.filter { modules.contains($0["module_type"].string ?? "") } : list
            return .array(wanted.map { trimmed($0, as: name) })
        }
        guard case .object(let fields) = value else { return value }
        // 卡片里头一层是哪种卡片，名字各式各样：有标题的那几种，只留标题和去处
        if name == "card" {
            return .object(fields.filter { $0.value["title"].string != nil }.mapValues { card in
                .object(["title", "jump_url"].reduce(into: [:]) { if card[$1] != .null { $0[$1] = card[$1] } })
            })
        }
        var wanted = keys[name].map(Set.init)
        // 列表两种写法：一项项套着一段段的叫 children，摊平了的叫 items；前一种的 items 是空的，不留
        if name == "list", fields["children"]?.array != nil { wanted?.remove("items") }
        return .object(fields.reduce(into: [:]) { kept, field in
            if field.value != .null, wanted?.contains(field.key) ?? true { kept[field.key] = trimmed(field.value, as: field.key) }
        })
    }
}
