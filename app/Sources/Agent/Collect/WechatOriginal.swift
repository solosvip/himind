import Foundation

// 每篇公众号文章的原版.html：给人看（公众号这条线第 03 张，规格「原版.html」）。2026-12-03 和用户定：整页留下、只剥外层，不照着样子重画——
// 插件交来的就是剥掉外层的文章页（标题、作者那一行、正文和套着它们的那几层，微信的样式），这里 CleanHTML 清一遍（不跑程序），
// 微信的样式表照原来的地址远程加载（不另存一份）。排版、颜色、字体、图的位置于是和在微信电脑版里看到的一样。
// 图写 图片/ 里的名字（和 内容.md 同一套编号），不在本地的由资料库换成原地址；在浏览器里直接打开也看得了：
// 内容安全规定不许跑程序，图只许从本地、这篇文章的图所在的那几个网站和微信放样式的网站拿，样式表、字体只许从微信放样式的网站拿
// （清理哪里漏了也连不到别处），看图时不带来源网址（微信的图防盗链）。由后台生成，收下、重新抓取时重写，手改会被覆盖。
enum WechatOriginal {
    /// 微信放样式表、样式里的小图标和字体的网站：原版里只认指向这里的样式表（用户定：远程加载，不留底）
    static let styleSites = ["https://res.wx.qq.com"]

    /// root：插件交来的整页（WechatPage 读好的 <html>）；image：一张图的地址 → 写进网页的路径
    static func page(_ root: XMLElement, title: String, image: @escaping (String) -> String) -> String {
        let sites = Sites()
        let html = CleanHTML.document(root, styleSites: styleSites, image: { url in
            sites.add(url)
            return image(url)
        }) {
            """

            <meta charset="utf-8">
            <meta http-equiv="Content-Security-Policy" content="\(policy(images: sites.list))">
            <meta name="referrer" content="no-referrer">
            <title>\(CleanHTML.escape(title))</title>

            """
        }
        return "<!DOCTYPE html>\n" + html + "\n"
    }

    /// 不许跑程序；图可以是本地的（图片/）、写在网页里的、这篇文章的图所在的那几个网站和微信放样式的网站的；样式表、字体只认微信放样式的网站
    static func policy(images sites: [String]) -> String {
        let wechat = styleSites.joined(separator: " ")
        return "default-src 'none'; img-src " + (["'self'", "file:", "data:"] + Set(sites + styleSites).sorted()).joined(separator: " ")
            + "; style-src 'unsafe-inline' \(wechat); font-src data: \(wechat); base-uri 'none'; form-action 'none'"
    }

    /// 正文里的图来自哪几个网站（协议加主机名、端口），照名字排
    private final class Sites {
        private var origins: Set<String> = []
        var list: [String] { origins.sorted() }

        func add(_ url: String) {
            guard let parts = URLComponents(string: url), let scheme = parts.scheme?.lowercased(), scheme == "https" || scheme == "http",
                  let host = parts.host?.lowercased(), host.wholeMatch(of: /[a-z0-9.-]+/) != nil else { return }
            origins.insert(scheme + "://" + host + (parts.port.map { ":\($0)" } ?? ""))
        }
    }
}
