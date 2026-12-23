import Foundation

// 看大图里存「只记了原地址」的图和动图（待定第 42 张）：那个来源的媒体下载关着，图没下进资料库，详情里画的是原网站的地址。
// 外框把那个地址交给后台：后台先核对它是哪条收藏里的一张图或一段动图（网页给不了任意地址，后台只下自己记着的），
// 是就从原网站下原尺寸那份回过来：图片转成 WebP（和资料库里存的同一种、同一个清晰度），动图原样是 MP4；外框照存本地的那样存进「下载」。
// 下来的这份不放进资料库、不改那条收藏，也不改「媒体下载」开关的意思。
public enum OriginalAPI {
    public static let path = "/v1/items/original"
    public static let paths: Set<String> = [path]

    /// 正文：{"src": "原网站的地址"}（详情里那张图的 src）
    public struct Request: Codable, Sendable, Equatable {
        public var src: String

        public init(src: String) {
            self.src = src
        }
    }

    /// 原网站说没有了、连不上时回的那一句（410、502）
    public static let unavailable = "原图已不可访问"
}
