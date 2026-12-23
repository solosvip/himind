import Foundation

// 手机发来的 YouTube 链接（YouTube这条线第 07 张）：后台不去取视频，只记进收件箱，等用户在 Chrome 里打开、插件存下以后按视频编号对上划掉。
// 这几种链接里都写着视频编号，不用上网问：
// - 视频页 www.youtube.com/watch?v=<编号>（也认 youtube.com、m.、music. 开头的；带时间 t=、播放列表 list= 这些的去掉）；
// - 短网址 youtu.be/<编号>（App 里「分享 → 复制链接」给的，问号后面带 si= 分享尾巴）；
// - Shorts /shorts/<编号>、直播 /live/<编号>、嵌入 /embed/<编号>。
// 一律记成 www.youtube.com/watch?v=<编号>（Shorts 在视频页上也放得了，插件在视频页上认得视频），同一个视频换个地址不记两回。
struct YouTubeLink: Equatable, Sendable {
    /// 在 Chrome 里打开的地址：视频页
    let url: String
    /// 视频编号（11 位，区分大小写，和插件、YouTubeVideo 认的一样）
    let video: String

    private static let hosts: Set<String> = ["www.youtube.com", "youtube.com", "m.youtube.com", "music.youtube.com"]
    private static let shortHosts: Set<String> = ["youtu.be", "www.youtu.be"]
    /// 路径里写着编号的几种：/shorts/<编号>、/live/<编号>、/embed/<编号>
    private static let paths: Set<String> = ["shorts", "live", "embed"]

    init?(_ text: String) {
        // App 里复制的那段话，链接后面可能紧跟着中文：网址里不会有中文，到头一个非 ASCII 的字为止（和 RedditLink 一样）
        let link = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix { $0.isASCII })
        guard let parts = URLComponents(string: link),
              ["http", "https"].contains(parts.scheme?.lowercased() ?? ""), parts.user == nil, parts.password == nil, parts.port == nil,
              let host = parts.host?.lowercased() else { return nil }
        let path = parts.path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        let id: String?
        if Self.shortHosts.contains(host) {
            id = path.count == 1 ? path[0] : nil
        } else if Self.hosts.contains(host), path == ["watch"] {
            id = parts.queryItems?.first { $0.name == "v" }?.value
        } else if Self.hosts.contains(host), path.count == 2, Self.paths.contains(path[0].lowercased()) {
            id = path[1]
        } else {
            id = nil
        }
        guard let id, id.wholeMatch(of: /[A-Za-z0-9_-]{11}/) != nil else { return nil }
        (url, video) = ("https://www.youtube.com/watch?v=\(id)", id)
    }
}
