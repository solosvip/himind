import Foundation

/// 认 Instagram 的链接（Instagram这条线第 08 张）：帖子页 /p/编号、短视频 /reel/编号（整屏看的 /reels/、老的 /tv/ 是同一条），
/// 前面带着作者账号的（/账号/p/编号）、instagr.am 的一样。编号怎么算和插件的 认编号.js 对着。
/// App 有时给的是 /share/…（要跳一回才知道是哪一条，ShortLinks 问它跳到哪）。别人的主页、快拍、精选、配乐页不算。
/// 分享出来的地址里带着谁分享的（igsh）：不留。
struct InsLink: ShortLinked, Equatable {
    static let platform = "Instagram"
    /// 在 Chrome 里打开的地址
    let url: String
    /// 帖子编号；没问到是哪一条的分享链接没有
    let code: String?

    var isShort: Bool { code == nil }
    var isReel: Bool { url.hasPrefix(InsPost.host + "/reel/") }

    private static let hosts: Set<String> = ["www.instagram.com", "instagram.com", "m.instagram.com", "instagr.am", "www.instagr.am"]
    private static let kinds: Set<String> = ["p", "reel", "reels", "tv"]

    init?(_ text: String) {
        // 复制来的话里，链接后面可能紧跟着中文：到头一个非 ASCII 的字为止（和 DouyinLink 一样）
        let link = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix { $0.isASCII })
        guard let parts = URLComponents(string: link), ["http", "https"].contains(parts.scheme?.lowercased() ?? ""),
              parts.user == nil, parts.password == nil, parts.port == nil, let host = parts.host?.lowercased(), Self.hosts.contains(host) else { return nil }
        let path = parts.path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        if path.first == "share" {
            // /share/一串、/share/p/一串、/share/reel/一串
            guard path.count == 2 || (path.count == 3 && Self.kinds.contains(path[1])), Self.isCode(path[path.count - 1]) else { return nil }
            url = "\(InsPost.host)/\(path.joined(separator: "/"))/"
            code = nil
            return
        }
        guard let at = path.prefix(2).firstIndex(where: Self.kinds.contains), at + 1 < path.count, path[at + 1] != "audio",
              Self.isCode(path[at + 1]) else { return nil }
        url = "\(InsPost.host)/\(path[at] == "p" ? "p" : "reel")/\(path[at + 1])/"
        code = path[at + 1]
    }

    private static func isCode(_ text: String) -> Bool { text.wholeMatch(of: /[A-Za-z0-9_\-]{5,60}/) != nil }
}
