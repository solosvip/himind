import Foundation

// 插件提示里「在 himind 里看」打开的链接（公众号这条线第 05 张）：himind://open?source=<来源>&item=<这一条在 himind 里的编号>。
// 外框把窗口拿到最前面，再叫网页到那个来源、打开这一条（Bridge.showItem → 网页的 show）。
// 只写 himind://open 的（插件的「打开 himind」）只拿到最前面，不是这个。链接是外面来的：来源只认小写字母，编号只认正整数
struct ShowLink: Equatable {
    let source: String
    let item: Int64

    init?(_ url: URL) {
        guard url.scheme == AppAddress.scheme, url.host() == "open",
              let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { return nil }
        let value = { (name: String) in query.first { $0.name == name }?.value }
        guard let source = value("source"), source.range(of: "^[a-z]{1,32}$", options: .regularExpression) != nil,
              let item = value("item").flatMap({ Int64($0) }), item > 0 else { return nil }
        self.source = source
        self.item = item
    }
}
