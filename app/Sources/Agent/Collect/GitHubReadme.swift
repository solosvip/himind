import Foundation

/// 一个项目的说明书（GitHub这条线第 02 张）：GitHub 排好的那一段（`article.markdown-body`）先理一遍，再转成标准 Markdown（HTMLToMarkdown）。
/// 不用仓库里的原文：里面夹的网页代码会原样露出来，有的说明书根本不是 Markdown。
/// 理的几样：
/// - 小标题旁边的链接记号、复制按钮、图标去掉；指到仓库里别处的链接补成完整网址，页内跳转的只留字。
/// - 外站的图 GitHub 换成了自己的中转地址，换回原地址（`data-canonical-src`）；徽章、贡献者头像墙、小图标不要。
/// - 视频只留一条链接；清单前面的勾写成 ☑、☐。
struct GitHubReadme {
    let lines: [String]
    let plain: String
    /// 说明书里能当封面的第一张图；没有是 nil
    let cover: String?

    /// image：一张图的地址 → md 里写的路径。读不懂的抛 XHTML.Unreadable
    init(_ xhtml: String, of link: GitHubLink, image: @escaping (String) -> String) throws {
        guard !xhtml.allSatisfy(\.isWhitespace) else {
            lines = []
            plain = ""
            cover = nil
            return
        }
        let root = try XHTML.root(xhtml)
        var tidy = Tidy(link: link)
        tidy.clean(root)
        // 上面还有「## 说明书」一行，里面的小标题都再低一级
        let result = HTMLToMarkdown.convert(root, deeper: 2, image: image)
        lines = result.lines
        plain = result.plain
        cover = tidy.cover
    }

    private struct Tidy {
        let link: GitHubLink
        private(set) var cover: String?
        /// 显示出来不到这么大的是图标（像素）；不到 smallCover 的不当封面
        private static let tiny = 33
        private static let smallCover = 100
        private static let dropped: Set<String> = ["svg", "clipboard-copy", "button"]

        mutating func clean(_ element: XMLElement) {
            for child in element.children ?? [] {
                guard let child = child as? XMLElement else { continue }
                let name = child.localName ?? child.name ?? ""
                if Self.dropped.contains(name) || (name == "a" && Self.words(child, "class").contains("anchor")) {
                    child.detach()
                    continue
                }
                switch name {
                case "img": picture(child)
                case "video": video(child, in: element)
                case "input": check(child, in: element)
                default:
                    if name == "a" { address(child) }
                    clean(child)
                }
            }
        }

        /// 链接补成完整网址；页内跳转、认不出的去掉地址，只留字
        private func address(_ element: XMLElement) {
            guard let href = element.attribute(forName: "href")?.stringValue else { return }
            guard let full = href.hasPrefix("mailto:") ? href : absolute(href) else { return element.removeAttribute(forName: "href") }
            Self.set(element, "href", full)
        }

        private mutating func picture(_ image: XMLElement) {
            let shown = image.attribute(forName: "src")?.stringValue ?? ""
            let original = image.attribute(forName: "data-canonical-src")?.stringValue ?? shown
            let sizes = ["width", "height"].compactMap { Self.pixels(image.attribute(forName: $0)?.stringValue) }
            guard let url = absolute(original), !GitHubPictures.isBadge(url), !sizes.contains(where: { $0 < Self.tiny }) else { return image.detach() }
            Self.set(image, "src", url)
            if cover == nil, GitHubPictures.fitsCover(url), !sizes.contains(where: { $0 < Self.smallCover }) { cover = url }
        }

        private func video(_ video: XMLElement, in parent: XMLElement) {
            let source = video.attribute(forName: "src")?.stringValue ?? video.elements(forName: "source").first?.attribute(forName: "src")?.stringValue
            let at = video.index
            video.detach()
            guard let url = source.flatMap(absolute) else { return }
            let line = XMLElement(name: "p"), link = XMLElement(name: "a", stringValue: "视频")
            Self.set(link, "href", url)
            line.addChild(link)
            parent.insertChild(line, at: at)
        }

