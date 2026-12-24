import Foundation

/// 后台自己取来的一张项目主页（GitHub这条线第 05 张）：挑出 GitHubProject 要的那几样，和插件点小圆钮时挑的一样（平台/GitHub/项目.js 的 read），
/// 存下来分不出是哪边收的。要加一样、改一样，两边一起改。
/// 页面里夹着一份数据（react-app.embeddedData），简介、话题、星数、说明书都在里面，登录凭证也在里面：只挑要的，别的一样不碰。
struct GitHubPage {
    /// GitHub 自己的项目编号
    let id: String
    /// 编号、封面这些写在页头
    private let marks: [String: String]
    /// 右边「关于」那一栏
    private let about: JSONValue
    private let readme: String

    /// 不是这个项目的主页、页面改版了读不出来的是 nil
    init?(_ html: String, of link: GitHubLink) {
        let marks = Self.marks(in: html)
        guard let id = marks["octolytics-dimension-repository_id"], !id.isEmpty, id.allSatisfy({ $0.isASCII && $0.isNumber }),
              Self.same(marks["octolytics-dimension-repository_nwo"], link.fullName) else { return nil }
        let found = Self.data(in: html).first {
            Self.same("\($0["sidebarAbout"]["ownerLogin"].string ?? "")/\($0["sidebarAbout"]["repoName"].string ?? "")", link.fullName)
        }
        guard let found else { return nil }
        self.id = id
        self.marks = marks
        about = found["sidebarAbout"]
        let files = found["codeViewRepoRoute"]["overview"]["overviewFiles"].array ?? []
        readme = files.first { $0["preferredFileType"].string == "readme" }?["richText"].string ?? ""
    }

    /// 右边有没有「语言」那一块。写的是哪些要另外问（GitHubClient），主页里没有
    var hasLanguages: Bool { about["sections"]["languages"] == .bool(true) }

    func raw(language: String?) -> JSONValue {
        let repo = about["repo"]
        let topics = (about["topics"].array ?? []).map { $0["name"] }
        return .object([
            "id": .string(id),
            "owner": about["ownerLogin"],
            "owner_id": .string(repo["ownerId"].int.map(String.init) ?? marks["octolytics-dimension-user_id"] ?? ""),
            "name": about["repoName"],
            "avatar": .string(repo["ownerAvatarUrl"].string ?? ""),
            "description": .string(about["description"].string ?? ""),
            "website": .string(about["website"].string ?? ""),
            "topics": .array(topics),
            "language": .string(language ?? ""),
            "license": .string(repo["license"]["spdxId"].string ?? ""),
            "stars": about["stargazerCount"],
            "forks": about["forksCount"],
            "archived": .bool(repo["isArchived"] == .bool(true)),
            "fork": .bool(repo["isFork"] == .bool(true)),
            "cover": .string(marks["og:image"] ?? ""),
            "readme": .string(HTMLTidy.xhtml(readme)),
        ])
    }

    private static func same(_ one: String?, _ other: String) -> Bool { one?.lowercased() == other.lowercased() }

    /// 页头写的那几样：名字 → 写的什么
    private static func marks(in html: String) -> [String: String] {
        let head = html[..<(html.range(of: "</head>")?.lowerBound ?? html.endIndex)]
        var marks: [String: String] = [:]
        for tag in head.matches(of: /<meta\s[^>]*>/) {
            var parts: [String: String] = [:]
            for one in tag.output.matches(of: /([a-z]+)="([^"]*)"/) { parts[String(one.output.1)] = String(one.output.2) }
            guard let name = parts["name"] ?? parts["property"], let content = parts["content"], marks[name] == nil else { continue }
            marks[name] = plain(content)
        }
        return marks
    }

    /// 页面里夹着的几份数据。整页好几十万字，照字面找，不用正则
    private static func data(in html: String) -> [JSONValue] {
        html.components(separatedBy: "<script type=\"application/json\" data-target=\"react-app.embeddedData\">").dropFirst().compactMap { rest in
            let json = rest[..<(rest.range(of: "</script>")?.lowerBound ?? rest.endIndex)]
            return (try? JSONValue.parse(Data(json.utf8)))?["payload"]
        }
    }

    private static func plain(_ text: String) -> String {
        text.replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&#39;", with: "'").replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">").replacingOccurrences(of: "&amp;", with: "&").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
