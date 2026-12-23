import Foundation

// 手机发来的 Reddit 链接（Reddit这条线第 06 张）：后台不去取帖子，只记进收件箱，等用户在 Chrome 里打开、插件存下以后按帖子编号对上划掉。
// - 帖子页：www.reddit.com/r/<版块>/comments/<编号>/…（也认 reddit.com、m.、new.、old.、np.、sh. 开头的；个人主页上发的 /user/<名字>/comments/…、
//   /u/<名字>/comments/…；连到一条评论的 …/comments/<编号>/<标题>/<评论编号>/ 也是这篇），还有只写编号的 /comments/<编号>/：
//   一律记成 www.reddit.com 上的帖子页（问号后面分享带的尾巴去掉），插件在帖子页上认得帖子。
// - 短网址 redd.it/<编号>：编号就在里面，不用问，记成帖子页。
// - App 里「分享 → 复制链接」给的 reddit.com/r/<版块>/s/<一串>：要跳一回才知道是哪篇（ShortLinks 问它跳到哪），问不到照短链接记。
struct RedditLink: ShortLinked, Equatable {
    static let platform = "Reddit"
    /// 在 Chrome 里打开的地址：帖子页，或 App 的短链接（问号后面的去掉）
    let url: String
    /// 帖子编号（不带 t3_，小写，和插件、RedditPost 认的一样）；短链接没有
    let post: String?

    var isShort: Bool { post == nil }

    private static let hosts: Set<String> = ["www.reddit.com", "reddit.com", "m.reddit.com", "new.reddit.com", "old.reddit.com", "np.reddit.com",
                                             "sh.reddit.com"]
    private static let shortHosts: Set<String> = ["redd.it", "www.redd.it"]
    private static let home = "https://www.reddit.com/"

    init?(_ text: String) {
        // App 里复制的那段话，链接后面可能紧跟着中文：网址里不会有中文，到头一个非 ASCII 的字为止（和 DouyinLink 一样）
        let link = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix { $0.isASCII })
        guard let parts = URLComponents(string: link),
              ["http", "https"].contains(parts.scheme?.lowercased() ?? ""), parts.user == nil, parts.password == nil, parts.port == nil,
              let host = parts.host?.lowercased() else { return nil }
        let path = parts.path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        if Self.shortHosts.contains(host) {
            guard path.count == 1, let id = Self.id(path[0]) else { return nil }
            (url, post) = (Self.home + "comments/\(id)/", id)
            return
        }
        guard Self.hosts.contains(host) else { return nil }
        if path.count == 4, path[0] == "r", Self.isName(path[1]), path[2] == "s", path[3].wholeMatch(of: /[A-Za-z0-9]{4,32}/) != nil {
            (url, post) = (Self.home + "r/\(path[1])/s/\(path[3])", nil)
            return
        }
        if path.count >= 4, ["r", "user", "u"].contains(path[0]), Self.isName(path[1]), path[2] == "comments", let id = Self.id(path[3]) {
            (url, post) = (Self.home + (path[0] == "r" ? "r/" : "user/") + "\(path[1])/comments/\(id)/", id)
            return
        }
        guard path.count >= 2, path[0] == "comments", let id = Self.id(path[1]) else { return nil }
        (url, post) = (Self.home + "comments/\(id)/", id)
    }

    /// 帖子编号：几个字母、数字（Reddit 用的 36 进制），记成小写
    private static func id(_ text: String) -> String? {
        text.wholeMatch(of: /[A-Za-z0-9]{3,12}/) == nil ? nil : text.lowercased()
    }

    /// 版块名、用户名：字母、数字、下划线、连字符
    private static func isName(_ text: String) -> Bool {
        text.wholeMatch(of: /[A-Za-z0-9_-]{1,40}/) != nil
    }
}
