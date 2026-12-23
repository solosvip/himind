import Foundation

/// 一个网页认哪一条（网页这条线第 02 张）：同一篇从不同地方点进来，网址后面带的尾巴不一样，存的要是同一条。
/// 认法：网站名（小写）＋路径＋问号后面的，去掉跟踪用的几样（utm_ 开头的、fbclid、spm 这些）和页内锚点；http、https 当同一个。
/// `#/`、`#!` 开头的是单页网站的地址，留着。网页自己写的「标准网址」不用：有的网站每一页都写成首页。
/// 插件那边是 浏览器插件/平台/网页/网址.js，两边照同一份样例核对（app/Tests/Samples/WebLinks.json）。
struct WebLink: Sendable, Equatable {
    /// 认同一条用的：「sspai.com/post/12345」
    let key: String
    /// 存下来、点开原文用的：带协议，尾巴去掉了
    let url: String
    /// 网站：不带 www.，带着不是默认的端口
    let host: String
    /// 网站的编号：域名里字母、数字、横线以外的换成下划线（作者编号要当头像的文件名用，不许有点）
    var siteId: String { String(host.map { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") ? $0 : "_" }) }

    /// 不是网上的地址（http、https）是 nil
    init?(_ address: String) {
        guard let parts = URLComponents(string: address.trimmingCharacters(in: .whitespacesAndNewlines), encodingInvalidCharacters: true),
              let scheme = parts.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let name = parts.encodedHost?.lowercased(), !name.isEmpty else { return nil }
        let port = parts.port.flatMap { $0 == (scheme == "https" ? 443 : 80) ? nil : ":\($0)" } ?? ""
        let path = parts.percentEncodedPath.isEmpty ? "/" : parts.percentEncodedPath
        let kept = (parts.percentEncodedQuery ?? "").split(separator: "&").filter { !Self.tracking(String($0.prefix { $0 != "=" })) }
        let query = kept.isEmpty ? "" : "?" + kept.joined(separator: "&")
        let anchor = parts.percentEncodedFragment ?? ""
        let place = anchor.hasPrefix("/") || anchor.hasPrefix("!") ? "#" + anchor : ""
        key = name + port + path + query + place
        url = scheme + "://" + key
        host = (name.hasPrefix("www.") ? String(name.dropFirst(4)) : name) + port
    }

    /// 只用来跟踪从哪点进来的几样，去掉它们打开的还是同一页
    private static let trackers: Set<String> = [
        "fbclid", "gclid", "gbraid", "wbraid", "dclid", "msclkid", "yclid", "twclid", "igshid", "igsh", "mc_cid", "mc_eid", "mkt_tok",
        "_hsenc", "_hsmi", "spm", "scm", "ref_src", "ref_url", "vd_source", "share_source", "share_medium", "share_token",
    ]

    private static func tracking(_ name: String) -> Bool {
        let name = name.lowercased()
        return name.hasPrefix("utm_") || trackers.contains(name)
    }
}
