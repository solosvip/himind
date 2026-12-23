import Foundation
import Shared

// 每篇 Reddit 帖子交给资料库的那一份（Contents，Reddit这条线第 02 张）：内容.md 给 AI 读。开头两条横线夹住来源、作者、版块、发布、保存、链接、标签
// （没有的不写那一行）；下面是标题、图（第 03 张：照页面上的先后，图在原帖上面）、原帖（Reddit 帖子本来就是 Markdown 写的，
// 插件交来的 XHTML 用公众号那份 HTMLToMarkdown 转回去）、链接帖指向的网址，最后是评论（回复缩进在被回复的下面，楼主回的标「楼主」，页面上没展开的回复写一句还有几条）。
// 翻过的（帖子、评论）在最后「## 译文」一节（RedditTranslation.markdown），列表那一行换成标题的译文、标「译」，译文也进关键词搜索。
// 图按先后编号 图片/1.webp、2.webp……，照设置「下载媒体」Reddit 那一行下到资料库；md 里写相对路径，还没存好的由资料库换成原图地址
// （Source.remoteUntilStored；i.redd.it 的原图一直取得到）。
// 视频帖（第 04 张）：封面、视频接着图编号（一般是 图片/1.webp、视频/2.mp4），也在原帖上面；视频照「下载媒体」下（画面和声音合成一个 mp4），
// 没下的写在线放的地址（RedditAdapter.contentsLink 把 DASH 清单换成 HLS）。封面不管设置都下：页面给的封面地址带签名，说不准哪天就拿不到了。
// 动图帖（第 08 张）：页面上放的那段 mp4 照推文的动图存（图片/1.mp4，kind clip），收下就下（地址带签名），列表的缩略图取它的第一帧。
// 转好的视频文字（视频转文字那一套）在原帖下面、评论上面（「视频文字」一节，Transcripts.markdown），也进两种搜索。
// 列表那一行：标题、原帖开头一段（AI 写的概括以后和公众号的阅读页一起做）、第一张图或视频封面当缩略图（视频带时长）、版块、赞数和评论数。
// 这份由后台生成，收下、重新抓取时重写，手改会被覆盖。
enum RedditContents {
    static let summaryLength = 120

    static func render(_ post: RedditPost, saved: Date, timeZone: TimeZone, annotations: Annotations = .none) throws -> Contents {
        var lines = ["---", "来源: " + Source.reddit.folder, "作者: \(FrontMatter.quoted(post.author))"]
        if !post.board.isEmpty { lines.append("版块: \(FrontMatter.quoted(post.board))") }
        lines += ["发布: \(LocalTime.minute(post.created, timeZone))", "保存: \(LocalTime.minute(saved, timeZone))", "链接: \(post.url)"]
        if !post.flair.isEmpty { lines.append("标签: \(FrontMatter.quoted(post.flair))") }
        lines += ["---", "", "# " + HTMLToMarkdown.escaped(post.title)]
        let pictures = images(post)
        if !pictures.isEmpty {
            lines += [""] + zip(post.images, pictures).map { image, file in "![\(HTMLToMarkdown.escaped(image.caption))](图片/\(file.name))" }
        }
        let clip = video(post)
        if let clip {
            lines.append("")
            if let poster = clip.poster { lines.append("![视频封面](图片/\(poster.name))") }
            lines.append("![视频](视频/\(clip.video.name))")
        }
        let moving = gif(post)
        if let moving { lines += ["", "![动图](图片/\(moving.name))"] }
        let files = pictures + [clip?.poster, clip?.video, moving].compactMap { $0 }
        let body = try markdown(post.body)
        if !body.lines.isEmpty { lines += [""] + body.lines }
        // 转帖（第 07 张）写「转自 r/版块」、指向原帖；链接帖写它指向的网站
        if let link = post.link { lines += ["", "[\(HTMLToMarkdown.escaped(post.crosspost.map { "转自 \($0)" } ?? host(link)))](\(link))"] }
        let videos = post.video.map { [$0.manifest] } ?? []
        let transcripts = annotations.transcripts
        let transcribed = transcripts.markdown(videos: videos)
        if !transcribed.isEmpty { lines += [""] + transcribed }
        let comments = try post.comments.map { try comment($0, op: post.author, timeZone: timeZone) }
        if !comments.isEmpty {
            lines += ["", "## 评论", ""]
            for comment in comments { lines += comment.lines }
        }
        lines += RedditTranslation.markdown(post, annotations.translations, timeZone: timeZone)
        var contents = Contents(text: lines.joined(separator: "\n") + "\n", files: files)
        let stats = WindowAPI.Stats(replies: post.commentCount.map(Int64.init), reposts: nil, likes: post.score.map(Int64.init), views: nil)
        contents.preview = ListPreview(authorName: post.author, media: thumb(post, pictures: pictures, clip: clip, moving: moving), stats: stats,
                                       summary: lead(RedditTranslation.summary(post, annotations.translations) ?? body.plain) ?? "",
                                       place: post.board.isEmpty ? nil : post.board)
        contents.preview?.duration = clip == nil ? nil : post.video?.seconds
        contents.avatars = avatars(post)
        // 关键词搜索：作者、版块、标题、原帖；评论和推文一样不算（别人写的、条数多）。按意思搜：标题连原帖一块，评论另算
        contents.search = ([post.author, post.board, post.title, body.plain] + RedditTranslation.searchText(post, annotations.translations)
                           + transcripts.searchText(videos: videos)).filter { !$0.isEmpty }.joined(separator: "\n")
        contents.translatedLead = RedditTranslation.lead(post, annotations.translations)
        let said = comments.flatMap(\.plain).filter { !$0.isEmpty }
        let text = [[post.title, body.plain].filter { !$0.isEmpty }.joined(separator: "\n")] + transcripts.passages(videos: videos)
        contents.passages = Passages.make(body: text, comments: said) + Passages.media(files)
        return contents
    }

