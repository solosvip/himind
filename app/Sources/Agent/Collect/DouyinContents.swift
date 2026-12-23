import Foundation
import Shared

// 每条抖音作品交给资料库的那一份（Contents，抖音这条线第 02 张）：内容.md 给 AI 读。开头两条横线夹住来源、作者、发布、保存、链接、话题
// （没有的不写那一行）；下面是标题、文字（作者写的原样，标题和文字开头一样的不写两遍）、封面和视频，最后是评论（回复缩进在被回复的下面，作者自己回的标「作者」）。
// 封面是 图片/1.webp（原地址两周就失效，不管设置勾没勾都下，Contents.File.always），视频是 视频/2.mp4（只带视频编号的地址；下不下照设置「下载媒体」，第 03 张接）。
// 转好的视频文字（视频转文字第 07 张）是这条的正文：写在视频下面、评论上面（「视频文字」一节，Transcripts.markdown），也进两种搜索。
// 图文作品（第 06 张）：图按先后存 图片/1.webp、2.webp……（原地址带签名、一个月左右失效，不管设置都下），开头多一行「音乐」（有背景音乐的）。
// 图里会动的那一段（实况图，小红书这条线第 07 张）接在全部图后面存 视频/，照设置下（LivePhotos）。
// md 里写相对路径，不在本机的由资料库换成原地址（Source.remoteUntilStored）。
// 列表那张卡片：封面（带宽高）、时长、点赞数和评论数；图文作品是第一张图、几张图（窗口照视频卡片画、角上标 1/几）。
// 这份由后台生成，收下、重新抓取时重写，手改会被覆盖。
enum DouyinContents {
    static let cover = "1.webp"
    static let video = "2.mp4"

    static func render(_ aweme: DouyinAweme, saved: Date, timeZone: TimeZone, annotations: Annotations = .none) throws(Rejection) -> Contents {
        let shown = try media(aweme)
        var lines = ["---", "来源: " + Source.douyin.folder, "作者: \(FrontMatter.quoted(aweme.authorName))",
                     "发布: \(LocalTime.minute(aweme.published, timeZone))", "保存: \(LocalTime.minute(saved, timeZone))", "链接: \(aweme.url)"]
        if !aweme.topics.isEmpty { lines.append("话题: \(FrontMatter.quoted(aweme.topics.joined(separator: "、")))") }
        if !aweme.music.isEmpty { lines.append("音乐: \(FrontMatter.quoted(aweme.music))") }
        lines.append("---")
        if !aweme.title.isEmpty { lines += ["", "# " + HTMLToMarkdown.escaped(aweme.title)] }
        let rest = aweme.summary
        if !rest.isEmpty { lines += [""] + rest.components(separatedBy: "\n").map(HTMLToMarkdown.plainLine) }
        let files = shown.files
        lines += [""] + shown.lines
        let videos = aweme.video.map { [$0.url] } ?? []
        let transcripts = annotations.transcripts
        let transcribed = transcripts.markdown(videos: videos)
        if !transcribed.isEmpty { lines += [""] + transcribed }
        if !aweme.comments.isEmpty {
            lines += ["", "## 评论", ""]
            for comment in aweme.comments { lines += self.comment(comment, depth: 0, timeZone: timeZone) }
        }
        var contents = Contents(text: lines.joined(separator: "\n") + "\n", files: files)
        let stats = WindowAPI.Stats(replies: aweme.commentCount.map(Int64.init), reposts: aweme.shares.map(Int64.init),
                                    likes: aweme.likes.map(Int64.init), views: nil)
        let first = shown.card
        contents.preview = ListPreview(authorName: aweme.authorName, media: [.init(name: files[0].name, kind: aweme.isPhotos ? .image : .video,
                                                                                   width: first.width, height: first.height)], stats: stats)
        contents.preview?.duration = aweme.video?.seconds
        if aweme.isPhotos { contents.preview?.noteCount = aweme.images.count }
        contents.avatars = aweme.avatar.map { [Contents.Avatar(authorId: aweme.authorId, url: $0)] } ?? []
        // 关键词搜索：作者、文字（标题、话题都在里面）、视频文字；按意思搜：文字一块、视频文字一块，评论另算，
        // 视频的封面不单独算（下了的视频截帧算），图文作品的图一张张算
        contents.search = ([aweme.authorName, aweme.text.contains(aweme.title) ? "" : aweme.title, aweme.text] + transcripts.searchText(videos: videos))
            .filter { !$0.isEmpty }.joined(separator: "\n")
        let said = flattened(aweme.comments).map(\.text).filter { !$0.isEmpty }
        let body = [[aweme.title, rest].filter { !$0.isEmpty }.joined(separator: "\n")] + transcripts.passages(videos: videos)
        contents.passages = Passages.make(body: body, comments: said) + Passages.media(files)
        return contents
    }

    /// 这条存哪几个文件、md 里怎么写、卡片用哪张图：视频是封面和视频，图文作品是一张张图（都不管设置先下，原地址会失效）和图里会动的那几段
    static func media(_ aweme: DouyinAweme) throws(Rejection) -> (files: [Contents.File], lines: [String], card: DouyinAweme.Image) {
        if aweme.isPhotos {
            guard aweme.images.count == aweme.photoCount, let first = aweme.images.first else {
                throw .badRequest("这条抖音图文作品有图没读到，请刷新页面后重试")
            }
            let images = aweme.images.enumerated().map { index, image in
                Contents.File(name: "\(index + 1).webp", url: image.url, kind: .image, listed: index == 0, always: true)
            }
            let laid = LivePhotos.lay(images, lives: aweme.images.map(\.live))
            return (laid.files, laid.lines, first)
        }
        guard let video = aweme.video else { throw .badRequest("这条抖音作品没有读到视频，请刷新页面后重试") }
        guard let poster = aweme.cover else { throw .badRequest("这条抖音作品没有读到封面，请刷新页面后重试") }
        let files = [Contents.File(name: cover, url: poster.url, kind: .image, listed: true, poster: true, always: true),
                     Contents.File(name: Self.video, url: video.url, kind: .video, estimate: video.bytes)]
        return (files, ["![视频封面](图片/\(cover))", "![视频](视频/\(Self.video))"], poster)
    }

    /// 评论连回复按页面上的先后排成一串
    static func flattened(_ comments: [DouyinAweme.Comment]) -> [DouyinAweme.Comment] {
        comments.flatMap { [$0] + flattened($0.replies) }
    }

    /// 评论下面那一行：「2026-12-15 湖南」，读不出的不写
    static func when(_ comment: DouyinAweme.Comment, timeZone: TimeZone) -> String {
        [comment.time.map { LocalTime.day($0, timeZone) } ?? "", comment.location].filter { !$0.isEmpty }.joined(separator: " ")
    }

    private static func comment(_ comment: DouyinAweme.Comment, depth: Int, timeZone: TimeZone) -> [String] {
        let indent = String(repeating: "  ", count: depth)
        let name = (comment.name.isEmpty ? "抖音用户" : comment.name) + (comment.byAuthor ? "（作者）" : "")
        let time = when(comment, timeZone: timeZone)
        var lines = [indent + "- **\(HTMLToMarkdown.escaped(name))**" + (time.isEmpty ? "" : " · " + time)]
        lines += comment.text.components(separatedBy: "\n").filter { !$0.isEmpty }.map { indent + "  " + HTMLToMarkdown.plainLine($0) }
        return lines + comment.replies.flatMap { self.comment($0, depth: depth + 1, timeZone: timeZone) }
    }
}
