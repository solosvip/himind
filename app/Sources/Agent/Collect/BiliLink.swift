import Foundation

/// 认哔哩哔哩的链接（哔哩哔哩这条线第 10 张）：视频（BV 号，老的 av 号也认，手机版、写着第几集的一样）、动态和专栏（现在是同一种页面，
/// /opus/编号；t.bilibili.com/编号 和手机版的 /dynamic/编号 是同一条）、老专栏的网址（/read/cv…，编号是另一套）。
/// App 分享出来的 b23.tv 短链接照普通网页先问跳到哪（ShortLinks.follow），跳到的再照这里认。番剧、课程、直播、别人的主页不算。
/// 分享出来的地址里带着谁分享的、哪台设备：一样都不留。
struct BiliLink: Sendable, Equatable {
    enum Kind: Sendable, Equatable {
        /// 第几集；头一集、没写的是 nil（App 分享出来的总带着 p=1）
        case video(part: Int?)
        case opus
        /// 老专栏的网址
        case column
    }

    let kind: Kind
    /// 认是不是同一条：BV 号、av 号（带着 av）、动态和专栏的编号、老专栏的 cv 号（带着 cv）
    let key: String

    /// 在 Chrome 里打开的地址
    var url: String {
        switch kind {
        case .video(let part): BiliVideo.watch(key) + (part.map { "?p=\($0)" } ?? "")
        case .opus: BiliOpus.page(key)
        case .column: BiliFields.host + "/read/" + key
        }
    }

    init?(_ address: String) {
        guard let parts = URLComponents(string: address.trimmingCharacters(in: .whitespacesAndNewlines), encodingInvalidCharacters: true),
              ["https", "http"].contains(parts.scheme?.lowercased()), let host = parts.host?.lowercased() else { return nil }
        let path = "/" + parts.path.split(separator: "/").joined(separator: "/")
        func asked(_ name: String) -> String? { parts.queryItems?.first { $0.name == name }?.value }
        if host == "t.bilibili.com" {
            guard let found = path.wholeMatch(of: /\/([0-9]{5,20})/) else { return nil }
            (kind, key) = (.opus, String(found.1))
            return
        }
        guard ["bilibili.com", "www.bilibili.com", "m.bilibili.com"].contains(host) else { return nil }
        if let found = path.wholeMatch(of: /\/video\/(BV[A-Za-z0-9]{10}|av[0-9]{1,19})/) {
            (kind, key) = (.video(part: asked("p").flatMap { Int($0) }.flatMap { $0 > 1 ? $0 : nil }), String(found.1))
        } else if let found = path.wholeMatch(of: /\/(?:opus|dynamic)\/([0-9]{5,20})/) {
            (kind, key) = (.opus, String(found.1))
        } else if let found = path.wholeMatch(of: /\/read\/(?:cv|mobile\/)([0-9]{1,19})/) {
            (kind, key) = (.column, Self.column(String(found.1)))
        } else if path == "/read/mobile", let id = asked("id"), id.wholeMatch(of: /[0-9]{1,19}/) != nil {
            (kind, key) = (.column, Self.column(id))
        } else {
            return nil
        }
    }

    static func column(_ id: String) -> String { "cv" + id }
}
