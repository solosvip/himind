import Foundation
import Shared

// 每个 YouTube 视频交给资料库的那一份（Contents，YouTube这条线第 03 张）：内容.md 给 AI 读。开头两条横线夹住来源、频道、发布、保存、时长、链接；
// 下面是标题、封面和视频（视频不下到资料库，md 里写视频页的地址：Obsidian 认它、直接嵌着放）、简介、章节（点时间跳到视频那一秒）、
// 视频文字（字幕存进 .视频文字.json 以后照视频转文字那一套写「视频文字」一节，Transcripts.markdown）、评论（回复缩进在被回复的下面，频道主回的标「频道主」，
// 页面上没展开的回复写一句还有几条）、译文（翻过的标题、简介、评论，YouTubeTranslation）。
// 封面 图片/1.webp 不管设置都下（视频没了封面也留着）。视频不算要下载的文件（YouTube 这个来源不下视频，12-16 用户定）：
// 列进去的话「下载」「从备份恢复」会把视频页当视频去下；视频文字、整理、翻译照视频页的地址认（SourceAdapter.speechVideos）。
// 列表那一行：标题、简介开头一段、封面当缩略图（带时长）、播放数和点赞数。
// 这份由后台生成，收下、重新抓取时重写，手改会被覆盖。
enum YouTubeContents {
    static let summaryLength = 120
    static let coverName = "1.webp"
    /// 视频本来就没有字幕（插件看了播放器那份，一条字幕也没有）：视频文字那一节写这句，详情里也照写
    static let noCaptions = "这个视频没有字幕。"

    /// 内容.md 里嵌视频的那一行（Obsidian 认视频页的地址、直接嵌着放）；导出时换成本地的那份（OnlineVideo）
    static func videoLine(_ target: String) -> String { "![视频](\(target))" }

    static func render(_ video: YouTubeVideo, saved: Date, timeZone: TimeZone, annotations: Annotations = .none) -> Contents {
        var lines = ["---", "来源: " + Source.youtube.folder, "频道: \(FrontMatter.quoted(channelName(video)))",
                     "发布: \(LocalTime.minute(video.published, timeZone))", "保存: \(LocalTime.minute(saved, timeZone))"]
        if let seconds = video.seconds { lines.append("时长: " + Transcripts.stamp(Double(seconds))) }
        lines += ["链接: \(video.url)", "---", "", "# " + HTMLToMarkdown.escaped(video.title), ""]
        let files = files(video)
        if video.thumbnail != nil { lines += ["![视频封面](图片/\(coverName))", ""] }
        lines.append(videoLine(video.url))
        let description = paragraphs(video.description)
        if !description.isEmpty { lines += [""] + description }
        if !video.chapters.isEmpty {
            lines += ["", "## 章节", ""]
            lines += video.chapters.map { "- [\(Transcripts.stamp(Double($0.start)))](\(video.url)&t=\($0.start)s) " + HTMLToMarkdown.escaped($0.title) }
        }
        let videos = [video.url]
        let transcripts = annotations.transcripts
        let transcribed = transcripts.markdown(videos: videos)
        if !transcribed.isEmpty {
            lines += [""] + transcribed
        } else if video.hasCaptions == false {
            lines += ["", "## 视频文字", "", noCaptions]
        }
        let comments = video.comments.map { comment($0) }
        if !comments.isEmpty {
            lines += ["", "## 评论", ""]
            for comment in comments { lines += comment.lines }
        }
        lines += YouTubeTranslation.markdown(video, annotations.translations)
        var contents = Contents(text: lines.joined(separator: "\n") + "\n", files: files)
        let stats = WindowAPI.Stats(replies: nil, reposts: nil, likes: video.likes.map(Int64.init), views: video.views.map(Int64.init))
        let thumb = video.thumbnail == nil ? [] : [ListPreview.Medium(name: coverName, kind: .video, width: video.width, height: video.height)]
        let summary = lead(YouTubeTranslation.summary(video, annotations.translations) ?? video.description) ?? ""
        contents.preview = ListPreview(authorName: channelName(video), media: thumb, stats: stats, summary: summary, place: nil)
        contents.preview?.duration = video.seconds
        contents.avatars = avatars(video)
        contents.translatedLead = YouTubeTranslation.lead(video, annotations.translations)
        // 关键词搜索：频道、标题、简介、章节、视频文字；评论和推文一样不算。按意思搜：标题连简介一块，视频文字一块，评论另算
        let searched = [channelName(video), video.handle, video.title, video.description] + video.chapters.map(\.title)
            + transcripts.searchText(videos: videos) + YouTubeTranslation.searchText(video, annotations.translations)
        contents.search = searched.filter { !$0.isEmpty }.joined(separator: "\n")
        let said = comments.flatMap(\.plain).filter { !$0.isEmpty }
        let text = [[video.title, video.description].filter { !$0.isEmpty }.joined(separator: "\n")] + transcripts.passages(videos: videos)
        contents.passages = Passages.make(body: text, comments: said) + Passages.media(files)
        return contents
    }

