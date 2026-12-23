import Foundation
import Shared

// 每条 X 收藏的 内容.md：给 AI 读（规格「资料库」）。开头两条横线夹住来源、链接、作者、发布、保存；
// 下面依次是全文、图片、引用、推文串，最后是评论，回复缩进在被回复的下面。
// 图片按在 md 里出现的顺序编号（图片/1.webp、2.webp……，动图是 .mp4，视频存封面），md 里写相对路径，资料库整个挪走照样指得对。
// 编号和要下载的文件是同一趟写出来的（Contents.files），下载图片照它存，两边不会对不上。
// 翻过的推文（第 23 张工单）在「## 译文」一节，按原文的顺序（XTranslation.markdown）；转好的视频文字（视频转文字第 01 张）在最后「## 视频文字」一节，
// 按视频在 md 里出现的顺序标第几个视频（Transcripts.markdown）。
// 阅读状态、星标、分类不写进来；这份由后台生成，收下、重新抓取时重写，手改会被覆盖。
enum XMarkdown {
    static func render(_ conversation: XThread, saved: Date, timeZone: TimeZone, annotations: Annotations = .none) -> Contents {
        var writer = Writer(timeZone: timeZone)
        let root = conversation.root
        writer.add("---")
        writer.add("来源: X")
        writer.add("链接: \(root.url)")
        writer.add("作者: \(FrontMatter.quoted(writer.who(root)))")
        writer.add("发布: \(writer.time(root.published))")
        writer.add("保存: \(writer.time(saved))")
        writer.add("---")
        writer.gap()
        writer.listing = true  // 第一条（连同它引用的）是列表里显示的那部分
        writer.previewing = true
        writer.body(root, indent: "", spaced: true)
        writer.listing = false
        writer.previewing = false
        if !conversation.thread.isEmpty {
            let count = conversation.thread.count + 1
            writer.gap()
            writer.add("## 推文串（共 \(count) 条，上面是第 1 条）")
            for (index, tweet) in conversation.thread.enumerated() {
                writer.gap()
                writer.add("**\(index + 2)/\(count)**" + writer.when(tweet))
                writer.gap()
                writer.body(tweet, indent: "", spaced: true)
            }
        }
        if !conversation.comments.isEmpty {
            writer.gap()
            writer.add("## 评论")
            writer.gap()
            writer.commenting = true
            for comment in conversation.comments { writer.comment(comment, depth: 0) }
            writer.commenting = false
        }
        for line in XTranslation.markdown(conversation, annotations.translations, timeZone: timeZone) { writer.add(line) }
        let transcribed = annotations.transcripts.markdown(videos: writer.files.filter { $0.kind == .video }.map(\.url))
        if !transcribed.isEmpty {
            writer.gap()
            for line in transcribed { writer.add(line) }
        }
        return Contents(text: writer.lines.joined(separator: "\n") + "\n", files: writer.files,
                        preview: ListPreview(authorName: root.name.isEmpty ? root.handle : root.name,
                                             media: writer.preview, stats: root.stats))
    }

    private struct Writer {
        let timeZone: TimeZone
        var lines: [String] = []
        var files: [Contents.File] = []
        /// 正在写的是不是列表里显示的那部分；那部分的图要缩略图
        var listing = false
        /// 列表这一段只接第一条自身的媒体，引用的图以后在详情里接。
        var previewing = false
        /// 正在写评论区：这里的图片、视频记成评论里的（语义搜索标成评论，搜索第 07 张）
        var commenting = false
        var preview: [ListPreview.Medium] = []

        /// 行尾的空格去掉：缩进里的空行就成了真空行，引用里的空行成了「>」
        mutating func add(_ line: String) {
            var line = Substring(line)
            while line.last == " " { line.removeLast() }
            lines.append(String(line))
        }

        /// 多行字：第一行前面加 first，其余加 rest（列表项接着的行要多缩进两格）
        mutating func add(lines text: String, first: String, rest: String) {
            guard !text.isEmpty else { return }
            for (index, line) in text.components(separatedBy: "\n").enumerated() { add((index == 0 ? first : rest) + line) }
        }

        /// 段与段之间空一行，不连着空两行；在引用里空的那行是「>」，不打断引用
        mutating func gap(_ indent: String = "") {
            add(indent)
            if lines.count > 1, lines[lines.count - 2] == lines[lines.count - 1] || lines[lines.count - 2].isEmpty { lines.removeLast() }
        }

        func who(_ tweet: XTweet) -> String { tweet.byline }

        func time(_ date: Date?) -> String { date.map { LocalTime.minute($0, timeZone) } ?? "" }

        /// 「 · 发布时间」，读不出时间就不写
        func when(_ tweet: XTweet) -> String {
            let time = time(tweet.published)
            return time.isEmpty ? "" : " · " + time
        }

