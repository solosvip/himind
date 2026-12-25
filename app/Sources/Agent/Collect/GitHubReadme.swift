import Foundation

/// 一个项目的说明书（GitHub这条线第 02 张）：GitHub 排好的那一段（`article.markdown-body`）先理一遍，再转成标准 Markdown（HTMLToMarkdown）。
/// 不用仓库里的原文：里面夹的网页代码会原样露出来，有的说明书根本不是 Markdown。
/// 理的几样：
/// - 小标题旁边的链接记号、复制按钮、图标去掉；指到仓库里别处的链接补成完整网址。
/// - 页内跳转：内容.md 里只留字；窗口里的说明书（jumps，第 04 张）留着「#某一节」，点了跳过去。指到没有的那一节的只留字。
/// - 外站的图 GitHub 换成了自己的中转地址，换回原地址（`data-canonical-src`）；作者直接传到 GitHub 的图和视频，页面上的地址五分钟就过期，
///   换成长久有效的那一个。徽章、贡献者头像墙、小图标不要。
/// - GitHub 给每张图外面包一条指到图自己的链接，去掉；作者自己写的（点图去官网）留着。
/// - 视频只留一条链接；清单前面的勾写成 ☑、☐。
struct GitHubReadme {
    let lines: [String]
    let plain: String
    /// 说明书里能当封面的第一张图；没有是 nil
    let cover: String?

    /// image：一张图的地址 → md 里写的路径。deeper：小标题往下降几级（内容.md 里上面还有「## 说明书」一行，降两级）。读不懂的抛 XHTML.Unreadable
    init(_ xhtml: String, of link: GitHubLink, deeper: Int = 2, jumps: Bool = false, image: @escaping (String) -> String) throws {
        guard !xhtml.allSatisfy(\.isWhitespace) else {
            lines = []
            plain = ""
            cover = nil
            return
        }
        let root = try XHTML.root(xhtml)
        var tidy = Tidy(link: link, sections: jumps ? Tidy.sections(of: root) : [])
        tidy.clean(root)
        let result = HTMLToMarkdown.convert(root, deeper: deeper, jumps: jumps, image: image)
        lines = result.lines
        plain = result.plain
        cover = tidy.cover
    }

    private struct Tidy {
        let link: GitHubLink
        /// 能跳过去的那几节；空的就一处也不跳
        let sections: Set<String>
        private(set) var cover: String?
        /// 显示出来不到这么大的是图标（像素）；不到 smallCover 的不当封面
        private static let tiny = 33
        private static let smallCover = 100
        private static let dropped: Set<String> = ["svg", "clipboard-copy", "button"]

        mutating func clean(_ element: XMLElement) {
            for child in element.children ?? [] {
                guard let child = child as? XMLElement else { continue }
                let name = child.localName ?? child.name ?? ""
                if Self.dropped.contains(name) || Self.isMark(child) {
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

        /// 说明书里有哪几节：GitHub 在每个小标题旁边放一个链接记号，指到这一节自己
        static func sections(of element: XMLElement) -> Set<String> {
            var found: Set<String> = []
            for child in element.children ?? [] {
                guard let child = child as? XMLElement else { continue }
                if isMark(child) {
                    if let section = jump(child.attribute(forName: "href")?.stringValue ?? "") { found.insert(section) }
                } else {
                    found.formUnion(sections(of: child))
                }
            }
            return found
        }

        /// 小标题旁边的链接记号
        private static func isMark(_ element: XMLElement) -> Bool {
            (element.localName ?? element.name) == "a" && words(element, "class").contains("anchor")
        }

        /// 「#某一节」指的是哪一节；不是页内跳转的是 nil
        private static func jump(_ href: String) -> String? {
            guard href.hasPrefix("#"), href.count > 1 else { return nil }
            let name = String(href.dropFirst())
            return name.removingPercentEncoding ?? name
        }

        /// 链接补成完整网址；页内跳转照 sections 留着、认不出的去掉地址，只留字
        private func address(_ element: XMLElement) {
            guard let href = element.attribute(forName: "href")?.stringValue else { return }
            let pictures = Self.pictures(in: element)
            if !pictures.isEmpty, pictures.contains(Self.file(href)) { return Self.set(element, "href", "") }
            // 有的说明书把自己的小节写成了完整网址
            let own = href.hasPrefix(link.url + "#") ? String(href.dropFirst(link.url.count)) : href
            if let section = Self.jump(own), sections.contains(section) { return Self.set(element, "href", "#" + section) }
            // 认不出的写成空的，不去掉这一项：Linux 上的系统工具去不掉，指到没有的那一节的会留下来
            Self.set(element, "href", href.hasPrefix("mailto:") ? href : absolute(href) ?? "")
        }

        /// 里面的图原来写的地址
        private static func pictures(in element: XMLElement) -> Set<String> {
            var found: Set<String> = []
            for case let child as XMLElement in element.children ?? [] {
                if (child.localName ?? child.name) == "img" {
                    found.formUnion(["src", "data-canonical-src"].compactMap { child.attribute(forName: $0)?.stringValue }.map(file))
                } else {
                    found.formUnion(pictures(in: child))
                }
            }
            return found
        }

        /// 仓库里的一个文件：看它的那一页（blob）换成文件本身（raw）
        private static func file(_ address: String) -> String {
            address.replacing(/^((?:https:\/\/github\.com)?\/[^\/]+\/[^\/]+)\/(?:blob|raw)\//, maxReplacements: 1) { $0.output.1 + "/raw/" }
        }

        private mutating func picture(_ image: XMLElement) {
            let shown = image.attribute(forName: "src")?.stringValue ?? ""
            let original = image.attribute(forName: "data-canonical-src")?.stringValue ?? shown
            let sizes = ["width", "height"].compactMap { Self.pixels(image.attribute(forName: $0)?.stringValue) }
            guard let url = absolute(original).map(Self.file), !GitHubPictures.isBadge(url), !sizes.contains(where: { $0 < Self.tiny }) else {
                return image.detach()
            }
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
            return GitHubPictures.lasting(url)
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

    /// 作者直接传到 GitHub 的图和视频：页面上的地址带着五分钟就过期的口令，换成长久有效的那一个（编号就在原来的文件名里）；别的照旧
    static func lasting(_ address: String) -> String {
        let host = "https://private-user-images.githubusercontent.com/"
        guard address.hasPrefix(host),
              let found = address.dropFirst(host.count).prefixMatch(of: /\d+\/\d+-([0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12})\./) else { return address }
        return "https://github.com/user-attachments/assets/" + found.output.1
    }

    /// 徽章、贡献者头像墙：正文里也不放
    static func isBadge(_ address: String) -> Bool {
        guard let url = URL(string: address), let host = url.host()?.lowercased() else { return true }
        let path = url.path().lowercased()
        return badgeHosts.contains(host) || host.contains("star-history")
            || path.contains(/\/badges?(\/|\.|$)/) || path.contains(/[\/_-]badge\.(svg|png)$/)
    }

    /// 按画面搜得着的：矢量图读不了画面，头像、赞助、二维码搜出来没有用
    static func isScene(_ address: String) -> Bool { fitsCover(address) && URL(string: address)?.host() != "avatars.githubusercontent.com" }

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
