import Foundation
@testable import Agent

/// 假 GitHub 里看星标的那一半（GitHub这条线第 07 张）：接口（api.github.com）和公开的星标网页。网页照真的样子写：标题里是项目地址，图标「star」后面跟星数，
/// 一页三十个，下一页给一串记号。人、项目、钥匙全是编的。
final class FakeGitHubStars: @unchecked Sendable {
    struct Star {
        let owner: String
        let name: String
        let id: Int
        /// 比 TestAgent.now 早几秒点的
        let ago: Double
        var count = 1234
        var hidden = false
    }

    private let lock = NSLock()
    private var people: [String: [Star]] = [:]
    private var closed: Set<String> = []
    private var owners: [String: String] = [:]
    private var used: Double?
    private var broken = false
    private var asks: [String] = []

    /// 问过哪些，照先后：「接口 1」「网页」「网页 30」「钥匙 1」「谁的钥匙」「有没有这个人」「星数 501」
    var asked: [String] { lock.withLock { asks } }
    /// 接口的次数用完了，过多少秒清零；nil 是够用
    var usedUp: Double? {
        get { lock.withLock { used } }
        set { lock.withLock { used = newValue } }
    }
    /// 星标网页改版了，读不出来
    var pageBroken: Bool {
        get { lock.withLock { broken } }
        set { lock.withLock { broken = newValue } }
    }

    /// 这个人点过的星，最近点的在前
    func set(_ user: String, _ stars: [Star]) { lock.withLock { people[user] = stars.sorted { $0.ago < $1.ago } } }
    func add(_ user: String, _ star: Star) { set(user, lock.withLock { people[user] ?? [] } + [star]) }
    func remove(_ user: String, _ name: String) { set(user, lock.withLock { (people[user] ?? []).filter { $0.name != name } }) }
    /// 主页设成了私密
    func close(_ user: String, _ on: Bool = true) { _ = lock.withLock { on ? closed.insert(user).inserted : closed.remove(user) != nil } }
    /// 一把钥匙是谁的；nil 是作废了
    func key(_ key: String, of user: String?) { lock.withLock { owners[key] = user } }

    /// 不是看星标的回 nil
    func answer(_ request: Request) -> Response? {
        lock.withLock {
            let parts = request.path.split(separator: "/").map(String.init)
            if parts.count == 1, request.query["tab"] == "stars" { return page(parts[0], after: Int(request.query["after"] ?? "") ?? 0) }
            guard ["user", "users", "repositories"].contains(parts.first ?? "") else { return nil }
            let key = request.head.headers["authorization"].map { String($0.dropFirst("Bearer ".count)) }
            if key == nil, let used {
                asks.append("接口用完")
                let reset = Int(Date().timeIntervalSince1970 + used.rounded(.up))
                return Response(status: 403, headers: [("x-ratelimit-remaining", "0"), ("x-ratelimit-reset", String(reset))])
            }
            if let key, owners[key] == nil { return Response(status: 401) }
            let owner = key.flatMap { owners[$0] }
            switch (parts[0], parts.count) {
            case ("user", 1):
                asks.append("谁的钥匙")
                return json(["login": owner ?? ""])
            case ("user", 2): return list(owner ?? "", request, "钥匙")
            case ("users", 2):
                asks.append("有没有这个人")
                return people[parts[1]] == nil ? Response(status: 404) : json(["login": parts[1]])
            case ("users", 3): return list(parts[1], request, "接口")
            default:
                asks.append("星数 \(parts[1])")
                guard let star = people.values.joined().first(where: { String($0.id) == parts[1] }) else { return Response(status: 404) }
                return json(["id": star.id, "stargazers_count": star.count])
            }
        }
    }

    private func list(_ user: String, _ request: Request, _ door: String) -> Response {
        let number = Int(request.query["page"] ?? "") ?? 1, size = Int(request.query["per_page"] ?? "") ?? 30
        asks.append("\(door) \(number)")
        guard let stars = people[user], door == "钥匙" || !closed.contains(user) else { return Response(status: 404) }
        let rows = stars.dropFirst((number - 1) * size).prefix(size).map { star in
            ["starred_at": (TestAgent.now - star.ago).formatted(Date.ISO8601FormatStyle()),
             "repo": ["id": star.id, "full_name": "\(star.owner)/\(star.name)", "private": star.hidden, "stargazers_count": star.count]] as [String: Any]
        }
        let more = stars.count > number * size
        return json(Array(rows), headers: more ? [("Link", "<https://api.github.com/x?page=\(number + 1)>; rel=\"next\"")] : [])
    }

    private func page(_ user: String, after: Int) -> Response {
        asks.append(after == 0 ? "网页" : "网页 \(after)")
        guard let stars = people[user] else { return Response(status: 404) }
        if broken || closed.contains(user) { return html("<main><h1>\(user)</h1></main>") }
        let blocks = stars.dropFirst(after).prefix(30).map { star in
            """
            <div class="col-12 d-block width-full tmp-py-4 border-bottom"><div class="d-inline-block mb-1"><h3>
              <a href="/\(star.owner)/\(star.name)">
                <span class="text-normal">\(star.owner) / </span>\(star.name)
              </a></h3></div><div class="f6"><span class="tmp-mr-3">
              <svg aria-label="star" role="img" class="octicon octicon-star"><path d="M8 .25a.75.75 0 0 1 .673.418Z"></path></svg>
              \(star.count.formatted(.number.locale(Locale(identifier: "en_US"))))
            </span><a href="/\(star.owner)/\(star.name)/forks"><svg aria-label="fork"></svg> 278</a></div></div>
            """
        }
        func turn(_ name: String, _ to: Int, _ word: String) -> String {
            "<a rel=\"nofollow\" class=\"btn BtnGroup-item\" href=\"https://github.com/\(user)?\(name)=\(to)&amp;tab=stars\">\(word)</a>"
        }
        let turns = (after > 0 ? turn("before", after, "Previous") : "") + (stars.count > after + 30 ? turn("after", after + 30, "Next") : "")
        return html("<turbo-frame id=\"user-starred-repos\"><h2>Stars</h2>\(blocks.joined())\(turns)</turbo-frame>")
    }

    private func json(_ value: Any, headers: [(String, String)] = []) -> Response {
        Response(status: 200, headers: headers + [("Content-Type", "application/json")], body: try! JSONSerialization.data(withJSONObject: value))
    }

    private func html(_ body: String) -> Response {
        Response(status: 200, headers: [("Content-Type", "text/html; charset=utf-8")], body: Data("<!DOCTYPE html><html><body>\(body)</body></html>".utf8))
    }
}

extension PublicPages.Endpoints {
    /// 本机一个没人听的端口：检查里不接假网站（FakeGitHubSite、FakeBiliPages）的，GitHub、哔哩哔哩一律连不上
    static let nobody = PublicPages.Endpoints(ask: { _ in URL(string: "http://127.0.0.1:9")! })
}
