import Foundation

// 手机发来的普通网页（网页这条线第 05 张）可能是短链接、会跳转的地址：回电脑打开后插件存下的是跳到的那一页，所以收下时先问它跳到哪。
// 只看回话头里的去处，不取网页内容，最多跟几跳，哪一跳都不许问到本机和局域网里去。
extension ShortLinks {
    /// 最多跟几跳
    static let maxHops = 5

    /// 找到的普通网页逐个问跳到哪：跳到支持的网站的归进那个来源，跳到没处点保存的地方的归进「别的」（记发来的那个地址），
    /// 剩下的认哪一条照跳到的那一页。问不到、跳到登录页这类认不出是哪篇的、要跳进本机和局域网的，停在问到的上一步
    func follow(_ found: LinkText.Found) async -> LinkText.Found {
        var followed = found
        followed.web = []
        for web in found.web {
            var one = LinkText.Found()
            switch await destination(of: web.url) {
            case .page(let key): one.web = [LinkText.Web(url: web.url, key: key)]
            case .supported(let target): one = target
            case .nowhere: one.other = [web.url]
            }
            followed.add(one)
        }
        return followed
    }

    private enum Destination {
        case page(key: String)
        case supported(LinkText.Found)
        case nowhere
    }

    private func destination(of address: String) async -> Destination {
        guard var current = WebLink(address) else { return .nowhere }
        for _ in 0..<Self.maxHops {
            guard let location = await location(of: current.url), let next = WebLink(location),
                  let host = URLComponents(string: next.url, encodingInvalidCharacters: true)?.host, !PageButton.isLocal(host) else { break }
            let target = LinkText.one(location)
            if target.web.isEmpty && target.other.isEmpty { return .supported(target) }
            if Self.isWall(next, from: current) { break }
            if target.web.isEmpty { return .nowhere }
            current = next
        }
        return .page(key: current.key)
    }

    /// 回话里跳转的去处（绝对地址）；不跳、问不到是 nil。只读回话头，不取网页内容
    private func location(of address: String) async -> String? {
        guard let url = URL(string: address) else { return nil }
        var request = URLRequest(url: endpoints.ask(url), timeoutInterval: 10)
        request.setValue("text/html", forHTTPHeaderField: "Accept")
        // 照浏览器问：不带 himind 的名字，也少被当成机器人挡去验证页
        request.setValue(WechatVideos.userAgent, forHTTPHeaderField: "User-Agent")
        let session = URLSession(configuration: network)
        defer { session.invalidateAndCancel() }  // 作废例外：只读了回话头，要掐断没读完的网页；Linux 上这个会话里没有任务
        do {
            let (_, response) = try await session.bytes(for: request, delegate: StayHere())
            guard let http = response as? HTTPURLResponse, (300..<400).contains(http.statusCode),
                  let location = http.value(forHTTPHeaderField: "Location") else { return nil }
            return URL(string: location, relativeTo: url)?.absoluteString
        } catch {
            AgentLog.write("网页链接没问到跳不跳（照原地址记进收件箱）：\(address)，\(error.localizedDescription)")
            return nil
        }
    }

    /// 登录、验证、出错这类页面：跳到这里认不出原来是哪一页，几篇会认成同一篇
    private static func isWall(_ next: WebLink, from current: WebLink) -> Bool {
        guard let parts = URLComponents(string: next.url, encodingInvalidCharacters: true), let host = parts.host?.lowercased() else {
            return true
        }
        let walls: Set<String> = ["login", "signin", "sign-in", "sign_in", "signup", "register", "passport", "auth", "sso", "captcha",
                                  "verify", "verification", "challenge", "consent", "antispider", "unsupported", "denied", "forbidden",
                                  "error", "404", "403"]
        let labels = [String(host.prefix { $0 != "." })] + parts.path.lowercased().split(separator: "/").map { String($0.prefix { $0 != "." }) }
        if labels.contains(where: walls.contains) || host.hasPrefix("accounts.") { return true }
        // 同一个网站里跳回首页：多半是这一页没了、要登录
        let path = URLComponents(string: current.url, encodingInvalidCharacters: true)?.path ?? ""
        return next.host == current.host && parts.path.count <= 1 && parts.query == nil && parts.fragment == nil && path.count > 1
    }
}
