import Foundation

/// 会动的网页在窗口里的地址（网页这条线第 09 张）：himind-live://<原来的网站>.i<收藏编号>/<原来的路径>。
/// 单独一个来源，和窗口自己的网页（himind://app）、定格的原版（himind://page）都不同源：网页的程序碰不到它们。
/// 原来的路径照旧写在地址里，网页自己拼出来的地址（../、/开头的）也就对得上存下来的那一份。
/// 编号在网站后面：规定里写一条「只许 *.i<编号>」，这一条的网页就读不到别的收藏存下的网页。
public struct LiveAddress: Equatable, Sendable {
    public static let scheme = "himind-live"
    /// 后台给源代码的接口：/v1/live，交的时候后面写 ?item=，要的时候写 /<收藏编号>?at=
    public static let prefix = "/v1/live"

    public let item: Int64
    /// 网站（带端口）加路径加问号后面的，不带 http(s)://，存下来的那一份照它找
    public let place: String

    public init(item: Int64, place: String) {
        self.item = item
        self.place = place
    }

    public init?(url: URL) {
        let text = url.absoluteString.prefix { $0 != "#" }, head = Self.scheme + "://"
        guard text.hasPrefix(head) else { return nil }
        let (site, port, rest) = Self.split(String(text.dropFirst(head.count)))
        guard let mark = site.range(of: ".i", options: .backwards), mark.lowerBound > site.startIndex else { return nil }
        let number = site[mark.upperBound...]
        guard let item = Int64(number), item > 0, "\(item)" == number else { return nil }
        self.init(item: item, place: site[..<mark.lowerBound] + port + rest)
    }

    /// 原来的网址是哪一处；不是 http(s) 的是 nil
    public static func place(of address: String) -> String? {
        let bare = address.prefix { $0 != "#" }
        guard let head = ["https://", "http://"].first(where: { bare.lowercased().hasPrefix($0) }) else { return nil }
        let place = String(bare.dropFirst(head.count))
        guard let first = place.first, first != "/" else { return nil }
        return place.contains("/") ? place : place + "/"
    }

    /// 向后台要这一样：/v1/live/<收藏编号>?at=<网站和路径>
    public var requestPath: String {
        var parts = URLComponents()
        parts.path = "\(Self.prefix)/\(item)"
        parts.queryItems = [URLQueryItem(name: "at", value: place)]
        return parts.string ?? parts.path
    }

    /// 网页的程序只许用这一条收藏里的东西：连不了网，也要不到别的收藏和 himind 别的地址
    public static func policy(item: Int64) -> String {
        let own = "\(scheme)://*.i\(item) \(scheme)://*.i\(item):*"
        return "default-src \(own) data: blob: 'unsafe-inline' 'unsafe-eval'; base-uri 'self'; form-action 'none'"
    }

    /// 回给网页的头：规定只写在这里，窗口里放和试放用的是同一份。存下的脚本、字体来自好几个网站，都许这一页读
    public func headers(type: String, size: Int) -> [String: String] {
        ["Content-Type": type, "Content-Length": "\(size)", "Content-Security-Policy": Self.policy(item: item),
         "Access-Control-Allow-Origin": "*", "Cache-Control": "no-store"]
    }

    public var url: URL? {
        let (site, port, rest) = Self.split(place)
        return URL(string: "\(Self.scheme)://\(site).i\(item)\(port)\(rest)")
    }

    /// 网站、端口（带冒号，没写是空的）、后面的（从 / 开始，没写的补一个 /）
    private static func split(_ text: String) -> (site: String, port: String, rest: String) {
        let whole = text.prefix { $0 != "/" && $0 != "?" }, rest = text.dropFirst(whole.count)
        let site = whole.prefix { $0 != ":" }
        return (String(site), String(whole.dropFirst(site.count)), rest.hasPrefix("/") ? String(rest) : "/" + rest)
    }
}
