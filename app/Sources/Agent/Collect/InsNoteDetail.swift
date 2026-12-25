import Foundation
import Shared

// Instagram 的图文详情（NoteAPI，Instagram这条线第 02 张）：照原始数据现算。下好的图和视频给本机那一份，没下的给带签名的地址，过几天就打不开了。
extension InsAdapter {
    func note(_ raw: JSONValue, id: Int64, lookup: DetailLookup) -> NoteAPI.Reply? {
        guard let post = try? InsPost(raw["raw"], allowsLocal: allowsLocal), !post.media.isEmpty else { return nil }
        let images = post.media.map { one in
            lookup.noteImage(url: InsMedia(code: post.code, key: one.key).address, online: one.picture, width: one.width, height: one.height)
        }
        // 单独一段视频：和小红书的视频笔记一样停在顶上放
        var video: NoteAPI.Video?
        if post.isVideo, let clip = post.media[0].video, let name = InsContents.videoNames(post)[0] {
            let file = lookup.files[name]
            video = NoteAPI.Video(src: file?.state == .done ? file?.src ?? clip.url : clip.url, width: clip.width, height: clip.height, file: name,
                                  state: file?.state ?? .remote)
        }
        return NoteAPI.Reply(id: id, text: post.text, images: images, comments: post.comments.map { shown($0, lookup) },
                             total: post.comments.isEmpty ? nil : post.commentCount, video: video)
    }

    private func shown(_ comment: InsPost.Comment, _ lookup: DetailLookup) -> NoteAPI.Comment {
        NoteAPI.Comment(name: comment.name, avatar: lookup.avatars[comment.authorId] ?? comment.avatar, text: comment.text,
                        time: InsContents.when(comment, timeZone: lookup.timeZone), likes: comment.likes, byAuthor: comment.byAuthor,
                        replies: comment.replies.map { shown($0, lookup) }, more: comment.more)
    }
}
