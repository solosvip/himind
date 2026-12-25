import Foundation

/// 在 himind 窗口里放没下载的哔哩哔哩视频（哔哩哔哩这条线第 07 张，用户 2026-12-24 定：点封面马上放）：播放区嵌哔哩哔哩官方给别的网站用的播放器。
/// 不登录只有 360P，带着它自己的标题和按钮；不用等下载。和 YouTube 不一样，不看是谁嵌的，不用中转页；它自己取视频要带来路，框上单独写明（OnlineFrame.tsx，2026-12-24 在同一种网页内核里试过）。
/// 后台在视频详情里写它的地址；外框照它只许窗口里嵌这一页。
public enum BiliEmbed {
    private static let host = "player.bilibili.com"
    private static let path = "/player.html"

    /// 第几集；一打开就放、不带弹幕。从某一秒开始由窗口在后面接 &t=秒
    public static func address(video: String, page: Int) -> String {
        "https://\(host)\(path)?bvid=\(video)&p=\(page)&autoplay=1&danmaku=0"
    }

    /// 窗口里嵌的框能不能开
    public static func allowsFrame(_ url: URL) -> Bool {
        url.scheme == "https" && url.host == host && url.port == nil && url.path == path
    }
}