        /// 一条推文的正文（长文是标题、封面和全文）、图片、引用。indent 是评论、引用里每行前面的缩进；
        /// spaced：段与段之间空一行（第一条、推文串）；评论里不空，一条评论的几样紧挨着
        mutating func body(_ tweet: XTweet, indent: String, spaced: Bool) {
            let start = lines.count
            if let article = tweet.article {
                self.article(article, indent: indent)
                // 只抓到开头的长文（首页上的）没有正文，留着推文里的链接让 AI 去原文看
                if article.blocks.isEmpty, !tweet.text.isEmpty { gap(indent); add(lines: tweet.text, first: indent, rest: indent) }
            } else {
                add(lines: tweet.text, first: indent, rest: indent)
            }
            let media = tweet.media
            if !media.isEmpty {
                if spaced, lines.count > start { gap(indent) }
                for item in media { add(media: item, indent: indent) }
            }
            if let quote = tweet.quote {
                previewing = false
                if spaced, lines.count > start { gap(indent) }
                add(indent + "> 引用 " + who(quote) + when(quote))
                add(indent + ">")
                body(quote, indent: indent + "> ", spaced: spaced)
            }
        }

        mutating func comment(_ comment: XThread.Comment, depth: Int) {
            let bullet = String(repeating: "  ", count: depth)
            add(bullet + "- **\(who(comment.tweet))**" + when(comment.tweet))
            body(comment.tweet, indent: bullet + "  ", spaced: false)
            for reply in comment.replies { self.comment(reply, depth: depth + 1) }
        }

        /// 长文段落多，在评论、引用里也一段空一行（不然紧跟在一段字后面的 --- 会把那段变成标题）；同一个列表里的几项挨着写
        private mutating func article(_ article: XArticle, indent: String) {
            add(indent + "# " + article.title.replacingOccurrences(of: "\n", with: " "))
            if let cover = article.cover {
                gap(indent)
                add(media: cover, indent: indent)
            }
            // 列表里的长文只显示标题和封面，正文里的插图不用缩略图
            let listing = self.listing
            let previewing = self.previewing
            self.listing = false
            self.previewing = false
            defer { self.listing = listing; self.previewing = previewing }
            var previous: XArticle.Block?
            var number = 0
            for block in article.blocks {
                if !Self.sameList(previous, block) { gap(indent) }
                previous = block
                switch block {
                case .paragraph(let text): add(lines: text, first: indent, rest: indent)
                case .heading(let level, let text): add(indent + String(repeating: "#", count: level + 1) + " " + text.replacingOccurrences(of: "\n", with: " "))
                case .bullet(let text): add(lines: text, first: indent + "- ", rest: indent + "  ")
                case .numbered(let text):
                    number += 1
                    add(lines: text, first: indent + "\(number). ", rest: indent + String(repeating: " ", count: "\(number). ".count))
                case .quote(let text): add(lines: text, first: indent + "> ", rest: indent + "> ")
                case .code(let text): add(indent + "```"); add(lines: text, first: indent, rest: indent); add(indent + "```")
                case .markdown(let text): add(lines: text, first: indent, rest: indent)
                case .media(let media): add(media: media, indent: indent)
                case .tweet(let url): add(indent + "[嵌入的推文](\(url))")
                case .divider: add(indent + "---")
                }
                if case .numbered = block {} else { number = 0 }
            }
        }

        private static func sameList(_ previous: XArticle.Block?, _ block: XArticle.Block) -> Bool {
            switch (previous, block) {
            case (.bullet, .bullet), (.numbered, .numbered): true
            default: false
            }
        }

        /// md 里引用这个媒体的那几行。要下载的（图片、动图、视频封面、视频）在这里编下一个号、记进 files；
        /// 视频再写一行去 X 上看的链接。视频本身（媒体下载第 03 张）存在 视频/，挑最接近 720p 的那档；
        /// X 没给各档地址的（只有封面的旧数据、长文里的视频）只有封面和链接
        private mutating func add(media: XMedia, indent: String) {
            switch media.kind {
            case .photo:
                add(indent + "![](图片/\(file(url: media.url, kind: .image, extension: "webp", media: media, shown: .image)))")
            case .gif:
                add(indent + "![动图](图片/\(file(url: media.url, kind: .clip, extension: "mp4", media: media, shown: .clip)))")
            case .video:
                if let poster = media.poster { add(indent + "![视频封面](图片/\(file(url: poster, kind: .image, extension: "webp", media: media, shown: .video)))") }
                if let variant = media.preferred {
                    let name = file(url: variant.url, kind: .video, extension: "mp4", media: media, shown: nil, estimate: variant.bytes(duration: media.duration))
                    add(indent + "![视频](视频/\(name))")
                }
                add(indent + "[视频（在 X 上看）](\(media.url))")
            }
        }

        /// 编下一个号，返回文件名。shown：列表里照哪种画（视频本身不进列表，列表画它的封面）
        private mutating func file(url: String, kind: Contents.File.Kind, extension fileExtension: String, media: XMedia,
                                   shown: WindowAPI.Media.Kind?, estimate: Int64? = nil) -> String {
            let name = "\(files.count + 1).\(fileExtension)"
            let remote: String? = switch kind {
            case .image: XMedia.small(url)
            case .clip: media.poster.map(XMedia.small)
            case .video: nil
            }
            files.append(Contents.File(name: name, url: url, kind: kind, listed: listing && shown != nil, preview: remote == url ? nil : remote, estimate: estimate,
                                       comment: commenting, poster: kind == .image && shown == .video))
            if let shown, previewing, preview.count < ListPreview.mostMedia {
                preview.append(.init(name: name, kind: shown, width: media.width, height: media.height))
            }
            return name
        }
    }
}
