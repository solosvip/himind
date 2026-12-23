import Foundation

// 手机发来的公众号文章链接（公众号这条线第 09 张）：后台不去取它，只记进「还没存的公众号文章」名单，等用户在 Chrome 里打开、
// 插件存下以后对上划掉。地址只留认文章的几项，和插件 文章数据.js 的 articleUrl 一样：微信电脑版的地址带着登录凭据，不能存。
// 长链接 /s?__biz=…&mid=…&idx=…&sn=… 拿得到文章编号，按编号对；短链接 /s/一串字 要打开才知道是哪篇，只能按地址对。
struct WechatLink: Sendable, Equatable {
    /// 记进名单、在 Chrome 里打开的地址：https，只留 __biz、mid、idx、sn，去掉 # 后面的
    let url: String
    /// 文章编号（公众号编号_消息编号_第几篇，和 WechatArticle.key 一样）；短链接没有
    let article: String?

    init?(_ text: String) {
        guard let parts = URLComponents(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              ["http", "https"].contains(parts.scheme?.lowercased() ?? ""), parts.user == nil, parts.password == nil, parts.port == nil,
              parts.host?.lowercased() == "mp.weixin.qq.com" else { return nil }
        let path = parts.path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        if path.count == 2, path[0] == "s", path[1].wholeMatch(of: /[A-Za-z0-9_-]{8,64}/) != nil {
            url = "https://mp.weixin.qq.com/s/\(path[1])"
            article = nil
            return
        }
        let items = parts.queryItems ?? []
        let value = { (name: String) in items.first { $0.name == name }?.value ?? "" }
        let (biz, mid, idx, sn) = (value("__biz"), value("mid"), value("idx"), value("sn"))
        guard path == ["s"], biz.wholeMatch(of: /[A-Za-z0-9+\/]{2,64}={0,2}/) != nil, mid.wholeMatch(of: /\d{1,20}/) != nil,
              idx.wholeMatch(of: /\d{1,3}/) != nil, sn.wholeMatch(of: /[A-Za-z0-9]{0,64}/) != nil else { return nil }
        // 公众号编号是 Base64，里面的 + / = 写进网址要转义（+ 不转会被当成空格），和插件用的 URLSearchParams 写出来的一样
        let kept = [("__biz", biz), ("mid", mid), ("idx", idx)] + (sn.isEmpty ? [] : [("sn", sn)])
        url = "https://mp.weixin.qq.com/s?" + kept.map { "\($0.0)=\($0.1.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")" }
            .joined(separator: "&")
        article = "\(biz)_\(mid)_\(idx)"
    }
}
