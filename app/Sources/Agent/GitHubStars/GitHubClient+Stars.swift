import Foundation

/// 去 GitHub 看一个人点了哪些星（GitHub这条线第 07 张，docs/adr/0023）。两扇门，都不登录：
/// - 接口：带着点星的时间、项目编号，一次一百个；不带钥匙每小时只有 60 次，按网络出口算，和别人共用。
/// - 公开的星标网页：不占次数，一页三十个，没有点星时间和编号。接口次数用完时换它。
/// 填了只读钥匙的（主页设成私密的人要填）问「我点了哪些」，每小时 5000 次。钥匙只交给 api.github.com。
extension GitHubClient {
    /// 从哪扇门、看第几页；网页的下一页是 GitHub 给的一串记号
    enum Door: Equatable, Sendable {
        case api(Int)
        case web(String?)
    }

    struct Star: Equatable, Sendable {
        let link: GitHubLink
        /// GitHub 的项目编号、点星的时间，网页上没有
        var id: String?
        var at: Date?
        /// 现在多少颗星
        var count: Int?
    }

    struct StarPage: Equatable, Sendable {
        /// 最近点的在前
        var stars: [Star]
        var next: Door?
    }

    enum StarTrouble: Error, Equatable {
        case noUser
        /// 有这个人，星标看不到
        case hidden
        case badKey
        case other(Trouble)
    }

    static let api = "https://api.github.com"
    static let perPage = 100

    func stars(of user: String, _ door: Door, key: String? = nil) async throws(StarTrouble) -> StarPage {
        switch door {
        case .api(let number): try await listed(user, number, key: key)
        case .web(let after): try await onPage(user, after: after)
        }
    }

    /// 这把钥匙是谁的
    func owner(of key: String) async throws(StarTrouble) -> String {
        let (data, reply) = try await ask("\(Self.api)/user", key: key)
        guard reply.statusCode == 200, let login = (try? JSONValue.parse(data))?["login"].string else { throw Self.refusal(reply, data, key: key) }
        return login
    }

    /// 一个项目现在多少颗星，照编号问（改过名也问得到）；项目没了是 nil
    func starCount(of id: String, key: String?) async throws(Trouble) -> Int? {
        let (data, reply) = try await get("\(Self.api)/repositories/\(id)", accept: "application/vnd.github+json", key: key)
        switch reply.statusCode {
        case 200: return (try? JSONValue.parse(data))?["stargazers_count"].int.flatMap { Int(exactly: $0) }
        case 404, 410, 451: return nil
        default: throw Self.trouble(reply, data)
        }
    }

    private func listed(_ user: String, _ number: Int, key: String?) async throws(StarTrouble) -> StarPage {
        let whose = key == nil ? "users/\(user)/starred" : "user/starred"
        let (data, reply) = try await ask("\(Self.api)/\(whose)?per_page=\(Self.perPage)&page=\(number)", key: key)
        switch reply.statusCode {
        case 200:
            guard let rows = (try? JSONValue.parse(data))?.array else { throw .other(.unreadable) }
            // 一个都没有：真没点过，还是主页不让看，网页上才看得出来
            if rows.isEmpty, number == 1, key == nil { return try await openly(user) }
            let more = reply.value(forHTTPHeaderField: "Link")?.contains("rel=\"next\"") == true
            return StarPage(stars: rows.compactMap(Self.star), next: more ? .api(number + 1) : nil)
        case 404: throw try await exists(user) ? .hidden : .noUser
        default: throw Self.refusal(reply, data, key: key)
        }
    }

    private static func star(_ row: JSONValue) -> Star? {
        let repo = row["repo"]
        // 私密的项目不登录打不开主页，收不了
        guard repo["private"] != .bool(true), let name = repo["full_name"].string, let link = GitHubLink("https://github.com/" + name) else { return nil }
        return Star(link: link, id: repo["id"].int.map(String.init), at: row["starred_at"].string.flatMap { try? Date.ISO8601FormatStyle().parse($0) },
                    count: repo["stargazers_count"].int.flatMap { Int(exactly: $0) })
    }

    private func openly(_ user: String) async throws(StarTrouble) -> StarPage {
        do { return try await onPage(user, after: nil) } catch {
            // 接口答「一个都没有」，网页上又看不到星标那一块：不让看
            throw error == .other(.unreadable) ? .hidden : error
        }
    }

    private func onPage(_ user: String, after: String?) async throws(StarTrouble) -> StarPage {
        let address = "https://github.com/\(user)?tab=stars" + (after.map { "&after=\($0)" } ?? "")
        let (data, reply): (Data, HTTPURLResponse)
        do { (data, reply) = try await get(address, accept: "text/html") } catch { throw .other(error) }
        switch reply.statusCode {
        case 200:
            guard let page = GitHubStarsPage(String(decoding: data, as: UTF8.self)) else { throw .other(.unreadable) }
            return StarPage(stars: page.stars, next: page.next.map { .web($0) })
        case 404: throw .noUser
        default: throw .other(Self.trouble(reply, data))
        }
    }

    private func exists(_ user: String) async throws(StarTrouble) -> Bool {
        let (data, reply) = try await ask("\(Self.api)/users/\(user)", key: nil)
        switch reply.statusCode {
        case 200: return true
        case 404: return false
        default: throw .other(Self.trouble(reply, data))
        }
    }

    private func ask(_ address: String, key: String?) async throws(StarTrouble) -> (Data, HTTPURLResponse) {
        do { return try await get(address, accept: "application/vnd.github.star+json", key: key) } catch { throw .other(error) }
    }

    private static func refusal(_ reply: HTTPURLResponse, _ body: Data, key: String?) -> StarTrouble {
        if reply.statusCode == 401 { return .badKey }
        let trouble = trouble(reply, body)
        // 不是次数用完的 403：钥匙没有看星标的权限
        if key != nil, reply.statusCode == 403, trouble == .down { return .badKey }
        return .other(trouble)
    }
}

/// 公开的星标网页（github.com/<名字>?tab=stars）里的一页：项目的名字、现在多少颗星、下一页的记号
struct GitHubStarsPage {
    let stars: [GitHubClient.Star]
    /// 照网址里的写法，没有下一页是 nil
    let next: String?

    /// 没有星标那一块（不让看、GitHub 改了页面）是 nil；有那一块、一个都没点过是空的
    init?(_ html: String) {
        guard let start = html.range(of: "id=\"user-starred-repos\"") else { return nil }
        let list = html[start.upperBound...]
        stars = list.components(separatedBy: "<h3").dropFirst().compactMap(Self.star)
        next = list.firstMatch(of: /href="https:\/\/github\.com\/[^"?]+\?after=([^"&]+)&amp;tab=stars"/).map { String($0.output.1) }
    }

    /// 一个项目那一块：标题里是它的地址，图标「star」后面跟着星数（「1,234」）
    private static func star(_ block: String) -> GitHubClient.Star? {
        guard let path = block.firstMatch(of: /<a\s[^>]*?href="(\/[^"\/]+\/[^"\/]+)"/),
                  let link = GitHubLink("https://github.com" + path.output.1) else { return nil }
        var star = GitHubClient.Star(link: link)
        if let icon = block.range(of: "aria-label=\"star\""), let end = block.range(of: "</svg>", range: icon.upperBound..<block.endIndex) {
            let digits = block[end.upperBound...].drop(while: \.isWhitespace).prefix { $0.isNumber || $0 == "," }
            star.count = Int(digits.filter { $0 != "," })
        }
        return star
    }
}
