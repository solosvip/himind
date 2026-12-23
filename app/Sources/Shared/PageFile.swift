import Foundation

/// 公众号原版在窗口里的地址（公众号这条线第 03 张）：himind://page/<收藏编号>/原版.html。
/// 原版里的图写 图片/<n>.webp，跟着解析成 himind://page/<编号>/图片/<n>.webp，读的是详情里看大图那一份（ListImage 的 .original）。
/// 普通网页的原版（网页这条线第 03 张）要的样式、图、字体、页内的框在 原版/ 文件夹里，写 原版/<名字>：himind://page/<编号>/原版/<名字>，
/// 页内的框、样式里写的是旁边那份的名字，也解析到这里。名字是后台起的（16 位记号加后缀），别的不认。
/// 原版放在窗口里单独一个来源（page）的框里：和窗口自己的网页（app）不同源，碰不到它；原版自带的规定不许跑程序。
/// 只认这三种，别的（查询、端口、用户名、跳出去的路径）一律不认，不暴露资料库里的路径。
public struct PageFile: Sendable, Equatable {
    public enum Target: Sendable, Equatable {
        case page
        case image(ListImage)
        case part(String)
    }

    public static let host = "page"
    /// 后台读原版.html 的接口：/v1/pages/<收藏编号>
    public static let prefix = "/v1/pages"
    public static let pageName = "原版.html"
    public static let partsFolder = "原版"
    public let item: Int64
    public let target: Target

    public init?(url: URL) {
        guard url.scheme == "himind", url.host() == Self.host, url.user == nil, url.password == nil, url.port == nil,
              let parts = URLComponents(url: url, resolvingAgainstBaseURL: false), parts.query == nil else { return nil }
        let segments = url.path(percentEncoded: false).split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard segments.count >= 3, segments[0].isEmpty, let item = Self.item(segments[1]) else { return nil }
        let rest = Array(segments.dropFirst(2))
        if rest == [Self.pageName] {
            // 页内锚点（原版里点目录跳到某一段）不另要文件，带着也认
            target = .page
        } else if rest.count == 2, rest[0] == "图片", parts.fragment == nil, let image = ListImage(path: "/item/\(segments[1])/\(rest[1])") {
            target = .image(image)
        } else if rest.count == 2, rest[0] == Self.partsFolder, Self.isPart(rest[1]) {
            // 矢量图里取一块的（图标.svg#某个）、页内的框跳到某一段的带着锚点，要的是整份
            target = .part(rest[1])
        } else {
            return nil
        }
        self.item = item
    }

    /// 网页里框的地址
    public static func page(item: Int64) -> String {
        "himind://\(host)/\(item)/" + pageName.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)!
    }

    /// 原版里的图（和列表图片一样转）；原版.html 本身是 nil
    public var image: ListImage? {
        if case .image(let image) = target { return image }
        return nil
    }

    /// 外框向后台要的路径
    public var requestPath: String {
        switch target {
        case .page: Self.prefix + "/\(item)"
        case .image(let image): image.requestPath
        case .part(let name): Self.prefix + "/\(item)/\(name)"
        }
    }

    /// 后台接口的路径里的收藏编号，和要的是哪一样（原版.html 本身是 nil）；不是 /v1/pages/<编号>、/v1/pages/<编号>/<名字> 的是 nil
    public static func wanted(requestPath path: String) -> (item: Int64, part: String?)? {
        guard path.hasPrefix(prefix + "/") else { return nil }
        let rest = path.dropFirst(prefix.count + 1).split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard let item = item(rest[0]) else { return nil }
        if rest.count == 1 { return (item, nil) }
        return rest.count == 2 && isPart(rest[1]) ? (item, rest[1]) : nil
    }

    /// 后台给 原版/ 里的东西起的名字
    public static func isPart(_ name: String) -> Bool { name.wholeMatch(of: /[0-9a-f]{16}\.[a-z0-9]{2,5}/) != nil }

    private static func item(_ text: String) -> Int64? {
        guard !text.isEmpty, text.utf8.allSatisfy({ (48...57).contains($0) }), let item = Int64(text), item > 0 else { return nil }
        return item
    }
}
