import Foundation

/// 上网搜到的一条
struct WebFind: Equatable, Sendable {
    let url: String
    let title: String
    /// 结果页上写着的那一小段
    var words = ""
}

/// 替助手搜的两家（docs/adr/0032）：DuckDuckGo 在前，国内打不开它的换 360。两家对老实写明是程序的请求都照样回；百度、必应、Brave 不让程序搜，不碰。
/// 不冒充浏览器，不绕验证：不给搜了就照实说。
enum WebEngine: String, CaseIterable, Sendable {
    case duckDuckGo = "DuckDuckGo", so = "360 搜索"

    /// 等多久算打不开：第一家打不开还有下一家
    var patience: Double { self == .duckDuckGo ? 8 : 15 }

    func address(_ words: String) -> String {
        // 「+」「&」「#」也要写成 %，不然变成别的意思
        let words = words.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        return switch self {
        case .duckDuckGo: "https://html.duckduckgo.com/html/?q=\(words)"
        case .so: "https://www.so.com/s?q=\(words)"
        }
    }

    /// 结果页上的几条，照先后；广告、图片视频那几块不要
    func read(_ page: String) -> [WebFind] {
        var had: Set<String> = []
        return (self == .duckDuckGo ? Self.duck(page) : Self.so(page)).filter { one in
            URL(string: one.url, encodingInvalidCharacters: true).map(WebQuotes.isPublic) == true && !one.title.isEmpty && had.insert(one.url).inserted
        }
    }

    private static func duck(_ page: String) -> [WebFind] {
        page.components(separatedBy: #"class="result results_links"#).dropFirst().compactMap { one in
            guard !one.prefix(120).contains("result--ad"),
                  let link = one.firstMatch(of: /class="result__a"[^>]*href="([^"]+)"[^>]*>(.*?)<\/a>/.dotMatchesNewlines()) else { return nil }
            // 链接是它自己的跳转页，真地址在 uddg 里
            let to = String(link.output.1).replacingOccurrences(of: "&amp;", with: "&")
            let url = URLComponents(string: to)?.queryItems?.first { $0.name == "uddg" }?.value ?? to
            let words = one.firstMatch(of: /class="result__snippet"[^>]*>(.*?)<\/a>/.dotMatchesNewlines()).map { WebPageText.plain($0.output.1) }
            return .init(url: url, title: WebPageText.plain(link.output.2), words: words ?? "")
        }
    }

    private static func so(_ page: String) -> [WebFind] {
        page.components(separatedBy: #"<li class="res-list"#).dropFirst().compactMap { one in
            guard let head = one.firstMatch(of: /<h3[^>]*res-title[^>]*>(.*?)<\/h3>/.dotMatchesNewlines()),
                  let url = head.output.1.firstMatch(of: /data-mdurl="([^"]+)"/) else { return nil }
            let words = WebPageText.plain(one[head.range.upperBound...].components(separatedBy: "</li>")[0])
            let link = String(url.output.1).replacingOccurrences(of: "&amp;", with: "&")
            return .init(url: link, title: WebPageText.plain(head.output.1), words: String(words.prefix(200)))
        }
    }
}
