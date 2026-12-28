import Foundation

/// 窗口可读的图片和原文件。只认几种固定地址，网页经外框转取，不暴露资料库里的路径：
/// 列表的缩略图、头像，和详情里的原尺寸图片（图片/ 里的 1.webp，动图是 1.mp4，GitHub 说明书里的矢量图是 1.svg；第 10 张工单）；
/// 公众号原版里的视频（公众号这条线第 20 张）：不在资料库里，后台点了现取、转给播放器；
/// 还有电脑上的文件那一条的原文件（电脑上的文件第 01 张，视频能放、图片能看大图、PDF 能翻页都读它）；
/// 提示词自己文件夹里的图、视频，和墙上用的小图（提示词第 02 张）；视频的一格格画面（第 03 张）。
public struct ListImage: Sendable, Equatable {
    public enum Target: Sendable, Equatable {
        case thumb(item: Int64, name: String)
        case avatar(source: String, author: String)
        /// 收藏文件夹 图片/ 里的那一份
        case original(item: Int64, name: String)
        /// 公众号原版里的一段视频（微信给的编号 wxv_…）：后台去微信现取（WechatVideos）
        case wechatVideo(item: Int64, video: String)
        /// 电脑上的文件那一条拷进资料库的原文件：地址里只有编号，文件名后台自己查
        case local(item: Int64)
        /// GitHub 项目能换的一张封面（GitHub这条线第 09 张，收藏文件夹里隐藏的 .封面/）：名字由后台给
        case cover(item: Int64, name: String)
        /// 一条提示词的第几样（从 1 数，照它自己那份名单的先后）；small 是墙上用的小图。地址里只有号，文件名后台自己查
        case prompt(id: Int64, n: Int, small: Bool)
        /// 一条提示词的第几样是视频，从它的第几毫秒到第几毫秒里挑一张画面
        case frame(id: Int64, n: Int, span: Range<Int>)
    }

    public static let prefix = "/v1/files"
    public let target: Target
    public let version: String?
    private let path: String

    public init?(path: String, version: String? = nil) {
        guard version == nil || Self.component(version!) else { return nil }
        let parts = path.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 4, parts[0].isEmpty else { return nil }
        switch parts[1] {
        case "thumb":
            guard let item = Self.item(parts[2]), Self.numbered(parts[3], extensions: [".webp"]) else { return nil }
            target = .thumb(item: item, name: parts[3])
        case "item":
            guard let item = Self.item(parts[2]), Self.numbered(parts[3], extensions: [".webp", ".mp4", ".svg"]) else { return nil }
            target = .original(item: item, name: parts[3])
        case "avatar":
            guard Self.component(parts[2]), Self.component(parts[3]) else { return nil }
            target = .avatar(source: parts[2], author: parts[3])
        case "wxvideo":
            guard let item = Self.item(parts[2]), Self.wechatVideo(parts[3]) else { return nil }
            target = .wechatVideo(item: item, video: parts[3])
        case "local":
            guard let item = Self.item(parts[2]), parts[3] == "original" else { return nil }
            target = .local(item: item)
        case "cover":
            guard let item = Self.item(parts[2]), Self.component(parts[3]) else { return nil }
            target = .cover(item: item, name: parts[3])
        case "prompt" where parts[3].contains("-"):
            guard let id = Self.item(parts[2]), let (n, span) = Self.span(parts[3]) else { return nil }
            target = .frame(id: id, n: n, span: span)
        case "prompt":
            let small = Self.numbered(parts[3], extensions: [".webp"]), digits = small ? String(parts[3].dropLast(5)) : parts[3]
            guard let id = Self.item(parts[2]), let n = Self.item(digits) else { return nil }
            target = .prompt(id: id, n: Int(n), small: small)
        default: return nil
        }
        self.path = path
        self.version = version
    }