    /// 原帖、评论的 XHTML 转成 Markdown；空的是空的。图先照原地址写（第 03 张接下载）
    static func markdown(_ xhtml: String) throws -> HTMLToMarkdown.Result {
        guard !xhtml.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return .init(lines: [], plain: "") }
        let result = try HTMLToMarkdown.convert(xhtml) { $0 }
        var lines = result.lines
        while lines.first?.isEmpty == true { lines.removeFirst() }
        while lines.last?.isEmpty == true { lines.removeLast() }
        return .init(lines: lines, plain: result.plain)
    }

    /// 评论下面那一行：「2026-12-15 · 1,000 赞」，读不出的不写
    static func when(_ comment: RedditPost.Comment, timeZone: TimeZone) -> String {
        [comment.created.map { LocalTime.day($0, timeZone) } ?? "", comment.score.map { "\($0) 赞" } ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// 帖子的图（一张、几张都是这样）：图片/1.webp、2.webp……，第一张是列表的缩略图
    static func images(_ post: RedditPost) -> [Contents.File] {
        post.images.enumerated().map { index, image in Contents.File(name: "\(index + 1).webp", url: image.url, kind: .image, listed: index == 0) }
    }

    /// 视频帖的封面、视频（不是视频帖是 nil）：编号接在图后面，封面没读到也留着它的号（重新抓取读到了，视频的名字不变）
    static func video(_ post: RedditPost) -> (poster: Contents.File?, video: Contents.File)? {
        guard let video = post.video else { return nil }
        let first = post.images.count + 1
        let poster = video.poster.map { Contents.File(name: "\(first).webp", url: $0, kind: .image, listed: true, poster: true, always: true) }
        return (poster, Contents.File(name: "\(first + 1).mp4", url: video.manifest, kind: .video))
    }

    /// 动图帖（第 08 张）的那段 mp4：编号接在图后面（一般是 图片/1.mp4）；不是动图帖是 nil
    static func gif(_ post: RedditPost) -> Contents.File? {
        post.clip.map { Contents.File(name: "\(post.images.count + 1).mp4", url: $0.url, kind: .clip, listed: true, preview: $0.poster, always: true) }
    }

    /// 列表那一行的缩略图：第一张图，视频帖是封面（带画面的宽高），动图帖是那段 mp4（左下角写「GIF」）
    private static func thumb(_ post: RedditPost, pictures: [Contents.File], clip: (poster: Contents.File?, video: Contents.File)?,
                              moving: Contents.File?) -> [ListPreview.Medium] {
        if let image = post.images.first { return [ListPreview.Medium(name: pictures[0].name, kind: .image, width: image.width, height: image.height)] }
        if let moving, let gif = post.clip { return [ListPreview.Medium(name: moving.name, kind: .clip, width: gif.width, height: gif.height)] }
        guard let poster = clip?.poster, let video = post.video else { return [] }
        return [ListPreview.Medium(name: poster.name, kind: .video, width: video.width, height: video.height)]
    }

    /// 作者删了号的 Reddit 写 [deleted]，照写
    static func name(_ author: String) -> String { author.isEmpty ? "[deleted]" : author }

    private static func comment(_ comment: RedditPost.Comment, op: String, timeZone: TimeZone, depth: Int = 0) throws -> (lines: [String], plain: [String]) {
        let indent = String(repeating: "  ", count: depth)
        let name = name(comment.author) + (comment.author == op ? "（楼主）" : "")
        let time = when(comment, timeZone: timeZone)
        let body = try markdown(comment.body)
        var lines = [indent + "- **\(HTMLToMarkdown.escaped(name))**" + (time.isEmpty ? "" : " · " + time)]
        lines += body.lines.map { $0.isEmpty ? "" : indent + "  " + $0 }
        var plain = [body.plain]
        for reply in comment.replies {
            let one = try self.comment(reply, op: op, timeZone: timeZone, depth: depth + 1)
            lines += one.lines
            plain += one.plain
        }
        if comment.more > 0 { lines.append(indent + "  - （还有 \(comment.more) 条回复，存的时候页面上没展开）") }
        return (lines, plain)
    }

    /// 帖子作者和评论里各人的头像（每人一份，按用户名认）
    private static func avatars(_ post: RedditPost) -> [Contents.Avatar] {
        var seen = Set<String>()
        var found: [Contents.Avatar] = []
        func add(_ author: String, _ url: String?) {
            guard !author.isEmpty, let url, seen.insert(author).inserted else { return }
            found.append(Contents.Avatar(authorId: author, url: url))
        }
        add(post.author, post.avatar)
        func walk(_ comments: [RedditPost.Comment]) { for comment in comments { add(comment.author, comment.avatar); walk(comment.replies) } }
        walk(post.comments)
        return found
    }

    /// 原帖开头一段（几块并成一行），截到 summaryLength 个字；没有字的是 nil
    private static func lead(_ plain: String) -> String? {
        let line = plain.split(whereSeparator: \.isNewline).joined(separator: " ")
        guard !line.isEmpty else { return nil }
        return line.count > summaryLength ? String(line.prefix(summaryLength)) + "…" : line
    }

    /// 链接帖写成「example.com」那样的字
    private static func host(_ link: String) -> String {
        URL(string: link)?.host.map { $0.hasPrefix("www.") ? String($0.dropFirst(4)) : $0 } ?? link
    }
}
