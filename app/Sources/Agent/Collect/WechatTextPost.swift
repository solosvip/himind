import Foundation

// 公众号短文（只有字，公众号这条线第 08 张）：插件交来的整页只有样式、body 是空的（整页.js 剥外层时没有正文区可留），字另外交（text）。
// 这里照普通图文剥完外层的样子拼一页——套着的那几层、公众号名和发布时间那一行、正文区，字一行一个 <br/>、空一行另起一段——
// 原版（WechatOriginal）、内容.md（HTMLToMarkdown）于是和普通图文走同一条路。短文没有标题，原版不放标题那一行（列表里的标题是第一行字）。
// body 自己的属性（微信给短文页的 class 这些）照留，样式表照普通图文那样远程加载；拼出来像不像，和用户一起拿真短文核对。
enum WechatTextPost {
    /// 整页整个是空的（读不到样式）时用的空骨架
    static let empty = #"<html xmlns="http://www.w3.org/1999/xhtml"><head></head><body></body></html>"#

    /// 拼好的整页（XHTML，WechatPage 读）；插件交来的整页读不懂的抛 XHTML.Unreadable
    static func page(_ text: String, skeleton: String, account: String, published: Date, timeZone: TimeZone) throws -> String {
        let root = try XHTML.root(skeleton.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? empty : skeleton)
        let parts = (root.children ?? []).compactMap { $0 as? XMLElement }
        let head = parts.first { $0.localName == "head" }?.children?.map(\.xmlString).joined() ?? ""
        let attributes = parts.first { $0.localName == "body" }?.attributes?.map { " " + $0.xmlString }.joined() ?? ""
        let time = LocalTime.wechat(published, timeZone)
        return #"<html xmlns="http://www.w3.org/1999/xhtml"><head>"# + head + "</head><body\(attributes)>"
            + #"<div id="js_article" class="rich_media"><div class="rich_media_inner"><div id="page-content" class="rich_media_area_primary">"#
            + #"<div class="rich_media_area_primary_inner"><div id="img-content" class="rich_media_wrp">"#
            + #"<div id="meta_content" class="rich_media_meta_list">"#
            + #"<span class="rich_media_meta rich_media_meta_nickname" id="profileBt"><a id="js_name">"# + CleanHTML.escape(account) + "</a></span>"
            + #"<span id="meta_content_hide_info"><em id="publish_time" class="rich_media_meta rich_media_meta_text">"# + time + "</em></span></div>"
            + #"<div class="rich_media_content js_underline_content" id="js_content">"# + paragraphs(text) + "</div>"
            + "</div></div></div></div></div></body></html>"
    }

    /// 列表那一行的摘要从哪取：标题就是整个第一行的，从第二行起（摘要开头不重复一遍标题）；第一行太长截断了的、只有一行的，从头
    static func afterTitle(_ text: String, title: String) -> String {
        let lines = text.split(separator: "\n", maxSplits: 1)
        guard lines.count == 2, lines[0].trimmingCharacters(in: .whitespaces) == title else { return text }
        return String(lines[1])
    }

    /// 空一行（几行空白也算）另起一段，段里一行一个 <br/>；XML 写不进的控制字符去掉
    static func paragraphs(_ text: String) -> String {
        let clean = String(String.UnicodeScalarView(text.unicodeScalars.filter { $0.value >= 0x20 || $0 == "\n" || $0 == "\t" }))
        return clean.split(separator: /\n\s*\n/).map { paragraph in
            "<p>" + paragraph.split(separator: "\n", omittingEmptySubsequences: false).map { CleanHTML.escape(String($0)) }.joined(separator: "<br/>") + "</p>"
        }.joined()
    }
}
