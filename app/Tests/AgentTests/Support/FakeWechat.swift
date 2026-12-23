import Foundation
@testable import Agent

// 照真公众号文章页的字段编的假文章（2026-12-02 用两篇真文章核对过页面里有哪些字段），和插件检查的 浏览器插件/检查/仿公众号页面.mjs
// 是同一套字段；内容全是虚构的。插件交来的 raw 见 浏览器插件/平台/公众号/文章数据.js；整页（page）照插件剥掉外层以后的样子编。
enum FakeWechat {
    static let biz = "MzkxMjM0NTY3OA=="
    /// 公众号编号：biz 解出来的那串数字（作者编号用它）
    static let account = "3912345678"
    /// 2026-12-02 10:00 北京时间
    static let published: Int64 = 1_796_176_800
    static let shortLink = "https://mp.weixin.qq.com/s/FakeShortLink01"
    static let longLink = "https://mp.weixin.qq.com/s?__biz=MzkxMjM0NTY3OA==&mid=2247480001&idx=1&sn=0123456789abcdef"

    static func id(mid: String = "2247480001", idx: String = "1") -> String { "\(biz)_\(mid)_\(idx)" }

    static let body = """
        <section style="font-size: 15px;"><p>第一段讲<strong>重点</strong>。</p><p><img src="https://mmbiz.qpic.cn/fake/body-1.jpg" data-ratio="0.5"/></p>\
        <h2>小标题</h2><p>第二段有<a href="https://example.com/more">链接</a>。</p></section>
        """

    /// 正文里夹着两段视频（公众号这条线第 23 张）：微信把每段包在 id 是 js_mpvedio_wrapper_<编号> 的一层里（照 2026-12-16 真原版里那一层的写法）；
    /// 编号和假微信（FakeWechatVideoServer）文章页里的对得上：wxv_1001 能放，wxv_1002 发布者删了
    static let videoBody = body + """
        <section><div id="js_mpvedio_wrapper_wxv_1001" style="position:relative;height:100%"><span>视频一</span></div></section>\
        <section><div id="js_mpvedio_wrapper_wxv_1002" style="position:relative;height:100%"><span>视频二</span></div></section>\
        <section><div id="js_mpvedio_wrapper_wxv_1001" style="position:relative;height:100%"><span>又放一次视频一</span></div></section>
        """

    /// 插件交来的整页：剥掉外层的文章页（标题、作者那一行、正文和套着它们的那几层，head 里只有样式），正文区里是 body
    static func page(body: String = body) -> String {
        """
        <html xmlns="http://www.w3.org/1999/xhtml"><head><link rel="stylesheet" href="https://res.wx.qq.com/fake/appmsg.css"/>\
        <style>.rich_media_title { font-size: 22px; }</style></head><body id="activity-detail" class="zh_CN">\
        <div id="img-content" class="rich_media_wrp"><h1 class="rich_media_title" id="activity-name">虚构的公众号文章</h1>\
        <div id="meta_content" class="rich_media_meta_list"><span class="rich_media_meta rich_media_meta_text">张三</span></div>\
        <div id="js_content" class="rich_media_content">\(body)</div></div></body></html>
        """
    }

