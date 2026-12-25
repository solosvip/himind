import Foundation

/// Instagram 的一张图、一段视频在核心库 files 表里怎么记（Instagram这条线第 02 张）。
/// Instagram 给的地址都带签名，图四天左右、视频一天多就失效，同一张图每次拿到的都不一样，不能拿它认文件；
/// 记的是「这条帖子的网页地址#这一张的编号」，视频后面多一个 .mp4（图和视频的封面编号一样）。
/// 重新抓取时编号不变：下好的不重下，视频的文字也还对得上。真要下时由资料库照原始数据换成带签名的（Library.insAddress）。
struct InsMedia: Sendable, Equatable {
    let code: String
    let key: String
    var video = false

    private static let page = "https://www.instagram.com/p/"

    var address: String { Self.page + code + "/#" + key + (video ? ".mp4" : "") }

    init(code: String, key: String, video: Bool = false) {
        self.code = code
        self.key = key
        self.video = video
    }

    /// 记的地址是 Instagram 的才认得；不是回 nil
    init?(_ address: String) {
        guard address.hasPrefix(Self.page),
              let match = address.dropFirst(Self.page.count).wholeMatch(of: /([A-Za-z0-9_\-]{5,60})\/#([A-Za-z0-9_\-]{1,120})(\.mp4)?/) else { return nil }
        self.init(code: String(match.1), key: String(match.2), video: match.3 != nil)
    }

    static let expired = "Instagram 提供的下载地址已失效，重新抓取此帖子后可再次下载"

    /// 带签名的地址过期了没有：oe 是过期时间，十六进制的秒数；没写的当还能用
    static func isExpired(_ signed: String, at now: Date) -> Bool {
        let expires = URLComponents(string: signed)?.queryItems?.first { $0.name == "oe" }?.value
        guard let seconds = expires.flatMap({ Int($0, radix: 16) }) else { return false }
        return Date(timeIntervalSince1970: Double(seconds)) <= now
    }

    /// files 表里记着的过期了没有，和 isExpired 一个意思：带签名的在 preview 里，oe 是八位十六进制（到 2106 年都是八位），照字比就是照时间比
    static func lapsed(at now: Date) -> (sql: String, values: [SQLite.Value]) {
        let from = "instr(replace(preview, '?', '&'), '&oe=')"
        let sql = "COALESCE(url LIKE '\(page)%' AND \(from) > 0 AND upper(substr(preview, \(from) + 4, 8)) <= ?, 0)"
        return (sql, [.text(String(Int(now.timeIntervalSince1970), radix: 16, uppercase: true))])
    }

    /// 两个带签名的地址是不是同一张图：签名、服务器会变，文件名不变。头像照它看换没换，不然每存一条都要把同一张头像再下一遍
    static func isSamePicture(_ a: String, _ b: String) -> Bool {
        guard let a = URL(string: a), let b = URL(string: b), a.lastPathComponent.count > 1 else { return false }
        return a.lastPathComponent == b.lastPathComponent
    }
}
