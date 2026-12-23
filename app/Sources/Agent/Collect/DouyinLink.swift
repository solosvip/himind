import Foundation

// 手机发来的抖音链接（抖音这条线第 05 张）：后台不去取作品，只记进收件箱，等用户在 Chrome 里打开、插件存下以后对上划掉。
// - 长链接：作品页 www.douyin.com/video/<作品编号>（网页上分享、电脑上打开的），网页里点开浮层时地址栏那种（哪一页都行，带 modal_id=<作品编号>），
//   App 的短链接跳过去的分享页 www.iesdouyin.com/share/video/<作品编号>/：拿得到作品编号，一律记成作品页，插件在作品页上认得作品（作品数据.js）。
// - 图文作品（第 06 张）：www.douyin.com/note/<作品编号>、分享页 share/note/<作品编号>/，记成图文页（/note/）；浮层看不出是哪种，记作品页
//   （拿 /video/ 打开图文作品，抖音自己会跳到 /note/）。
// - 短链接 v.douyin.com/<一串>/（App 里「分享 → 复制链接」给的，夹在一段话里）：要跳一回才知道是哪条（ShortLinks 问它跳到哪）。
struct DouyinLink: ShortLinked, Equatable {
    static let platform = "抖音"
    /// 在 Chrome 里打开的地址：长链接是作品页（图文作品是图文页），短链接是 https 的原样（问号后面的去掉）
    let url: String
    /// 作品编号（视频、图文作品都是，和插件、DouyinAweme 认的一样，一串数字）；短链接没有
    let aweme: String?

    var isShort: Bool { aweme == nil }

    private static let hosts: Set<String> = ["www.douyin.com", "douyin.com", "www.iesdouyin.com", "iesdouyin.com", "m.douyin.com"]
    private static let shortHost = "v.douyin.com"

    init?(_ text: String) {
        // App 里复制的那段话，链接后面可能紧跟着中文：网址里不会有中文，到头一个非 ASCII 的字为止（和 XhsLink 一样）
        let link = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix { $0.isASCII })
        guard let parts = URLComponents(string: link),
              ["http", "https"].contains(parts.scheme?.lowercased() ?? ""), parts.user == nil, parts.password == nil, parts.port == nil,
              let host = parts.host?.lowercased() else { return nil }
        let path = parts.path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        if host == Self.shortHost {
            guard path.count == 1, path[0].wholeMatch(of: /[A-Za-z0-9_-]{1,40}/) != nil else { return nil }
            url = "https://v.douyin.com/\(path[0])/"
            aweme = nil
            return
        }
        let modal = parts.queryItems?.first { $0.name == "modal_id" }?.value
        guard Self.hosts.contains(host), let (kind, id) = Self.work(path, modal: modal) else { return nil }
        url = "https://www.douyin.com/\(kind)/" + id
        aweme = id
    }

    /// 作品页、图文页、App 的分享页路径里的哪种（video、note）和作品编号；都不是看点开的浮层（modal_id，记成作品页）
    private static func work(_ path: [String], modal: String?) -> (String, String)? {
        let found: (String, String?)
        if path.count == 2, ["video", "note"].contains(path[0]) {
            found = (path[0], path[1])
        } else if path.count == 3, path[0] == "share", ["video", "note"].contains(path[1]) {
            found = (path[1], path[2])
        } else {
            found = ("video", modal)
        }
        guard let id = found.1, id.wholeMatch(of: /\d{8,25}/) != nil else { return nil }
        return (found.0, id)
    }
}
