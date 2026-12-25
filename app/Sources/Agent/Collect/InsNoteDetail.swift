import Foundation
import Shared

// Instagram 的图文详情（NoteAPI，Instagram这条线第 02 张）：照原始数据现算。下好的图和视频给本机那一份，没下的给带签名的地址，过几天就打不开了。
extension InsAdapter {
    func note(_ raw: JSONValue, id: Int64, lookup: DetailLookup) -> NoteAPI.Reply? {
        guard let post = try? InsPost(raw["raw"], allowsLocal: allowsLocal), !post.media.isEmpty else { return nil }
        let names = InsContents.videoNames(post)
        // 单独一段视频和小红书的视频笔记一样停在顶上放；几张里夹着的，翻到那一张在那一格里放（第 03 张）
        let video = post.isVideo ? names[0].flatMap { clip(post.media[0], $0, post, lookup) } : nil
        let images = post.media.enumerated().map { index, one in
            var image = lookup.noteImage(url: InsMedia(code: post.code, key: one.key).address, online: one.picture, width: one.width, height: one.height)
            image.state = state(image.state, one.picture, lookup)
            if !post.isVideo { image.video = names[index].flatMap { clip(one, $0, post, lookup) } }
            return image
        }
        return NoteAPI.Reply(id: id, text: post.text, images: images, comments: post.comments.map { shown($0, lookup) },
                             total: post.comments.isEmpty ? nil : post.commentCount, video: video)
    }

    /// 转文字转到哪了照记着的地址查（和 speechVideos、内容.md 同一个）；页面说没有声音的带上，窗口不给「转写」
    private func clip(_ one: InsPost.Medium, _ name: String, _ post: InsPost, _ lookup: DetailLookup) -> NoteAPI.Video? {
        guard let video = one.video else { return nil }
        let file = lookup.files[name]
        return NoteAPI.Video(src: file?.state == .done ? file?.src ?? video.url : video.url, width: video.width, height: video.height, file: name,
                             state: state(file?.state ?? .remote, video.url, lookup),
                             transcript: lookup.transcript(of: InsContents.address(of: one, in: post)), silent: video.silent ? true : nil)
    }

    /// 没下到本机、带签名的地址也过期了：当成原网站拿不到了，窗口不再去要，写「未下载，原地址已失效」（第 04 张）
    private func state(_ stored: ItemDetail.Medium.State, _ signed: String, _ lookup: DetailLookup) -> ItemDetail.Medium.State {
        stored != .done && InsMedia.isExpired(signed, at: lookup.now) ? .gone : stored
    }

    private func shown(_ comment: InsPost.Comment, _ lookup: DetailLookup) -> NoteAPI.Comment {
        NoteAPI.Comment(name: comment.name, avatar: lookup.avatars[comment.authorId] ?? comment.avatar, text: comment.text,
                        time: InsContents.when(comment, timeZone: lookup.timeZone), likes: comment.likes, byAuthor: comment.byAuthor,
                        replies: comment.replies.map { shown($0, lookup) }, more: comment.more)
    }
}
