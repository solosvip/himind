import Foundation

/// 插件交来的整页（剥掉外层的公众号文章页，浏览器序列化出来的 XHTML；浏览器插件/平台/公众号/整页.js 做的），读一遍：
/// 原版照整页写（WechatOriginal），内容.md 从正文区（#js_content）转（WechatContents）。
struct WechatPage {
    /// <html>
    let root: XMLElement
    /// 正文区
    let body: XMLElement

    /// 读不懂、找不到正文区的抛 XHTML.Unreadable
    init(_ xhtml: String) throws {
        root = try XHTML.root(xhtml)
        guard let body = XHTML.element(id: "js_content", in: root) else { throw XHTML.Unreadable(description: "整页里没有正文区") }
        self.body = body
    }
}