    static func article(title: String = "虚构的公众号文章", mid: String = "2247480001", idx: String = "1", type: String = "article",
                        author: String = "张三", original: Bool = true, page: String = page(), published: Int64? = published,
                        summary: String = "一句话摘要", cover: String = "https://mmbiz.qpic.cn/fake/cover.jpg",
                        avatar: String = "https://mmbiz.qpic.cn/fake/avatar.png", trial: Bool = false, text: String? = nil,
                        pictures: [JSONValue]? = nil) -> JSONValue {
        var raw: [String: JSONValue] = [
            "type": .string(type),
            "biz": .string(biz), "mid": .string(mid), "idx": .string(idx), "sn": .string("0123456789abcdef"),
            "title": .string(title),
            "summary": .string(summary),
            "account": .object([
                "name": .string("虚构公众号"), "avatar": .string(avatar),
                "user_name": .string("gh_fake000001"), "alias": .string("fakeaccount"),
            ]),
            "author": .string(author),
            "url": .string(shortLink),
            "cover": .string(cover),
            "original": .bool(original),
            "page": .string(page),
        ]
        if let published { raw["published"] = .int(published) }
        // 付费文章没买：插件只在这时写这一项（第 07 张）
        if trial { raw["trial"] = .bool(true) }
        // 短文的字（第 08 张）：插件只在短文时写这一项
        if let text { raw["text"] = .string(text) }
        // 小绿书的图（第 08 张）：插件只在小绿书时写这一项
        if let pictures { raw["pictures"] = .array(pictures) }
        return .object(raw)
    }

    /// 短文的字：两段，中间空一行（和插件检查的 仿公众号数据.mjs 一样）
    static let text = "今天只说一件事：\n短文也能存进 himind。\n\n第二段 & 符号 <不是标签>。"
    /// 短文的整页：插件剥外层时没有正文区可留，只剩样式，body 是空的
    static let skeleton = """
        <html xmlns="http://www.w3.org/1999/xhtml"><head><link rel="stylesheet" href="https://res.wx.qq.com/fake/appmsg.css"/>\
        <style>.share_text { font-size: 17px; }</style></head><body id="activity-detail" class="zh_CN page_share_text"></body></html>
        """

    /// 小绿书的字和图（和插件检查的 仿公众号数据.mjs 一样）：第二张页面上没写宽高（插件交来 0）
    static let pictureText = "周末去看海。\n第二行 & <好天气>。"
    static let pictureURLs = ["https://mmbiz.qpic.cn/fake/pic-1.jpg", "https://mmbiz.qpic.cn/fake/pic-2.jpg"]
    static func picture(_ url: String, _ width: Int64, _ height: Int64) -> JSONValue {
        .object(["url": .string(url), "width": .int(width), "height": .int(height)])
    }

    /// 插件交来的一条小绿书（第 08 张）：没有整页、署名，封面是第一张图
    static func pictures(_ pictures: [JSONValue] = [picture(pictureURLs[0], 1080, 1440), picture(pictureURLs[1], 0, 0)], text: String = pictureText,
                         cover: String = pictureURLs[0]) -> JSONValue {
        article(title: "周末", mid: "2247480200", type: "picture", author: "", original: false, page: "", summary: "", cover: cover,
                text: text, pictures: pictures)
    }

    /// 插件交来的一条短文（第 08 张）：没有标题、署名、封面，标题是第一行字
    static func textPost(text: String = text, page: String = skeleton) -> JSONValue {
        article(title: "今天只说一件事：", mid: "2247480100", type: "text", author: "", original: false, page: page, summary: "", cover: "", text: text)
    }

    /// 插件照第 2 版发来的收件请求；page 是打开的那个地址（短链接、长链接都一样存成一篇）
    static func collect(_ action: String = "save", page: String = shortLink, rootId: String? = nil, kind: String = "article",
                        raw: JSONValue = article()) -> JSONValue {
        .object([
            "version": .int(PluginProtocol.version),
            "source": .string(Source.wechat.id),
            "action": .string(action),
            "page_url": .string(page),
            "root": .object(["kind": .string(kind), "id": .string(rootId ?? "\(raw["biz"].string ?? "")_\(raw["mid"].string ?? "")_\(raw["idx"].string ?? "")"),
                             "url": .string(raw["url"].string ?? "")]),
            "raw": raw,
            "captured_at": .string("2026-12-03T01:00:00Z"),
        ])
    }

    static func query(_ ids: [String]) -> JSONValue {
        .object(["version": .int(PluginProtocol.version), "source": .string(Source.wechat.id), "ids": .array(ids.map(JSONValue.string))])
    }
}
