import Foundation
import Shared

// 每条 Instagram 交给资料库的那一份（Contents，Instagram这条线第 02 张）：内容.md 给 AI 读。开头两条横线夹住来源、作者、发布、地点、合作发布的账号、
// 保存、链接、话题、音乐（没有的不写那一行）；下面是正文、图和视频，最后是评论（回复缩进在被回复的下面，作者自己写的标「作者」）。
// 图照先后编号 图片/1.webp、2.webp……，视频的封面也在里面；视频接在全部图后面编号存 视频/（5 张里第 2 张是视频：图片/2.webp 是封面，视频/6.mp4 是视频），
// 以后重新抓取，图不改名。记的地址是 InsMedia 那种；没下的时候窗口拿带签名的直接看，过几天就失效。
// 转好的视频文字（第 07 张）写在图和视频下面、评论上面（「视频文字」一节，几段视频标第几个，Transcripts.markdown），也进两种搜索。
// 列表那张卡片：第一张图，几张；单独一段视频是封面和时长。这份由后台生成，收下、重新抓取时重写，手改会被覆盖。
enum InsContents {
    /// 每一张存成的视频叫什么（第几张从 0 数）；不是视频的没有
    static func videoNames(_ post: InsPost) -> [Int: String] {
        var names: [Int: String] = [:]
        for (index, one) in post.media.enumerated() where one.video != nil { names[index] = "\(post.media.count + names.count + 1).mp4" }
        return names
    }

    /// 一段视频在库里记的地址：文件、视频文字都照它认
    static func address(of video: InsPost.Medium, in post: InsPost) -> String { InsMedia(code: post.code, key: video.key, video: true).address }

    static func render(_ post: InsPost, saved: Date, timeZone: TimeZone, annotations: Annotations = .none) -> Contents {
        var lines = ["---", "来源: " + Source.ins.folder, "作者: \(FrontMatter.quoted(post.byline))", "发布: \(LocalTime.minute(post.published, timeZone))"]
        if !post.location.isEmpty { lines.append("地点: \(FrontMatter.quoted(post.location))") }
        if !post.coauthors.isEmpty { lines.append("合作: \(FrontMatter.quoted(post.coauthors.map { "@" + $0 }.joined(separator: "、")))") }
        lines += ["保存: \(LocalTime.minute(saved, timeZone))", "链接: \(post.url)"]
        if !post.topics.isEmpty { lines.append("话题: \(FrontMatter.quoted(post.topics.joined(separator: "、")))") }
        if !post.music.isEmpty { lines.append("音乐: \(FrontMatter.quoted(post.music))") }
        lines.append("---")
        if !post.text.isEmpty { lines += [""] + post.text.components(separatedBy: "\n").map(HTMLToMarkdown.plainLine) }
        lines.append("")
        let names = videoNames(post)
        var pictures: [Contents.File] = [], videos: [Contents.File] = []
        for (index, one) in post.media.enumerated() {
            let picture = "\(index + 1).webp"
            pictures.append(Contents.File(name: picture, url: InsMedia(code: post.code, key: one.key).address, kind: .image, listed: index == 0,
                                          preview: one.picture, poster: one.video != nil, always: index == 0))
            lines.append(one.video == nil ? "![](图片/\(picture))" : "![视频封面](图片/\(picture))")
            guard let video = names[index] else { continue }
            videos.append(Contents.File(name: video, url: address(of: one, in: post), kind: .video, preview: one.video?.url))
            lines.append("![视频](视频/\(video))")
        }
        let files = pictures + videos, spoken = videos.map(\.url), transcripts = annotations.transcripts
        let transcribed = transcripts.markdown(videos: spoken)
        if !transcribed.isEmpty { lines += [""] + transcribed }
        if !post.comments.isEmpty {
            lines += ["", "## 评论", ""]
            for comment in post.comments { lines += self.comment(comment, indent: "", timeZone: timeZone) }
        }
        var contents = Contents(text: lines.joined(separator: "\n") + "\n", files: files)
        let stats = WindowAPI.Stats(replies: post.commentCount.map(Int64.init), reposts: nil, likes: post.likes.map(Int64.init),
                                    views: post.views.map(Int64.init))
        let first = post.media[0]
        contents.preview = ListPreview(authorName: post.authorName, media: [.init(name: files[0].name, kind: post.isVideo ? .video : .image,
                                                                                 width: first.width, height: first.height)], stats: stats)
        contents.preview?.noteCount = post.media.count
        contents.preview?.duration = post.isVideo ? first.video?.seconds : nil
        contents.avatars = avatars(post)
        // 关键词搜索：作者、账号、正文（话题在正文里）、地点、视频文字；按意思搜：正文一块，每段视频的文字一块，评论另算，图和视频另算
        contents.search = ([post.authorName, post.handle, post.text, post.location] + transcripts.searchText(videos: spoken))
            .filter { !$0.isEmpty }.joined(separator: "\n")
        contents.passages = Passages.make(body: ([post.text] + transcripts.passages(videos: spoken)).filter { !$0.isEmpty },
                                          comments: flattened(post.comments).map(\.text)) + Passages.media(files)
        return contents
    }

    /// 作者和留言的人，一人一张
    static func avatars(_ post: InsPost) -> [Contents.Avatar] {
        var seen = Set<String>()
        let people = [(post.authorId, post.avatar)] + flattened(post.comments).map { ($0.authorId, $0.avatar) }
        return people.compactMap { id, url in
            guard let url, !id.isEmpty, seen.insert(id).inserted else { return nil }
            return Contents.Avatar(authorId: id, url: url)
        }
    }

    static func flattened(_ comments: [InsPost.Comment]) -> [InsPost.Comment] { comments.flatMap { [$0] + $0.replies } }

    static func when(_ comment: InsPost.Comment, timeZone: TimeZone) -> String { comment.time.map { LocalTime.day($0, timeZone) } ?? "" }

    private static func comment(_ comment: InsPost.Comment, indent: String, timeZone: TimeZone) -> [String] {
        let time = when(comment, timeZone: timeZone), name = HTMLToMarkdown.escaped(comment.name) + (comment.byAuthor ? "（作者）" : "")
        var lines = [indent + "- **\(name)**" + (time.isEmpty ? "" : " · " + time)]
        lines += comment.text.components(separatedBy: "\n").filter { !$0.isEmpty }.map { indent + "  " + HTMLToMarkdown.plainLine($0) }
        for reply in comment.replies { lines += self.comment(reply, indent: indent + "  ", timeZone: timeZone) }
        if comment.more > 0 { lines.append(indent + "  - （还有 \(comment.more) 条回复，存的时候页面上没展开）") }
        return lines
    }
}
