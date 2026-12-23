import Foundation

/// 小红书视频笔记里的视频（小红书这条线第 06 张）：笔记的 video.media.stream 里按编码分几组（EF5 是 HEVC、EF4 是 H.264……），
/// 每组几档清晰度。2026-12-16 在真页面上核对：每档的 masterUrl 带签名、几天后过期，去掉签名取不到；backupUrls 里
/// sns-bak 那个不带签名、不带来路也取得到，存它（拿它认这个文件，也是没下时直接放的地址）。HEVC 的标签是 hvc1，Mac 上放得了。
/// 同一天晚上 sns-bak 的也带上了签名（?b=…&csig=…），去掉问号后面那串照样取得到（存视频笔记被拒过）：sns-bak 的去掉再存，
/// 别的域名带签名的仍不要（sns-video 的去掉签名是 403）。
struct XhsVideo: Sendable, Equatable {
    struct Variant: Sendable, Equatable {
        let url: String
        let width: Int
        let height: Int
        /// 页面写的大小（字节）；没写是 nil
        let bytes: Int64?
        /// 页面写的时长（毫秒）；没写是 nil
        var millis: Int64? = nil
        /// 几 p：竖着的按短边，和推文的一样
        var lines: Int { min(width, height) }
    }

    /// 各档，同一个地址只算一次
    let variants: [Variant]
    /// 时长（秒）；页面没写是 nil
    let seconds: Int?

    /// 自动下、没下时放的那档：最接近 720p（照短边比），一样近取小的（规格「媒体下载」用户故事 41）
    var preferred: Variant {
        variants.min { a, b in
            let da = abs(a.lines - 720), db = abs(b.lines - 720)
            return da != db ? da < db : (a.bytes ?? .max) < (b.bytes ?? .max)
        }!
    }

    /// 笔记的 video 那一块；一档能放的都没有是 nil
    init?(_ video: JSONValue) {
        var seen = Set<String>()
        var variants: [Variant] = []
        guard case .object(let groups) = video["media"]["stream"] else { return nil }
        for (_, group) in groups {
            for stream in group.array ?? [] {
                guard let url = Self.address(stream), let width = stream["width"].int, let height = stream["height"].int,
                      width > 0, height > 0, seen.insert(url).inserted else { continue }
                variants.append(Variant(url: url, width: Int(width), height: Int(height), bytes: stream["size"].int,
                                        millis: stream["duration"].int.flatMap { $0 > 0 ? $0 : nil }))
            }
        }
        guard !variants.isEmpty else { return nil }
        // 先后固定下来（页面上几组的先后不一定）：从小到大，一样大的按地址
        self.variants = variants.sorted { ($0.lines, $0.bytes ?? 0, $0.url) < ($1.lines, $1.bytes ?? 0, $1.url) }
        // 时长：每档写的是毫秒（116772）；没有就用整篇写的秒数（capa、media.video 的 duration，116、117）
        let whole = [video["capa"]["duration"].int, video["media"]["video"]["duration"].int].compactMap { $0 }.first { $0 > 0 }
        seconds = self.variants.lazy.compactMap(\.millis).first.map { max(1, Int((Double($0) / 1000).rounded())) } ?? whole.map(Int.init)
    }

    /// 一档的地址：备用地址里不带签名的那个（换成 https）；sns-bak 的带了签名就去掉；别的都带签名时用不了（过几天就取不到），这一档不算。
    /// 实况图会动的那一段也照它取（XhsNote，小红书这条线第 07 张）
    static func address(_ stream: JSONValue) -> String? {
        for case let url? in (stream["backupUrls"].array ?? []).map(\.string) + [stream["masterUrl"].string] {
            guard var parts = URLComponents(string: url), let host = parts.host, host.hasSuffix(".xhscdn.com"),
                  parts.path.hasPrefix("/stream/") else { continue }
            if host.hasPrefix("sns-bak-") { parts.query = nil }
            guard parts.query == nil else { continue }
            parts.scheme = "https"
            if let address = parts.string { return address }
        }
        return nil
    }
}
