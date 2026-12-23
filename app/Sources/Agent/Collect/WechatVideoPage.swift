import Foundation

// 从公众号文章页里读出每段视频的几档（公众号这条线第 20 张）：直接取文章页（不用跑页面里的程序、不用登录）就有，
// 写在页面脚本的 video_page_infos 里：每段一个 video_id（wxv_…），mp_video_trans_info 是几档（编号、宽高、时长、大小、地址）。
// 写法是 `width: '1280' * 1,`、`url: 'http://…\x26amp;dis_t=…',`：只认单引号里的字，地址里的 \x26amp; 还原成 &。
// 地址带时效和签名，只能拿来现取（WechatVideos），不存。
enum WechatVideoPage {
    struct Variant: Equatable, Sendable {
        var format: Int
        var width: Int
        var height: Int
        var duration: Double
        var bytes: Int
        var level: Int
        var url: URL
    }

    struct Video: Equatable, Sendable {
        var variants: [Variant]
        /// 发布者删了、微信不许放（页面里 is_mp_video_delete、is_mp_video_forbid 是 1）
        var deleted: Bool
        var forbidden: Bool

        /// 放哪一档：照微信自己的播放器挑（浏览器里放的是 10002「超清」）——常见编码（编号 101xx 以下）里最清楚的
        var best: Variant? {
            variants.min { a, b in
                let key = { (v: Variant) in (v.format >= 10100 ? 1 : 0, -v.level, -v.height) }
                return key(a) < key(b)
            }
        }
    }

    /// 页面里的每段视频（编号 → 几档）；页面里没有 video_page_infos（文章删了、不是文章页）是空的
    static func videos(in page: String) -> [String: Video] {
        guard let start = page.range(of: "video_page_infos:")?.upperBound,
              let list = bracketed(page[start...]) else { return [:] }
        var videos: [String: Video] = [:]
        let chunks = list.components(separatedBy: "video_id:").dropFirst()
        for chunk in chunks {
            guard let id = quoted(Substring(chunk)), id.hasPrefix("wxv_") else { continue }
            let fields = flags(chunk)
            var variants: [Variant] = []
            if let infoStart = chunk.range(of: "mp_video_trans_info:")?.upperBound, let infos = bracketed(chunk[infoStart...]) {
                variants = infos.components(separatedBy: "format_id:").dropFirst().compactMap { variant("format_id:" + $0) }
            }
            videos[id] = Video(variants: variants, deleted: fields["is_mp_video_delete"] == "1", forbidden: fields["is_mp_video_forbid"] == "1")
        }
        return videos
    }

    private static func variant(_ text: String) -> Variant? {
        let fields = flags(text)
        guard let format = fields["format_id"].flatMap(Int.init), let width = fields["width"].flatMap(Int.init),
              let height = fields["height"].flatMap(Int.init), let raw = fields["url"], let url = URL(string: unescaped(raw)) else { return nil }
        return Variant(format: format, width: width, height: height, duration: fields["duration"].flatMap(Double.init) ?? 0,
                       bytes: fields["filesize"].flatMap(Int.init) ?? 0, level: fields["video_quality_level"].flatMap(Int.init) ?? 0, url: url)
    }

    /// `名字: '值'` 都读出来（同名的取第一个）
    private static func flags(_ text: String) -> [String: String] {
        var fields: [String: String] = [:]
        let pattern = /([A-Za-z_]+):\s*'([^']*)'/
        for match in text.matches(of: pattern) where fields[String(match.1)] == nil {
            fields[String(match.1)] = String(match.2)
        }
        return fields
    }

    /// 紧跟着的第一对方括号里的字（不算单引号里的方括号）；没配上是 nil
    private static func bracketed(_ text: Substring) -> String? {
        guard let open = text.firstIndex(of: "[") else { return nil }
        var depth = 0
        var inQuote = false
        var index = open
        while index < text.endIndex {
            let char = text[index]
            if char == "'" { inQuote.toggle() }
            if !inQuote {
                if char == "[" { depth += 1 }
                if char == "]" {
                    depth -= 1
                    if depth == 0 { return String(text[text.index(after: open)..<index]) }
                }
            }
            index = text.index(after: index)
        }
        return nil
    }

    /// 紧跟着的第一个单引号里的字
    private static func quoted(_ text: Substring) -> String? {
        guard let open = text.firstIndex(of: "'"), let close = text[text.index(after: open)...].firstIndex(of: "'") else { return nil }
        return String(text[text.index(after: open)..<close])
    }

    /// 页面脚本里的 \x26 这种还原成字，再把 &amp; 还原成 &
    private static func unescaped(_ text: String) -> String {
        var result = ""
        var rest = Substring(text)
        while let slash = rest.range(of: "\\x") {
            result += rest[..<slash.lowerBound]
            let hex = rest[slash.upperBound...].prefix(2)
            if hex.count == 2, let code = UInt8(hex, radix: 16) {
                result.append(Character(UnicodeScalar(code)))
                rest = rest[rest.index(slash.upperBound, offsetBy: 2)...]
            } else {
                result += "\\x"
                rest = rest[slash.upperBound...]
            }
        }
        result += rest
        return result.replacingOccurrences(of: "&amp;", with: "&")
    }
}