        private func check(_ box: XMLElement, in parent: XMLElement) {
            let at = box.index, done = box.attribute(forName: "checked") != nil, isCheck = box.attribute(forName: "type")?.stringValue == "checkbox"
            box.detach()
            guard isCheck, let mark = XMLNode.text(withStringValue: done ? "☑ " : "☐ ") as? XMLNode else { return }
            parent.insertChild(mark, at: at)
        }

        /// GitHub 已经把仓库里的相对地址写成从网站根算起的；页内跳转（#…）、不是网上的是 nil
        private func absolute(_ address: String) -> String? {
            let address = address.trimmingCharacters(in: .whitespaces)
            guard !address.isEmpty, !address.hasPrefix("#"), let base = URL(string: link.url + "/blob/HEAD/"),
                  let url = URL(string: address, relativeTo: base)?.absoluteString, XHTML.isWeb(url) else { return nil }
            return url
        }

        private static func set(_ element: XMLElement, _ name: String, _ value: String) {
            if let had = element.attribute(forName: name) {
                had.stringValue = value
            } else if let made = XMLNode.attribute(withName: name, stringValue: value) as? XMLNode {
                element.addAttribute(made)
            }
        }

        private static func words(_ element: XMLElement, _ name: String) -> [Substring] {
            (element.attribute(forName: name)?.stringValue ?? "").split(separator: " ")
        }

        /// 写明的宽高；写成百分比的多是居中的大图，不算
        private static func pixels(_ text: String?) -> Int? {
            guard let text, !text.hasSuffix("%") else { return nil }
            return Int(text.prefix { $0.isNumber })
        }
    }
}

/// 说明书里哪些图不是内容、哪些不能当封面（规矩照 HiGitHub 的 readme-images.ts）
enum GitHubPictures {
    /// 只用来显示徽章、计数、图表的网站
    private static let badgeHosts: Set<String> = [
        "img.shields.io", "shields.io", "badgen.net", "badge.fury.io", "travis-ci.org", "travis-ci.com", "circleci.com", "codecov.io", "coveralls.io",
        "api.star-history.com", "starchart.cc", "app.fossa.com", "snyk.io", "sonarcloud.io", "komarev.com", "hits.seeyoufarm.com",
        "visitor-badge.laobi.icu", "api.netlify.com", "deepwiki.com", "licensebuttons.net", "readme-typing-svg.demolab.com",
        "readme-typing-svg.herokuapp.com", "github-readme-stats.vercel.app", "contrib.rocks", "opencollective.com", "trendshift.io",
        "api.producthunt.com",
    ]

    /// 徽章、贡献者头像墙：正文里也不放
    static func isBadge(_ address: String) -> Bool {
        guard let url = URL(string: address), let host = url.host()?.lowercased() else { return true }
        let path = url.path().lowercased()
        return badgeHosts.contains(host) || host.contains("star-history")
            || path.contains(/\/badges?(\/|\.|$)/) || path.contains(/[\/_-]badge\.(svg|png)$/)
    }

    /// 能不能当封面：矢量图多是图标、图表，名字里写着赞助、二维码、打赏的不是项目本身，都不当（正文里照放）。
    /// 仓库里的图不看作者和项目名那两段：名字带「wechat」的项目，它自己的截图照样能当
    static func fitsCover(_ address: String) -> Bool {
        guard let url = URL(string: address), let host = url.host()?.lowercased() else { return false }
        var parts = url.path().lowercased().split(separator: "/")
        if host == "github.com" || host == "raw.githubusercontent.com" { parts = Array(parts.dropFirst(2)) }
        let path = "/" + parts.joined(separator: "/")
        return !path.hasSuffix(".svg")
            && !path.contains(/[\/_.-](sponsors?|partners?|backers?|donate|donation|contributors?|qrcode|qr|wechat|weixin|wx|alipay|reward)([\/_.-]|$)/)
    }
}
