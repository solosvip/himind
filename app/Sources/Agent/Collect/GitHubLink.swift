import Foundation

/// 认 GitHub 的项目主页（GitHub这条线第 02 张）：`github.com/作者/名字` 这一层，后面带着 `?tab=…`、`#readme` 的也算。
/// 议题、讨论、某个代码文件、别人的主页、GitHub 自己的页面（设置、趋势……）不算，照旧是「网页」。规矩照 HiGitHub 的 address.ts。
struct GitHubLink: Sendable, Equatable {
    let owner: String
    let name: String

    var fullName: String { owner + "/" + name }
    var url: String { "https://github.com/" + fullName }
    /// 认同一个项目：GitHub 的名字不分大小写
    var key: String { fullName.lowercased() }

    /// GitHub 自己占着的第一段：不是人，也不是组织
    private static let reserved: Set<String> = [
        "about", "apps", "codespaces", "collections", "customer-stories", "dashboard", "enterprise", "events", "explore", "features", "gist",
        "issues", "login", "marketplace", "new", "notifications", "organizations", "orgs", "pricing", "pulls", "search", "sessions", "settings",
        "signup", "sponsors", "stars", "topics", "trending", "users",
    ]

    init?(owner: String, name: String) {
        let name = name.lowercased().hasSuffix(".git") ? String(name.dropLast(4)) : name
        guard owner.wholeMatch(of: /[A-Za-z0-9][A-Za-z0-9-]{0,38}/) != nil, !Self.reserved.contains(owner.lowercased()),
              name.wholeMatch(of: /[A-Za-z0-9_.-]{1,100}/) != nil, name != ".", name != ".." else { return nil }
        self.owner = owner
        self.name = name
    }

    /// 不是项目主页的是 nil
    init?(_ address: String) {
        guard let parts = URLComponents(string: address.trimmingCharacters(in: .whitespacesAndNewlines)),
              ["https", "http"].contains(parts.scheme?.lowercased()), ["github.com", "www.github.com"].contains(parts.host?.lowercased()) else { return nil }
        let path = parts.path.split(separator: "/").map(String.init)
        guard path.count == 2 else { return nil }
        self.init(owner: path[0], name: path[1])
    }
}
