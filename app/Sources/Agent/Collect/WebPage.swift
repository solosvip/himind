import Foundation

/// 插件从普通网页上取来的那一份（网页这条线第 02 张），读成好用的样子。插件那边是 浏览器插件/平台/网页/正文.js。
/// 取不到的留空，不编：很多网页没写作者、发布时间。标题也没有的拿网站顶上，列表那一行才有字。
struct WebPage: Sendable {
    let link: WebLink
    let title: String
    /// 网站自己写的名字（「少数派」）；没写是网址里的域名
    let site: String
    /// 写文章的人；没写是空的
    let byline: String
    let published: Date?
    /// 网页自己写的一句简介；没写是空的
    let summary: String
    /// 网站图标、封面的地址；没有是 nil
    let icon: String?
    let cover: String?
    /// 正文，浏览器序列化出来的 XHTML；空的是整页没有字
    let content: String
    /// 认出了正文；没认出的 content 是整页看得见的字
    let recognized: Bool

    init(_ raw: JSONValue) throws(Rejection) {
        guard let link = WebLink(raw["url"].string ?? "") else { throw .badRequest("网页缺网址，请刷新页面后重试") }
        guard let content = raw["content"].string else { throw .badRequest("网页缺正文，请刷新页面后重试") }
        self.link = link
        let title = Self.line(raw["title"])
        self.title = title.isEmpty ? link.host : title
        let site = Self.line(raw["site"])
        self.site = site.isEmpty ? link.host : site
        byline = Self.line(raw["author"])
        // 网页写的时间五花八门，插件读成秒数；没读出来、写成 1970 年或者好几天以后的当没写
        published = raw["published"].int.map { Date(timeIntervalSince1970: TimeInterval($0)) }
            .flatMap { $0.timeIntervalSince1970 > 0 && $0.timeIntervalSinceNow < 2 * 86_400 ? $0 : nil }
        summary = Self.line(raw["description"])
        icon = Self.address(raw["icon"])
        cover = Self.address(raw["cover"])
        self.content = content
        recognized = raw["recognized"] != .bool(false)
    }

    /// 写成一行：换行、连着的空白并成一个空格
    private static func line(_ value: JSONValue) -> String {
        (value.string ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static func address(_ value: JSONValue) -> String? {
        value.string.map { $0.trimmingCharacters(in: .whitespaces) }.flatMap { XHTML.isWeb($0) ? $0 : nil }
    }
}
