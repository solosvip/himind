import Foundation

// 公众号小绿书（图片分享，公众号这条线第 08 张）的一张图：插件从页面脚本的 picture_page_info_list 里取的地址和宽高（小绿书.js）。
// 小绿书不写原版：图和字拼成一页只为转 内容.md（图在上、字在下，和小绿书页上一样），图照下载设置下（和普通图文的图一样编号）。
struct WechatPicture: Sendable, Equatable {
    let url: String
    /// 页面没写宽高的照小绿书常见的 3:4（1080 × 1440）
    let width: Int
    let height: Int

    static let defaultSize = (width: 1080, height: 1440)
    /// 一条小绿书最多这么多张（微信自己最多 20 张，多给的不认，免得一条请求塞进几千张图）
    static let limit = 20

    /// 插件交来的图：一张也没有、地址不是 http(s) 的拒收
    static func list(_ raw: JSONValue) throws(Rejection) -> [WechatPicture] {
        let pictures = (raw.array ?? []).prefix(limit).compactMap { one -> WechatPicture? in
            guard let url = one["url"].string?.trimmingCharacters(in: .whitespaces), XHTML.isWeb(url) else { return nil }
            let width = one["width"].int ?? 0
            let height = one["height"].int ?? 0
            let sized = width > 0 && height > 0
            return WechatPicture(url: url, width: sized ? Int(width) : defaultSize.width, height: sized ? Int(height) : defaultSize.height)
        }
        guard !pictures.isEmpty else { throw .badRequest("小绿书缺图片，请刷新页面后重试") }
        return pictures
    }

    /// 图和字拼成的一页（XHTML，WechatPage 读）：正文区里一张图一段，下面是字（空一行另起一段）
    static func page(_ pictures: [WechatPicture], text: String) -> String {
        let images = pictures.map { #"<p><img src=""# + CleanHTML.escape($0.url, quote: true) + #""/></p>"# }.joined()
        return #"<html xmlns="http://www.w3.org/1999/xhtml"><head></head><body><div id="js_content">"#
            + images + WechatTextPost.paragraphs(text) + "</div></body></html>"
    }
}
