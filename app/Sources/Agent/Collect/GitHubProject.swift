import Foundation

/// GitHub 的一个项目（GitHub这条线第 02 张）：从项目主页上挑出来的几样。插件点保存时挑（浏览器插件/平台/GitHub/项目.js），
/// 以后后台自己取的主页（第 05 张）也挑成同样的几样，再走这一份。
/// 项目主页里还夹着登录凭证（csrf、上传令牌）和看的人是谁：fields 以外的一样都不存（kept）。
struct GitHubProject: Sendable {
    /// 存进 .原始数据.json 的就这几样
    static let fields = ["id", "owner", "owner_id", "name", "avatar", "description", "website", "topics", "language", "license", "stars", "forks",
                         "archived", "fork", "cover", "readme"]

    /// GitHub 自己的项目编号：改名、转让都不变，认同一条用它
    let id: String
    let link: GitHubLink
    let ownerId: String
    let avatar: String?
    let description: String
    let website: String?
    let topics: [String]
    let language: String?
    let license: String?
    let stars: Int?
    let forks: Int?
    let archived: Bool
    /// 复刻别人的
    let fork: Bool
    /// 项目自己传的封面；GitHub 自动生成的那种不算
    let cover: String?
    /// 说明书：GitHub 排好的那一段，写成 XHTML；没有说明书的是空的
    let readme: String

    init(_ raw: JSONValue) throws(Rejection) {
        guard let id = Self.number(raw["id"]) else { throw .badRequest("GitHub 项目缺编号，请刷新页面后重试") }
        guard let link = GitHubLink(owner: raw["owner"].string ?? "", name: raw["name"].string ?? "") else {
            throw .badRequest("GitHub 项目缺作者或名字，请刷新页面后重试")
        }
        self.id = id
        self.link = link
        // 没读到作者编号的拿名字顶上：GitHub 上的名字只有字母、数字、横线，能当头像的文件名
        ownerId = Self.number(raw["owner_id"]) ?? link.owner.lowercased()
        avatar = Self.address(raw["avatar"]).map(Self.largeAvatar)
        description = Self.line(raw["description"])
        website = Self.address(raw["website"])
        topics = (raw["topics"].array ?? []).map(Self.line).filter { !$0.isEmpty }
        language = Self.known(raw["language"])
        // GitHub 认不出是哪种许可证时写 NOASSERTION、Other
        license = Self.known(raw["license"]).flatMap { ["NOASSERTION", "Other"].contains($0) ? nil : $0 }
        stars = raw["stars"].int.flatMap { Int(exactly: $0) }
        forks = raw["forks"].int.flatMap { Int(exactly: $0) }
        archived = raw["archived"] == .bool(true)
        fork = raw["fork"] == .bool(true)
        cover = Self.address(raw["cover"]).flatMap { Self.drawnByGitHub($0) ? nil : $0 }
        readme = raw["readme"].string ?? ""
    }

    /// 只留认得的几样
    static func kept(_ raw: JSONValue) -> JSONValue {
        .object(Dictionary(uniqueKeysWithValues: fields.map { ($0, raw[$0]) }).filter { $0.value != .null })
    }

    /// 没有自己传封面的项目，GitHub 拿名字和几个数现画一张：张张一个样，不当封面
    private static func drawnByGitHub(_ url: String) -> Bool { URL(string: url)?.host() == "opengraph.githubassets.com" }

    /// 页面上的头像是 60 像素的小图，列表、详情里放大了发虚：要大一点的
    private static func largeAvatar(_ url: String) -> String {
        guard var parts = URLComponents(string: url), parts.host == "avatars.githubusercontent.com" else { return url }
        parts.queryItems = (parts.queryItems ?? []).filter { $0.name != "s" } + [URLQueryItem(name: "s", value: "160")]
        return parts.string ?? url
    }

    /// 全是数字的编号；页面里有时写成数，有时写成字
    private static func number(_ value: JSONValue) -> String? {
        let text = value.string ?? value.int.map(String.init) ?? ""
        return !text.isEmpty && text.count <= 20 && text.allSatisfy { $0.isASCII && $0.isNumber } ? text : nil
    }

    private static func known(_ value: JSONValue) -> String? {
        let text = line(value)
        return text.isEmpty ? nil : text
    }

    /// 写成一行：换行、连着的空白并成一个空格
    private static func line(_ value: JSONValue) -> String {
        (value.string ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static func address(_ value: JSONValue) -> String? {
        value.string.map { $0.trimmingCharacters(in: .whitespaces) }.flatMap { XHTML.isWeb($0) ? $0 : nil }
    }
}
