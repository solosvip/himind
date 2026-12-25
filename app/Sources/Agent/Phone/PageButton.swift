import Foundation

// 手机发来的普通网址，回电脑打开后有没有地方点保存（网页这条线第 05 张）：插件不放小圆钮的网站
// （浏览器插件/manifest.json 里普通网页那一段的 exclude_matches，测试对着两边）和本机、局域网地址没有。
// 这些记进收件箱永远划不掉，所以照旧算「别的」，只悄悄记着；短链接跳转时也不许问到本机、局域网里去。
enum PageButton {
    /// 和 manifest 里排除的一一对应，去掉开头的 https:// 和末尾的 *：斜杠后面空着是整个网站，写了字的只是它的这一类页
    /// （哔哩哔哩的视频、番剧、课程、直播、专栏、动态页不放，首页、收藏夹这些页照放）
    static let excluded: Set<String> = [
        "x.com/", "twitter.com/", "mp.weixin.qq.com/", "www.xiaohongshu.com/", "www.douyin.com/", "www.youtube.com/", "www.reddit.com/",
        "www.instagram.com/",
        "www.bilibili.com/video/", "www.bilibili.com/bangumi/", "www.bilibili.com/cheese/", "live.bilibili.com/",
        "www.bilibili.com/opus/", "www.bilibili.com/read/cv",
        "localhost/", "127.0.0.1/", "[::1]/",
    ]

    /// 这个网址打开以后有没有小圆钮
    static func shows(on url: String) -> Bool {
        guard let parts = URLComponents(string: url, encodingInvalidCharacters: true), let host = parts.host?.lowercased(),
              !isLocal(host) else { return false }
        let path = parts.path.isEmpty ? "/" : parts.path
        return !excluded.contains { one in
            let slash = one.firstIndex(of: "/") ?? one.endIndex
            return bare(String(one[..<slash])) == bare(host) && path.hasPrefix(one[slash...])
        }
    }

    /// 本机、局域网里的地址：localhost、没有点的单个名字、.local 这类后缀、内网段的 IPv4 和 IPv6
    static func isLocal(_ name: String) -> Bool {
        let name = name.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "[]."))
        if name.contains(":") { return isLocal6(name) }
        if ["localhost", "local", "lan", "home.arpa", "internal"].contains(where: { name == $0 || name.hasSuffix("." + $0) }) { return true }
        var address = in_addr()
        guard inet_aton(name, &address) != 0 else { return !name.contains(".") }
        return isLocal(ipv4: UInt32(bigEndian: address.s_addr))
    }

    /// 同一个网站的几种开头当成一个：youtube.com、m.youtube.com 打开都会跳到 www.youtube.com
    private static func bare(_ host: String) -> String {
        var host = host.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        for prefix in ["www.", "m.", "mobile."] where host.hasPrefix(prefix) { host.removeFirst(prefix.count) }
        return host
    }

    private static func isLocal(ipv4 ip: UInt32) -> Bool {
        let ranges: [(UInt32, Int)] = [
            (0x0000_0000, 8), (0x0A00_0000, 8), (0x6440_0000, 10), (0x7F00_0000, 8), (0xA9FE_0000, 16), (0xAC10_0000, 12),
            (0xC0A8_0000, 16), (0xC612_0000, 15), (0xE000_0000, 3),
        ]
        return ranges.contains { ip >> (32 - $0.1) == $0.0 >> (32 - $0.1) }
    }

    private static func isLocal6(_ name: String) -> Bool {
        var address = in6_addr()
        guard inet_pton(AF_INET6, String(name.prefix { $0 != "%" }), &address) == 1 else { return true }
        let bytes = withUnsafeBytes(of: &address) { Array($0) }
        if bytes.prefix(15).allSatisfy({ $0 == 0 }) && bytes[15] <= 1 { return true }  // :: 和 ::1
        if bytes.prefix(10).allSatisfy({ $0 == 0 }) && bytes[10] == 0xFF && bytes[11] == 0xFF {  // ::ffff: 带着 IPv4
            return isLocal(ipv4: bytes[12...].reduce(0) { $0 << 8 | UInt32($1) })
        }
        return bytes[0] & 0xFE == 0xFC || (bytes[0] == 0xFE && bytes[1] & 0xC0 == 0x80) || bytes[0] == 0xFF
    }
}
