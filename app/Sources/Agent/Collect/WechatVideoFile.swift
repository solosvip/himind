import Foundation

// 公众号文章里的视频在核心库 files 表里怎么记（公众号这条线第 23 张）：和推文的视频一样一段一行（视频/<编号>.mp4），
// 照设置「下载媒体」公众号那一行的视频那格下不下，也能单独下载、删除。
// 微信给的视频地址带时效，几个小时就不认了，不能拿它记；记的是自己写的 wxvideo://mp.weixin.qq.com/<wxv_…>：
// 认文件只看视频编号（重新抓取时编号不变，存好的不重下）；慢慢下的队伍照「//」后面那一截分网站，几段视频都算微信那一家，一次一个；
// 它不是 http，下载工人不认得就直接说地址无效，不会去要、把「没有这个地址」当成原网站删了。真要下时由 WechatVideos 现取文章页拿新地址。
enum WechatVideoFile {
    private static let prefix = "wxvideo://mp.weixin.qq.com/"

    /// 这段视频在 files 表里记的地址
    static func address(_ video: String) -> String { prefix + video }

    /// 记的地址是公众号视频的：回视频编号（wxv_…）；不是回 nil
    static func video(in address: String) -> String? {
        guard address.hasPrefix(prefix) else { return nil }
        let video = String(address.dropFirst(prefix.count))
        return video.wholeMatch(of: /wxv_\d{1,60}/) != nil ? video : nil
    }

    /// 原版里的视频编号，照出现的先后、同一段只算一次：微信把每段视频包在 id 是 js_mpvedio_wrapper_<编号> 的一层里
    /// （窗口认原版里的视频也照它，web 的 frameVideos.ts）
    static func videos(inOriginal page: String) -> [String] {
        var seen = Set<String>()
        return page.matches(of: /id="js_mpvedio_wrapper_(wxv_\d{1,60})"/).map { String($0.output.1) }.filter { seen.insert($0).inserted }
    }
}
