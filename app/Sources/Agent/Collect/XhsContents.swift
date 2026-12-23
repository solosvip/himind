import Foundation
import Shared

// 每篇小红书笔记交给资料库的那一份（Contents，小红书这条线第 02 张）：内容.md 给 AI 读。开头两条横线夹住来源、作者、发布、地点、保存、链接、
// 话题（没有的不写那一行）；下面是标题、正文、图片，最后是评论（回复缩进在被回复的下面，作者自己回的标「作者」）。
// 图片按先后编号 图片/1.webp、2.webp……，md 里写相对路径，不在本机的由资料库换成转好 JPG 的原图地址（Source.remoteUntilStored、XhsImageLink）。
// 视频笔记（第 06 张）：封面是 图片/1.webp，视频接着编号存 视频/2.mp4（XhsVideo 挑的那档），md 里照推文的写法写这两行。
// 实况图（第 07 张）会动的那一段接在全部图后面编号存 视频/，md 里紧跟在那张图下面写一行（LivePhotos）。
// 转好的视频文字（视频转文字第 07 张）写在视频下面、评论上面（「视频文字」一节，Transcripts.markdown），也进两种搜索。
// 列表那张卡片：第一张图（带宽高）、几张图、点赞数；视频笔记是封面、时长。这份由后台生成，收下、重新抓取时重写，手改会被覆盖。
enum XhsContents {
    static func render(_ note: XhsNote, saved: Date, timeZone: TimeZone, annotations: Annotations = .none) -> Contents {
        var lines = ["---", "来源: " + Source.xhs.folder, "作者: \(FrontMatter.quoted(note.authorName))",
                     "发布: \(LocalTime.minute(note.published, timeZone))"]
        if !note.location.isEmpty { lines.append("地点: \(FrontMatter.quoted(note.location))") }
        lines += ["保存: \(LocalTime.minute(saved, timeZone))", "链接: \(note.url)"]
        if !note.topics.isEmpty { lines.append("话题: \(FrontMatter.quoted(note.topics.joined(separator: "、")))") }
        lines.append("---")
        if !note.title.isEmpty { lines += ["", "# " + HTMLToMarkdown.escaped(note.title)] }
        if !note.text.isEmpty { lines += [""] + note.text.components(separatedBy: "\n").map(HTMLToMarkdown.plainLine) }
        let files: [Contents.File]
        if let video = note.video {
            let variant = video.preferred
            files = [Contents.File(name: "1.webp", url: note.images[0].url, kind: .image, listed: true, poster: true),
                     Contents.File(name: "2.mp4", url: variant.url, kind: .video, estimate: variant.bytes)]
            lines += ["", "![视频封面](图片/1.webp)", "![视频](视频/2.mp4)"]
        } else {
            let images = note.images.enumerated().map { index, image in
                Contents.File(name: "\(index + 1).webp", url: image.url, kind: .image, listed: index == 0)
            }
            let laid = LivePhotos.lay(images, lives: note.images.map(\.live))
            files = laid.files
            lines += [""] + laid.lines
        }
        let videos = files.filter { $0.kind == .video && !$0.live }.map(\.url)
        let transcripts = annotations.transcripts
        let transcribed = transcripts.markdown(videos: videos)
        if !transcribed.isEmpty { lines += [""] + transcribed }
        if !note.comments.isEmpty {
            lines += ["", "## 评论", ""]
            for comment in note.comments { lines += self.comment(comment, depth: 0, timeZone: timeZone) }
        }
        var contents = Contents(text: lines.joined(separator: "\n") + "\n", files: files)
        let cover = note.images[0]
        let stats = WindowAPI.Stats(replies: note.commentCount.map(Int64.init), reposts: nil, likes: note.likes.map(Int64.init), views: nil)
        contents.preview = ListPreview(authorName: note.authorName,
                                       media: [.init(name: files[0].name, kind: note.video == nil ? .image : .video, width: cover.width, height: cover.height)],
                                       stats: stats)
        contents.preview?.noteCount = note.video == nil ? note.images.count : 1
        contents.preview?.duration = note.video?.seconds
        contents.avatars = note.avatar.map { [Contents.Avatar(authorId: note.authorId, url: $0)] } ?? []
        // 关键词搜索：作者、标题、正文（话题在正文里）、视频文字；按意思搜：标题连正文一块、视频文字一块，评论另算，图另算
        contents.search = ([note.authorName, note.title, note.text] + transcripts.searchText(videos: videos)).filter { !$0.isEmpty }.joined(separator: "\n")
        let said = flattened(note.comments).map(\.text).filter { !$0.isEmpty }
        let body = [[note.title, note.text].filter { !$0.isEmpty }.joined(separator: "\n")] + transcripts.passages(videos: videos)
        contents.passages = Passages.make(body: body, comments: said) + Passages.media(files)
        return contents
    }

    /// 评论连回复按页面上的先后排成一串（详情照它一条条列）
    static func flattened(_ comments: [XhsNote.Comment]) -> [XhsNote.Comment] {
        comments.flatMap { [$0] + flattened($0.replies) }
    }

    /// 评论下面那一行：「2026-12-15 上海」，读不出的不写
    static func when(_ comment: XhsNote.Comment, timeZone: TimeZone) -> String {
        [comment.time.map { LocalTime.day($0, timeZone) } ?? "", comment.location].filter { !$0.isEmpty }.joined(separator: " ")
    }

    private static func comment(_ comment: XhsNote.Comment, depth: Int, timeZone: TimeZone) -> [String] {
        let indent = String(repeating: "  ", count: depth)
        let name = (comment.name.isEmpty ? "小红书用户" : comment.name) + (comment.byAuthor ? "（作者）" : "")
        let time = when(comment, timeZone: timeZone)
        var lines = [indent + "- **\(HTMLToMarkdown.escaped(name))**" + (time.isEmpty ? "" : " · " + time)]
        lines += comment.text.components(separatedBy: "\n").filter { !$0.isEmpty }.map { indent + "  " + HTMLToMarkdown.plainLine($0) }
        return lines + comment.replies.flatMap { self.comment($0, depth: depth + 1, timeZone: timeZone) }
    }
}
