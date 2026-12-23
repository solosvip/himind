import Foundation

// 内容.md 里不在本机的小红书图写哪个地址（小红书这条线第 03 张，2026-12-17 用户在问答台选的）：原图地址后面加一段，让小红书转成 JPG 再给。
// 小红书的原图有的是 PNG，同一张图小红书回的类型时有时无：2026-12-17 凌晨回的是「不认识的文件」，Chrome 打开就下载成文件、不显示；
// 白天再取又标成 PNG。加上这一段两回都标成 JPG（资料库里 56 张都试过），Chrome 里直接看得到；重新压过一遍，比原图略糊。
// 用 imageView2/2/w/1920 这一种：同是转 JPG 的 imageView2/0 那回也回过「不认识的文件」；宽过 1920 的缩到 1920（已存的最宽 1440）。
// 只改图：https 的 sns-img 开头的 xhscdn 地址、原来不带参数的；视频（sns-bak、sns-video）、头像、别的网站的地址照旧。
// himind 窗口里照旧用原图地址（看文件本身是什么，PNG 也显示得出来），下到本机的写 图片/ 里的路径，都不走这里
enum XhsImageLink {
    static let jpeg = "?imageView2/2/w/1920/format/jpg"

    static func readable(_ url: String) -> String {
        guard let parts = URLComponents(string: url), parts.scheme == "https", let host = parts.host,
              host.hasPrefix("sns-img"), host.hasSuffix(".xhscdn.com"), parts.query == nil, parts.fragment == nil else { return url }
        return url + jpeg
    }
}
