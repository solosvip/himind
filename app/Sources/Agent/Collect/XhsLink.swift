import Foundation

// 手机发来的小红书笔记链接（小红书这条线第 05 张）：后台不去取笔记，只记进收件箱，等用户在 Chrome 里打开、插件存下以后对上划掉。
// - 长链接 www.xiaohongshu.com/explore/<笔记编号>、/discovery/item/<笔记编号>（网页上分享、短链接跳过去的）、
//   /user/profile/<作者编号>/<笔记编号>（作者主页里点开的）：拿得到笔记编号，按编号对；插件在这几种地址上都认得笔记（笔记数据.js）。
//   地址里的分享凭证（xsec_token、xsec_source）留着：没有它，电脑上打开别人的笔记常说「暂时无法浏览」。存下的条目带的是插件交来的
//   这一篇自己的凭证（XhsNote.url），不是这里记的。
// - 短链接 xhslink.com/<一串>（App 里「复制链接」给的，常夹在一段话里）：要跳一回才知道是哪篇（ShortLinks 问它跳到哪）。
struct XhsLink: ShortLinked, Equatable {
    static let platform = "小红书"
    /// 在 Chrome 里打开的地址：长链接是 https、原来的路径、只留分享凭证那两项；短链接是 https 的原样，去掉问号后面的
    let url: String
    /// 笔记编号（和插件、XhsNote 认的一样，24 位十六进制）；短链接没有
    let note: String?

    var isShort: Bool { note == nil }

    private static let hosts: Set<String> = ["www.xiaohongshu.com", "xiaohongshu.com"]
    private static let shortHosts: Set<String> = ["xhslink.com", "www.xhslink.com"]
    private static let kept = ["xsec_token", "xsec_source"]
    private static let plain = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_.")

    init?(_ text: String) {
        // App 里复制的那段话，链接后面紧跟着中文（「…/a/AbC，复制本条信息…」）：网址里不会有中文，到头一个非 ASCII 的字为止
        let link = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix { $0.isASCII })
        guard let parts = URLComponents(string: link),
              ["http", "https"].contains(parts.scheme?.lowercased() ?? ""), parts.user == nil, parts.password == nil, parts.port == nil,
              let host = parts.host?.lowercased() else { return nil }
        let path = parts.path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        if Self.shortHosts.contains(host) {
            guard (1...3).contains(path.count), path.allSatisfy({ $0.wholeMatch(of: /[A-Za-z0-9_-]{1,40}/) != nil }) else { return nil }
            url = "https://xhslink.com/" + path.joined(separator: "/")
            note = nil
            return
        }
        guard Self.hosts.contains(host), let id = path.last, id.wholeMatch(of: /[0-9a-f]{24}/) != nil, Self.isNotePlace(path.dropLast()) else {
            return nil
        }
        let items = (parts.queryItems ?? []).filter { Self.kept.contains($0.name) && $0.value?.isEmpty == false }
        // 同一项只留头一个；凭证里的 + / = 写回网址要转义（+ 不转会被当成空格），和公众号的 WechatLink 一样
        let query = Self.kept.compactMap { name in items.first { $0.name == name } }.compactMap { item -> String? in
            guard let value = item.value, value.count <= 200, let escaped = value.addingPercentEncoding(withAllowedCharacters: Self.plain) else {
                return nil
            }
            return "\(item.name)=\(escaped)"
        }
        url = "https://www.xiaohongshu.com/" + path.joined(separator: "/") + (query.isEmpty ? "" : "?" + query.joined(separator: "&"))
        note = id
    }

    /// 笔记编号前面那几段：发现页、老的分享地址、作者主页
    private static func isNotePlace(_ head: ArraySlice<String>) -> Bool {
        if head == ["explore"] || head == ["discovery", "item"] { return true }
        return head.count == 3 && head.prefix(2) == ["user", "profile"] && head.last?.wholeMatch(of: /[0-9a-f]{24}/) != nil
    }
}