    public init?(url: URL) {
        guard url.scheme == "himind", url.host() == "files", url.user == nil, url.password == nil, url.port == nil,
              let parts = URLComponents(url: url, resolvingAgainstBaseURL: false), parts.fragment == nil else { return nil }
        let query = parts.queryItems ?? []
        guard query.count <= 1, query.allSatisfy({ $0.name == "v" && $0.value != nil }) else { return nil }
        self.init(path: url.path(percentEncoded: false), version: query.first?.value)
    }

    /// 已在构造时核对各段，写进整段列表时直接用文字，避免几千次建立、再拆开 URL。
    public var string: String { "himind://files" + path + suffix }
    public var url: URL { URL(string: string)! }
    public var requestPath: String { Self.prefix + path + suffix }
    public var cacheControl: String { version == nil ? "no-store" : "private, max-age=31536000, immutable" }
    private var suffix: String { version.map { "?v=" + $0 } ?? "" }

    /// 图片按什么类型回给网页
    public var contentType: String {
        switch target {
        case .original(_, let name) where name.hasSuffix(".mp4"): return "video/mp4"
        case .original(_, let name) where name.hasSuffix(".svg"): return "image/svg+xml"
        case .wechatVideo: return "video/mp4"
        default: return "image/webp"
        }
    }

    /// 电脑上的文件那一条的原文件
    public static func local(item: Int64) -> ListImage { ListImage(path: "/local/\(item)/original")! }

    /// GitHub 项目能换的一张封面；名字里有不认的字是 nil
    public static func cover(item: Int64, name: String) -> ListImage? { ListImage(path: "/cover/\(item)/\(name)") }

    /// 一条提示词的第几样（从 1 数）；version 是哪个文件的指纹
    public static func prompt(id: Int64, n: Int, small: Bool, version: String) -> ListImage? {
        ListImage(path: "/prompt/\(id)/\(n)" + (small ? ".webp" : ""), version: version)
    }

    /// 一条提示词的第几样是视频：从第几毫秒到第几毫秒里的一张画面；version 是哪个文件的指纹
    public static func frame(id: Int64, n: Int, _ span: Range<Int>, version: String) -> ListImage? {
        ListImage(path: "/prompt/\(id)/\(n)-\(span.lowerBound)-\(span.upperBound).webp", version: version)
    }

    /// 公众号原版里的一段视频的地址（公众号这条线第 20 张）
    public static func wechatVideo(item: Int64, video: String) -> ListImage? {
        ListImage(path: "/wxvideo/\(item)/\(video)")
    }

    /// 微信给视频的编号：wxv_ 后面一串数字
    public static func wechatVideo(_ id: String) -> Bool {
        id.hasPrefix("wxv_") && id.count > 4 && id.utf8.count <= 64 && id.utf8.dropFirst(4).allSatisfy { (48...57).contains($0) }
    }

    private static func item(_ text: String) -> Int64? {
        guard text.utf8.allSatisfy({ (48...57).contains($0) }), let item = Int64(text), item > 0 else { return nil }
        return item
    }

    /// 「编号.扩展名」，编号从 1 起
    private static func numbered(_ name: String, extensions: [String]) -> Bool {
        guard let ext = extensions.first(where: name.hasSuffix) else { return false }
        let number = name.dropLast(ext.count)
        return !number.isEmpty && number.utf8.allSatisfy({ (48...57).contains($0) }) && (Int64(number) ?? 0) > 0
    }

    /// 「第几样-从第几毫秒-到第几毫秒.webp」
    private static func span(_ name: String) -> (n: Int, span: Range<Int>)? {
        guard name.hasSuffix(".webp") else { return nil }
        let parts = name.dropLast(5).split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts.allSatisfy({ !$0.isEmpty && $0.utf8.count <= 9 && $0.utf8.allSatisfy { (48...57).contains($0) } }),
              let n = Int(parts[0]), let from = Int(parts[1]), let to = Int(parts[2]), n > 0, from < to else { return nil }
        return (n, from..<to)
    }

    private static func component(_ value: String) -> Bool {
        !value.isEmpty && value.utf8.count <= 128 && value.utf8.allSatisfy {
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45 || $0 == 95
        }
    }
}
