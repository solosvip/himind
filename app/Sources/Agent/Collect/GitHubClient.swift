import Foundation

/// 去 GitHub 取一个项目的公开主页（GitHub这条线第 05 张）：不登录，不带饼干，不带任何用户信息，和没登录的人在浏览器里看到的一样。
/// 只许取 github.com 上的项目主页：改名、转让跳到新地址的跟过去，跳到别的网站的不跟。
/// 看一个人点了哪些星在 GitHubClient+Stars。
/// 右边「语言」那一块主页里没有，页面打开以后才另外去要；这里照样多要一回，存下来才和点小圆钮存的一样。
struct GitHubClient: Sendable {
    enum Trouble: Error, Equatable {
        /// 删掉了、设成私密了、名字写错了：不登录看到的都是「没有这一页」
        case gone
        /// GitHub 停掉了这个项目（侵权下架这类）
        case blocked
        /// 跳去的不是项目主页
        case elsewhere
        /// 主页读不出来：空仓库，或者 GitHub 改了页面
        case unreadable
        /// 太快了；GitHub 说了过多少秒再来的带着
        case tooFast(Double?)
        /// GitHub 自己出错
        case down
        /// 连不上
        case offline
    }

    struct Endpoints: Sendable {
        /// 真正去哪问（检查换成本机的假 GitHub）
        var ask: @Sendable (URL) -> URL

        static let live = Endpoints(ask: { $0 })
    }

    /// 最多跟几跳
    static let maxHops = 3

    private let session: URLSession
    private let endpoints: Endpoints

    init(network: URLSessionConfiguration, endpoints: Endpoints = .live) {
        let configuration = network.copy() as! URLSessionConfiguration
        // 主页给的饼干不留：每回都像头一次打开
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        session = URLSession(configuration: configuration)
        self.endpoints = endpoints
    }

    /// 取一个项目：回它现在的地址，和要存的那几样（GitHubProject.fields）
    func project(_ link: GitHubLink) async throws(Trouble) -> (link: GitHubLink, raw: JSONValue) {
        var link = link
        for _ in 0...Self.maxHops {
            let (data, reply) = try await get(link.url, accept: "text/html")
            switch reply.statusCode {
            case 200:
                guard let page = GitHubPage(String(decoding: data, as: UTF8.self), of: link) else { throw .unreadable }
                return (link, page.raw(language: page.hasLanguages ? try await language(of: link) : nil))
            case 301, 302, 307, 308:
                let target = reply.value(forHTTPHeaderField: "Location").flatMap { URL(string: $0, relativeTo: URL(string: link.url)) }
                guard let next = target.flatMap({ GitHubLink($0.absoluteString) }) else { throw .elsewhere }
                link = next
            default: throw Self.trouble(reply, data)
            }
        }
        throw .elsewhere
    }

    /// 语言里排第一的。这一样没要到不耽误存；对方说太快了、连不上的照样停下，等会儿整个再来
    private func language(of link: GitHubLink) async throws(Trouble) -> String? {
        let (data, reply) = try await get(link.url + "/_sidebar", accept: "application/json")
        guard reply.statusCode == 200 else {
            if case .tooFast(let wait) = Self.trouble(reply, data) { throw .tooFast(wait) }
            AgentLog.write("GitHub 项目 \(link.fullName) 的语言没要到：\(reply.statusCode)")
            return nil
        }
        return (try? JSONValue.parse(data))?["languages"]["languages"].array?.first?["name"].string
    }

    /// key 是用户自己填的只读钥匙：只在问 api.github.com 时带（GitHubClient+Stars）
    func get(_ address: String, accept: String, key: String? = nil) async throws(Trouble) -> (Data, HTTPURLResponse) {
        guard let url = URL(string: address) else { throw .elsewhere }
        var request = URLRequest(url: endpoints.ask(url), cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue(accept, forHTTPHeaderField: "Accept")
        // 照浏览器问：不带 himind 的名字
        request.setValue(WechatVideos.userAgent, forHTTPHeaderField: "User-Agent")
        if let key, url.host() == "api.github.com" { request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization") }
        do {
            let (data, reply) = try await session.data(for: request, delegate: StayHere())
            guard let reply = reply as? HTTPURLResponse else { throw Trouble.unreadable }
            return (data, reply)
        } catch let trouble as Trouble {
            throw trouble
        } catch {
            throw .offline
        }
    }

    static func trouble(_ reply: HTTPURLResponse, _ body: Data) -> Trouble {
        let wait = RetryAfter.seconds(reply, nil, body: body) ?? usedUp(reply)
        return switch reply.statusCode {
        case 429: .tooFast(wait)
        // 有时用 403 说太快了，带着过多久再来
        case 403 where wait != nil: .tooFast(wait)
        case 404, 410: .gone
        case 451: .blocked
        default: .down
        }
    }

    /// 接口的次数用完了：过多少秒清零
    private static func usedUp(_ reply: HTTPURLResponse) -> Double? {
        guard reply.value(forHTTPHeaderField: "x-ratelimit-remaining") == "0",
              let reset = reply.value(forHTTPHeaderField: "x-ratelimit-reset").flatMap(Double.init) else { return nil }
        return max(1, reset - Date().timeIntervalSince1970)
    }
}
