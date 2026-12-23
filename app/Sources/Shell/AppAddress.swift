import Foundation

// 网页打包在应用里，用 himind 自己的网址前缀打开（docs/adr/0007）：himind://app/index.html#/<哪一页>
enum AppAddress {
    static let scheme = "himind"

    static func page(route: String? = nil) -> URL {
        var parts = URLComponents()
        parts.scheme = scheme
        parts.host = "app"
        parts.path = "/index.html"
        if let route { parts.fragment = "/" + route }
        return parts.url!
    }

    /// 网页进程没了、外框重开网页时用的地址（待定第 144 张）：带 ?reopened，网页照它回到原来那一页（nav 模块的 navStore），不跳回首页
    static func reopened() -> URL {
        var parts = URLComponents(url: page(), resolvingAgainstBaseURL: false)!
        parts.query = "reopened"
        return parts.url!
    }
}
