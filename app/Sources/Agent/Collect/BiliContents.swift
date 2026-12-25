import Foundation
import Shared

// 每条哔哩哔哩的收藏交给资料库的那一份（Contents，哔哩哔哩这条线第 02 张）：内容.md 给 AI 读。开头两条横线夹住来源、作者、发布、保存、时长、
// 链接、合集、标签、几个数（没有的不写那一行）；视频接着是标题、封面、简介、分集（多于一集才写，标出存的时候在看哪一集，封面上存的不标），
// 图文开头多一行文集，接着是标题（动态常没有）、照页面先后的字和图（小标题、引用、列表、代码、链接照写，BiliParagraphs）；
// 转发的动态再接一节「原动态」（第 11 张，BiliOriginal），两边的字都搜得到。
// 有视频文字的（第 08 张：平台字幕、转写出来的）写一节「视频文字」，存了几集的写第几集。最后是「评论」（第 09 张，BiliComments），
// 里面的图接着前面的往下编号；和抖音一样按意思搜得到，关键词搜索不算。
// 视频封面是 图片/1.webp，不管设置都下；登记了的几集是 视频/1.mp4、3.mp4……（数字是第几集），下不下照设置「下载媒体」（第 06 张）。图文的图按先后存 图片/1.webp、2.webp……照设置「下载媒体」下，第一张（列表卡片）不管设置都下。
// 这份由后台生成，收下、重新抓取时重写，手改会被覆盖。
enum BiliContents {
    static let summaryLength = 120
    static let coverName = "1.webp"
    /// 估一集多大（存以前不知道真的多大）：1080P 的画面加声音一秒大约这么多字节（2026-12-24 量过两条：13 万、35 万）
    static let bytesPerSecond = 250_000

    /// 第几集在 视频/ 里叫什么：数字就是第几集（窗口只认「数字.mp4」，ListImage）
    static func videoName(_ page: Int) -> String { "\(page).mp4" }

    static func render(_ video: BiliVideo, saved: Date, timeZone: TimeZone, transcripts: Transcripts = .none,
                       comments: BiliComments = .none) -> Contents {
        var lines = head(author: video.authorName, published: video.published, saved: saved, timeZone: timeZone)
        if let seconds = video.seconds { lines.append("时长: " + Transcripts.stamp(Double(seconds))) }
        lines.append("链接: \(video.url)")
        if let collection = video.collection { lines.append("合集: \(FrontMatter.quoted(collection))") }
        if !video.tags.isEmpty { lines.append("标签: \(FrontMatter.quoted(video.tags.joined(separator: "、")))") }
        let stat = video.stat
        lines += numbers([("播放", stat.views), ("点赞", stat.likes), ("投币", stat.coins), ("收藏", stat.favorites)])
        lines += ["---", "", "# " + HTMLToMarkdown.escaped(video.title)]
        var files = video.cover.map { [Contents.File(name: coverName, url: $0, kind: .image, listed: true, poster: true, always: true)] } ?? []
        if video.cover != nil { lines += ["", "![视频封面](图片/\(coverName))"] }
        for page in video.filed {
            let part = video.parts.first { $0.page == page }
            let seconds = part?.seconds ?? (video.parts.count > 1 ? nil : video.seconds)
            files.append(Contents.File(name: videoName(page), url: BiliPart(id: video.id, page: page).address, kind: .video,
                                       estimate: seconds.map { Int64($0 * bytesPerSecond) }))
            let label = video.parts.count > 1 ? "视频 P\(page)" : "视频"
            lines += ["", "![\(label)](视频/\(videoName(page)))"]
        }
        let description = paragraphs(video.description)
        if !description.isEmpty { lines += [""] + description }
        if video.parts.count > 1 {
            lines += ["", "## 分集", ""]
            lines += video.parts.map { part in
                let time = part.seconds.map { " " + Transcripts.stamp(Double($0)) } ?? ""
                let watching = part.page == video.page ? "（存的时候在看）" : ""
                return "\(part.page). [\(HTMLToMarkdown.escaped(part.title))](\(video.url(page: part.page)))" + time + watching
            }
        }
        let videos = video.filed.map { BiliPart(id: video.id, page: $0).address }
        let titles = Dictionary(uniqueKeysWithValues: video.filed.map { page in
            let title = video.parts.first { $0.page == page }?.title ?? ""
            return (BiliPart(id: video.id, page: page).address, HTMLToMarkdown.escaped("P\(page) \(title)").trimmingCharacters(in: .whitespaces))
        })
        let transcribed = transcripts.markdown(videos: videos, titles: titles)
        if !transcribed.isEmpty { lines += [""] + transcribed }
        // 封面是 1.webp
        let said = comments.markdown(from: 2, timeZone: timeZone)
        lines += said.lines
        files += said.files
        var contents = Contents(text: lines.joined(separator: "\n") + "\n", files: files)
        let stats = WindowAPI.Stats(replies: stat.replies.map(Int64.init), reposts: stat.shares.map(Int64.init),
                                    likes: stat.likes.map(Int64.init), views: stat.views.map(Int64.init))
        let thumb = video.cover == nil ? [] : [ListPreview.Medium(name: coverName, kind: .video, width: video.width, height: video.height)]
        contents.preview = ListPreview(authorName: video.authorName, media: thumb, stats: stats, summary: lead(video.description) ?? "")
        contents.preview?.duration = video.seconds
        contents.avatars = avatars(video.authorId, video.avatar)
        // 关键词搜索：UP 主、标题、简介、标签、合集、各集的名字、视频文字。按意思搜：标题连简介一块，每集的文字各一块
        let names = video.parts.count > 1 ? video.parts.map(\.title) : []
        contents.search = ([video.authorName, video.title, video.description, video.collection ?? ""] + video.tags + names
            + transcripts.searchText(videos: videos))
            .filter { !$0.isEmpty }.joined(separator: "\n")
        let body = [video.title, video.description].filter { !$0.isEmpty }.joined(separator: "\n")
        contents.passages = Passages.make(body: [body] + transcripts.passages(videos: videos), comments: comments.everyone.map(\.text)) + Passages.media(files)
        return contents
    }

