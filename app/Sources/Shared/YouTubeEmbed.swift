import Foundation

/// 在 himind 窗口里放 YouTube（YouTube这条线第 05 张）：详情的播放区嵌一个本机中转页，中转页里再嵌 YouTube 官方的播放器。
/// 为什么要中转：窗口的网页在 himind 自己的网址前缀（himind://app）里，WebKit 对这种网页里嵌的框不带来源（Referer），
/// YouTube 的播放器拿不到来源就不放（2026-12-17 实测，实验/YouTube内嵌播放/）；中转页是后台本地接口给的 http 网页，来源是 http://127.0.0.1:<端口>，放得起来。
/// 后台照它给中转页、在视频详情里写中转页的地址；外框照它只许窗口里嵌这两种框（中转页、YouTube 的播放器），别的框照旧不开。
public enum YouTubeEmbed {
    /// GET ?v=<视频编号>，回中转页（text/html）
    public static let path = "/v1/youtube/play"

    /// 中转页的地址：后台在哪个端口就写哪个
    public static func address(port: UInt16, video: String) -> String {
        "http://127.0.0.1:\(port)\(path)?v=\(video)"
    }

    /// YouTube 的视频编号：11 位字母、数字、- 和 _
    public static func isVideoId(_ text: String) -> Bool {
        text.utf8.count == 11 && text.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
    }

    /// 窗口里嵌的框能不能开：后台（agentPort）给的中转页，或 YouTube 官方的播放器（中转页里嵌的那一框，和它自己再要的）
    public static func allowsFrame(_ url: URL, agentPort: UInt16) -> Bool {
        if url.scheme == "http", url.host == "127.0.0.1", url.port == Int(agentPort), url.path == path { return true }
        guard url.scheme == "https", let host = url.host else { return false }
        return frameHosts.contains(host)
    }

    /// YouTube 播放器的那几个网址（官方嵌入播放器只开在这几个上；不带 Cookie 的那一个也认）
    static let frameHosts: Set<String> = ["www.youtube.com", "www.youtube-nocookie.com"]
}
