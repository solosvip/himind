import Foundation

/// 插件交来的一篇公众号文章（浏览器插件/平台/公众号/文章数据.js 从这一页已有的数据里取的；公众号这条线第 02 张）。
/// 收件时照它核对，拿不到要紧的几样就拒收、说清缺了什么；重写 内容.md 时从 .原始数据.json 里再读一遍。
struct WechatArticle: Sendable {
    /// 文章编号四件里的前三件：公众号编号、消息编号、第几篇；同一篇的短链接、长链接都是这三样
    let biz: String
    let mid: String
    let idx: String
    let title: String
    /// 作者写的摘要；没写是空的
    let summary: String
    let account: String
    let avatar: String?
    /// 署名（文章里写的作者）；没有是空的。不当作者，作者是公众号
    let byline: String
    let published: Date
    /// 原文链接（页面给的短链接）
    let url: String
    let cover: String?
    let original: Bool
    /// 付费文章没买：插件交来的只是看得到的试读部分（第 07 张），内容.md 开头写明
    let trial: Bool
    /// 整页：插件剥掉外层的文章页（浏览器序列化出来的 XHTML，WechatPage 读），原版就是它，内容.md 从它的正文区转；
    /// 短文的只有样式、body 是空的（也可能整个是空的），读的时候照 WechatTextPost 把字拼进去（whole）；小绿书的用不上，是空的
    let page: String
    let kind: Kind

    /// 哪一种（第 08 张）：普通图文；短文（只有字，一行一行照页面上的）；小绿书（图照页面上的先后，字可以是空的）
    enum Kind: Sendable, Equatable {
        case article
        case text(String)
        case pictures([WechatPicture], text: String)
    }

    /// 认这一篇用的编号：公众号编号_消息编号_第几篇
    var key: String { "\(biz)_\(mid)_\(idx)" }

    /// 作者编号：公众号编号。页面上的 biz 是它的 Base64，解出来是一串数字就用数字；
    /// 头像拿它当文件名，只能有字母、数字、-、_，解不出数字的换成网址里用的那套 Base64 写法、去掉补位的等号
    var accountId: String {
        if let data = Data(base64Encoded: biz), let text = String(data: data, encoding: .utf8), text.wholeMatch(of: /\d{1,20}/) != nil { return text }
        return biz.replacingOccurrences(of: "=", with: "").replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
    }

    init(_ raw: JSONValue) throws(Rejection) {
        let words = raw["text"].string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        switch raw["type"].string {
        case "article": kind = .article
        case "text":
            guard !words.isEmpty else { throw .badRequest("公众号短文缺字，请刷新页面后重试") }
            kind = .text(words)
        case "picture": kind = .pictures(try WechatPicture.list(raw["pictures"]), text: words)
        default: throw .badRequest("认不出这篇公众号文章的类型，请更新插件和 himind 后重试")
        }
        guard let biz = raw["biz"].string, biz.wholeMatch(of: /[A-Za-z0-9+\/]{2,64}={0,2}/) != nil,
              let mid = raw["mid"].string, mid.wholeMatch(of: /\d{1,20}/) != nil,
              let idx = raw["idx"].string, idx.wholeMatch(of: /\d{1,3}/) != nil else {
            throw .badRequest("公众号文章缺文章编号，请刷新页面后重试")
        }
        let title = Self.text(raw["title"])
        guard !title.isEmpty else { throw .badRequest("公众号文章缺标题，请刷新页面后重试") }
        let account = Self.text(raw["account"]["name"])
        guard !account.isEmpty else { throw .badRequest("公众号文章缺公众号名，请刷新页面后重试") }
        let page = raw["page"].string ?? ""
        guard kind != .article || !page.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw .badRequest("公众号文章缺正文，请刷新页面后重试")
        }
        // 文件夹名的日期用它，定了就不改；读不出来就拒收，不拿保存时间顶上
        guard let seconds = raw["published"].int, seconds > 0 else {
            throw .badRequest("公众号文章的发布时间读不出来，微信页面可能已改版，请更新插件和 himind 后重试")
        }
        self.biz = biz
        self.mid = mid
        self.idx = idx
        self.title = title
        summary = Self.text(raw["summary"])
        self.account = account
        avatar = Self.web(raw["account"]["avatar"])
        byline = Self.text(raw["author"])
        published = Date(timeIntervalSince1970: TimeInterval(seconds))
        // 插件总会交短链接；万一没交，拿编号拼一个（带上校验码 sn，没有它微信多半打不开）
        let sn = raw["sn"].string.map { $0.filter { $0.isLetter || $0.isNumber } } ?? ""
        url = Self.web(raw["url"]) ?? "https://mp.weixin.qq.com/s?__biz=\(biz)&mid=\(mid)&idx=\(idx)" + (sn.isEmpty ? "" : "&sn=\(sn)")
        cover = Self.web(raw["cover"])
        original = raw["original"] == .bool(true)
        trial = raw["trial"] == .bool(true)
        self.page = page
    }

    /// 一行字：换行、连着的空白并成一个空格
    private static func text(_ value: JSONValue) -> String {
        (value.string ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// 网址才要（头像、封面、原文链接）；不是 http(s) 的当没有
    private static func web(_ value: JSONValue) -> String? {
        guard let text = value.string?.trimmingCharacters(in: .whitespaces), text.hasPrefix("https://") || text.hasPrefix("http://") else { return nil }
        return text
    }
}

// 按种类（第 08 张）给出：整页、字、是不是小绿书、列表封面的尺寸
extension WechatArticle {
    /// 读整页：短文照 WechatTextPost.page 拼好，小绿书照 WechatPicture.page 拼好；读不懂、找不到正文区的抛 XHTML.Unreadable
    func whole(_ timeZone: TimeZone) throws -> WechatPage {
        switch kind {
        case .article: return try WechatPage(page)
        case .text(let text):
            return try WechatPage(WechatTextPost.page(text, skeleton: page, account: account, published: published, timeZone: timeZone))
        case .pictures(let pictures, let text): return try WechatPage(WechatPicture.page(pictures, text: text))
        }
    }

    /// 短文、小绿书的字（普通图文是 nil）
    var words: String? {
        switch kind {
        case .article: nil
        case .text(let text), .pictures(_, let text): text
        }
    }

    var isPictures: Bool {
        if case .pictures = kind { return true }
        return false
    }

    /// 列表那一行用哪张图：小绿书用第一张图（微信给小绿书的封面是从第一张图里裁的方块，照竖图的格子排就被放大裁掉一圈，
    /// 2026-12-15 用户验收时看出来的），别的用公众号封面
    var listCover: String? {
        if case .pictures(let pictures, _) = kind { return pictures.first?.url }
        return cover
    }

    /// 列表那一行封面的尺寸：小绿书照第一张图，别的照公众号封面的标准比例
    var coverSize: (width: Int, height: Int) {
        if case .pictures(let pictures, _) = kind, let first = pictures.first { return (first.width, first.height) }
        return WechatContents.coverSize
    }
}