    /// 只有封面（列表的缩略图，不管设置都下）；没读到封面是空的
    static func files(_ video: YouTubeVideo) -> [Contents.File] {
        video.thumbnail.map { [Contents.File(name: coverName, url: $0, kind: .image, listed: true, poster: true, always: true)] } ?? []
    }

    /// 频道的名字：读不到名字的写 @handle
    static func channelName(_ video: YouTubeVideo) -> String {
        video.channel.isEmpty ? (video.handle.isEmpty ? "YouTube 频道" : "@" + video.handle) : video.channel
    }

    /// 简介照原样一行行写（转义 Markdown 记号，网址照留着）；空行留一个
    private static func paragraphs(_ text: String) -> [String] {
        var lines: [String] = []
        for line in text.components(separatedBy: .newlines).map({ $0.trimmingCharacters(in: .whitespaces) }) {
            if line.isEmpty { if lines.last?.isEmpty == false { lines.append("") } } else { lines.append(HTMLToMarkdown.plainLine(line)) }
        }
        while lines.last?.isEmpty == true { lines.removeLast() }
        return lines
    }

    /// 评论名字后面那段：「1个月前 · 130 赞」，读不出的、没人点赞的不写（YouTube 页面上也不写 0）
    static func when(_ comment: YouTubeVideo.Comment) -> String {
        [comment.published, comment.likes.flatMap { $0 > 0 ? "\($0) 赞" : nil } ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private static func comment(_ comment: YouTubeVideo.Comment, depth: Int = 0) -> (lines: [String], plain: [String]) {
        let indent = String(repeating: "  ", count: depth)
        let name = (comment.author.isEmpty ? "YouTube 用户" : comment.author) + (comment.byOwner ? "（频道主）" : "")
        let time = when(comment)
        var lines = [indent + "- **\(HTMLToMarkdown.escaped(name))**" + (time.isEmpty ? "" : " · " + time)]
        lines += comment.text.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            .map { indent + "  " + HTMLToMarkdown.plainLine($0) }
        var plain = [comment.text]
        for reply in comment.replies {
            let one = self.comment(reply, depth: depth + 1)
            lines += one.lines
            plain += one.plain
        }
        if comment.more > 0 { lines.append(indent + "  - （还有 \(comment.more) 条回复，存的时候页面上没展开）") }
        return (lines, plain)
    }

    /// 频道和评论里各人的头像（每人一份，按频道编号认）
    private static func avatars(_ video: YouTubeVideo) -> [Contents.Avatar] {
        var seen = Set<String>()
        var found: [Contents.Avatar] = []
        func add(_ id: String, _ url: String?) {
            guard !id.isEmpty, let url, seen.insert(id).inserted else { return }
            found.append(Contents.Avatar(authorId: id, url: url))
        }
        add(video.channelId, video.avatar)
        func walk(_ comments: [YouTubeVideo.Comment]) { for comment in comments { add(comment.channelId, comment.avatar); walk(comment.replies) } }
        walk(video.comments)
        return found
    }

    /// 简介开头一段（几行并成一行），截到 summaryLength 个字；没有字的是 nil
    private static func lead(_ text: String) -> String? {
        let line = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " ")
        guard !line.isEmpty else { return nil }
        return line.count > summaryLength ? String(line.prefix(summaryLength)) + "…" : line
    }
}