    static func render(_ opus: BiliOpus, saved: Date, timeZone: TimeZone, comments: BiliComments = .none) -> Contents {
        var lines = head(author: opus.authorName, published: opus.published, saved: saved, timeZone: timeZone)
        lines.append("链接: \(opus.url)")
        if let collection = opus.collection { lines.append("文集: \(FrontMatter.quoted(collection))") }
        if !opus.tags.isEmpty { lines.append("标签: \(FrontMatter.quoted(opus.tags.joined(separator: "、")))") }
        lines += numbers([("点赞", opus.likes), ("投币", opus.coins), ("收藏", opus.favorites)])
        lines.append("---")
        if !opus.title.isEmpty { lines += ["", "# " + HTMLToMarkdown.escaped(opus.title)] }
        var files: [Contents.File] = [], first: [ListPreview.Medium] = []
        func add(_ url: String, width: Int, height: Int, label: String? = nil) -> String {
            let name = "\(files.count + 1).webp"
            if files.isEmpty { first = [ListPreview.Medium(name: name, kind: .image, width: width, height: height)] }
            files.append(Contents.File(name: name, url: url, kind: .image, listed: files.isEmpty, always: files.isEmpty))
            return "![\(label ?? "图片 \(files.count)")](图片/\(name))"
        }
        lines += BiliParagraphs.markdown(opus.pieces) { add($0.url, width: $0.width, height: $0.height) }
        if let original = opus.original {
            lines += original.markdown(timeZone: timeZone) { picture in
                switch picture {
                case .image(let image): add(image.url, width: image.width, height: image.height)
                case .cover(let url, let isVideo):
                    add(url, width: BiliOriginal.Card.size.width, height: BiliOriginal.Card.size.height, label: isVideo ? "视频封面" : "封面")
                }
            }
        }
        // 没有图的动态也记 0 张：列表照它当图文画，点开是图文那一页
        let shown = files.count
        let said = comments.markdown(from: files.count + 1, timeZone: timeZone)
        lines += said.lines
        files += said.files
        var contents = Contents(text: lines.joined(separator: "\n") + "\n", files: files)
        let stats = WindowAPI.Stats(replies: opus.comments.map(Int64.init), reposts: opus.forwards.map(Int64.init),
                                    likes: opus.likes.map(Int64.init), views: nil)
        contents.preview = ListPreview(authorName: opus.authorName, media: first, stats: stats)
        contents.preview?.noteCount = shown
        let post = opus.original?.post
        contents.avatars = avatars(opus.authorId, opus.avatar)
        contents.search = ([opus.authorName, opus.title, opus.text, opus.collection ?? ""] + opus.tags + (post?.words ?? []))
            .filter { !$0.isEmpty }.joined(separator: "\n")
        let body = [opus.title, opus.text].filter { !$0.isEmpty }.joined(separator: "\n")
        let quoted = post?.words.joined(separator: "\n") ?? ""
        contents.passages = Passages.make(body: [body, quoted].filter { !$0.isEmpty }, comments: comments.everyone.map(\.text))
            + Passages.media(files)
        return contents
    }

    private static func head(author: String, published: Date, saved: Date, timeZone: TimeZone) -> [String] {
        ["---", "来源: " + Source.bili.folder, "作者: \(FrontMatter.quoted(author))",
         "发布: \(LocalTime.minute(published, timeZone))", "保存: \(LocalTime.minute(saved, timeZone))"]
    }

    /// 「数据: 播放 3 · 点赞 2」那一行；一个都读不出就不写
    private static func numbers(_ pairs: [(String, Int?)]) -> [String] {
        let known = pairs.compactMap { name, count in count.map { "\(name) \($0)" } }
        return known.isEmpty ? [] : ["数据: " + known.joined(separator: " · ")]
    }

    private static func avatars(_ author: String, _ url: String?) -> [Contents.Avatar] {
        url.map { [Contents.Avatar(authorId: author, url: $0)] } ?? []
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

    /// 简介开头一段（几行并成一行），截到 summaryLength 个字；没有字的是 nil
    private static func lead(_ text: String) -> String? {
        let line = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " ")
        guard !line.isEmpty else { return nil }
        return line.count > summaryLength ? String(line.prefix(summaryLength)) + "…" : line
    }
}
