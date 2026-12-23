import Foundation
import Shared

// 抖音图文作品的详情（NoteAPI，抖音这条线第 06 张）：照原始数据现算，借小红书那份图文详情（图上字下、一次翻一张）。
// 图下好的给本机那一份，没下的给原地址（带签名，刚存下还取得到；存的时候不管设置都下，过期前就在本机了）；
// 文字是标题后面那些（标题窗口照列表那一行写）；评论连回复按页面上的先后排成一串，时间写成「2026-12-15 湖南」。视频作品不走这里（nil）。
extension DouyinAdapter {
    func note(_ raw: JSONValue, id: Int64, lookup: DetailLookup) -> NoteAPI.Reply? {
        guard let aweme = try? DouyinAweme(raw["raw"], playHost: playHost), aweme.isPhotos else { return nil }
        let images = aweme.images.map { image in lookup.noteImage(url: image.url, width: image.width, height: image.height, live: image.live) }
        let comments = DouyinContents.flattened(aweme.comments).map { comment in
            NoteAPI.Comment(name: comment.name.isEmpty ? "抖音用户" : comment.name, avatar: comment.avatar, text: comment.text,
                            time: DouyinContents.when(comment, timeZone: lookup.timeZone), likes: comment.likes, byAuthor: comment.byAuthor)
        }
        return NoteAPI.Reply(id: id, text: aweme.summary, images: images, comments: comments, video: nil)
    }
}
