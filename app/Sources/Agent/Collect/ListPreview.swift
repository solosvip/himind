import Shared

/// 适配器算好的列表信息；收件时进核心库，取列表不用逐条打开原始文件。
struct ListPreview: Sendable {
    struct Medium: Sendable {
        let name: String
        let kind: WindowAPI.Media.Kind
        let width: Int
        let height: Int
    }

    /// 列表一条最多给几张：X 一条能带十几张，列表里左右滑着看全（界面整理第 02 张）；再多的在详情里看
    static let mostMedia = 20

    var authorName: String
    var media: [Medium] = []
    var stats: WindowAPI.Stats?
    /// 文章的摘要（公众号是作者写的那段，没写的拿正文开头）；推文没有
    var summary: String? = nil
    /// 图文（公众号的小绿书，第 08 张）有几张图；别的是 nil
    var noteCount: Int? = nil
    /// 视频笔记（小红书这条线第 06 张）多长（秒），卡片右下角写；别的、页面没写的是 nil
    var duration: Int? = nil
    /// 作者后面写的那一小格：Reddit 是在哪个版块（r/…，Reddit这条线第 02 张），GitHub 是项目用的编程语言（GitHub这条线第 02 张）；别的是 nil
    var place: String? = nil
}
