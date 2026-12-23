import Foundation
import Shared

// 小红书笔记的图文详情（NoteAPI，小红书这条线第 02 张）：照原始数据现算。图下好的给本机那一份，没下的给原图地址（不带签名，一直取得到）；
// 评论连回复按页面上的先后排成一串，时间写成「2026-12-15 上海」（小红书写的「3天前」过几天就不对了，存的是发评论的那一刻）。
extension XhsAdapter {
    func note(_ raw: JSONValue, id: Int64, lookup: DetailLookup) -> NoteAPI.Reply? {
        guard let note = try? XhsNote(raw["raw"], imageHost: imageHost) else { return nil }
        let images = note.images.map { image in lookup.noteImage(url: image.url, width: image.width, height: image.height, live: image.live) }
        let comments = XhsContents.flattened(note.comments).map { comment in
            NoteAPI.Comment(name: comment.name.isEmpty ? "小红书用户" : comment.name, avatar: comment.avatar, text: comment.text,
                            time: XhsContents.when(comment, timeZone: lookup.timeZone), likes: comment.likes, byAuthor: comment.byAuthor)
        }
        // 视频笔记：封面是 图片/1.webp、视频是 视频/2.mp4（XhsContents 编的号）；资料库还没记这个文件（刚收下）就当不下载、放原网站那档。
        // 转文字转到哪了按视频的地址查（和 speechVideos、内容.md 记的同一个，小红书这条线第 08 张）
        let video = note.video.map { video in
            let variant = video.preferred, name = "2.mp4", file = lookup.files[name]
            return NoteAPI.Video(src: file?.src ?? variant.url, width: variant.width, height: variant.height, file: name, state: file?.state ?? .remote,
                                 transcript: lookup.transcript(of: variant.url))
        }
        return NoteAPI.Reply(id: id, text: note.text, images: images, comments: comments, video: video)
    }
}
