import Foundation
import Shared

// X 收藏的详情（Shared 的 ItemDetail，第 1 段第 10 张工单）：照 .原始数据.json 现算，对话怎么分照 XThread，和 内容.md 是同一回事。
// 图片的编号是写 内容.md 时编的（XMarkdown，Contents.files）：这里按下载地址对上编号，不自己再数一遍，两边不会对不上。
// 同一张图在对话里出现两次（两条都引用了同一条推文）时编号不同、下的是同一张，用先出现的那个号。
enum XDetail {
    static func detail(_ conversation: XThread, files: [Contents.File], lookup: DetailLookup) -> DetailParts {
        var names: [String: String] = [:]
        for file in files where names[file.url] == nil { names[file.url] = file.name }
        let maker = Maker(names: names, numbers: Transcripts.numbers(files.filter { $0.kind == .video }.map(\.url)), lookup: lookup)
        let author = conversation.root.authorId
        func comment(_ node: XThread.Comment) -> ItemDetail.Comment {
            ItemDetail.Comment(post: maker.post(node.tweet), byAuthor: !author.isEmpty && node.tweet.authorId == author,
                               replies: node.replies.map(comment))
        }
        return DetailParts(root: maker.post(conversation.root), thread: conversation.thread.map(maker.post), comments: conversation.comments.map(comment))
    }

    /// 这段对话里所有的视频（推文、引用的推文、长文里的），另下一档时照它找是哪个（媒体下载第 03 张）
    /// includingComments 是 false 时只要这条自己的（第一条、推文串和它们引用的；视频转文字第 04 张「下载完马上转」只转这些）
    static func videos(in conversation: XThread, includingComments: Bool = true) -> [XMedia] {
        posts(in: conversation, includingComments: includingComments).flatMap(media(of:)).filter { $0.kind == .video }
    }

    /// 这段对话里的推文，每条后面跟着它引用的；videos 照它找视频，整理视频文字时照它找视频在哪条推文里（视频转文字第 06 张）
    static func posts(in conversation: XThread, includingComments: Bool = true) -> [XTweet] {
        func comments(_ node: XThread.Comment) -> [XTweet] { [node.tweet] + node.replies.flatMap(comments) }
        let own = [conversation.root] + conversation.thread + (includingComments ? conversation.comments.flatMap(comments) : [])
        return own.flatMap { [$0] + ($0.quote.map { [$0] } ?? []) }
    }

    /// 这条推文自己的媒体：贴的、长文里的（引用的那条另算）
    static func media(of tweet: XTweet) -> [XMedia] {
        tweet.media + (tweet.article?.blocks.compactMap { if case .media(let media) = $0 { media } else { nil } } ?? [])
    }

    /// 视频能挑的各档，从小到大；同样几 p 的只留码率高的那个，读不出画面大小的不列（没法写几 p）
    static func qualities(_ media: XMedia) -> [XMedia.Variant] {
        var best: [Int: XMedia.Variant] = [:]
        for variant in media.variants where variant.lines > 0 && variant.bitrate >= (best[variant.lines]?.bitrate ?? 0) { best[variant.lines] = variant }
        return best.values.sorted { $0.lines < $1.lines }
    }

    private struct Maker {
        let names: [String: String]
        /// 第几个视频（按地址，和 内容.md「视频文字」一节标的一样；只有一个视频是空的）
        let numbers: [String: Int]
        let lookup: DetailLookup

        func post(_ tweet: XTweet) -> ItemDetail.Post {
            ItemDetail.Post(id: tweet.id, url: tweet.url, authorHandle: tweet.handle, authorName: tweet.name.isEmpty ? tweet.handle : tweet.name,
                            avatar: lookup.avatars[tweet.authorId], text: tweet.text, publishedAt: tweet.published, stats: tweet.stats,
                            media: tweet.media.map(medium), quote: tweet.quote.map { [post($0)] } ?? [], article: tweet.article.map(article),
                            translatable: XTranslation.translatable(tweet) ? true : nil,
                            translation: lookup.translation(tweet.id) { XTranslation.translatable(tweet) ? XTranslation.unit(tweet) : nil })
        }

        func medium(_ media: XMedia) -> ItemDetail.Medium {
            let kind: ItemDetail.Medium.Kind = switch media.kind {
            case .photo: .image
            case .gif: .clip
            case .video: .video
            }
            // 视频下的是封面；封面也没有的视频只剩一个去 X 上看的链接
            let download = media.kind == .video ? media.poster : media.url
            let name = download.flatMap { names[$0] }
            let file = name.flatMap { lookup.files[$0] }
            return ItemDetail.Medium(kind: kind, width: media.width, height: media.height, src: file?.src, state: file?.state ?? .pending,
                                     error: file?.error, link: media.kind == .video ? media.url : nil, video: video(media), file: name)
        }

        /// 视频本身（媒体下载第 03 张）：存在 视频/ 的那个文件（按自动下的那档的地址对上编号）、现在是哪一档、X 给了哪几档。
        /// 用户刚挑了一档、还没下好：在下、没下成照挑的那档写，放的照旧是原来那份
        func video(_ media: XMedia) -> ItemDetail.Medium.Video? {
            guard media.kind == .video, let preferred = media.preferred, let name = names[preferred.url] else { return nil }
            let file = lookup.files[name]
            let current = file?.url.flatMap { url in media.variants.first { $0.url == url } } ?? preferred
            let picked = file?.pick.flatMap { url in media.variants.first { $0.url == url } }
            let state: ItemDetail.Medium.State = picked == nil ? file?.state ?? .pending : file?.pickError == nil ? .pending : .failed
            return ItemDetail.Medium.Video(file: name, src: file?.src, state: state, error: picked == nil ? file?.error : file?.pickError, lines: (picked ?? current).lines,
                                           qualities: XDetail.qualities(media).map { .init(lines: $0.lines, width: $0.width, height: $0.height, bytes: $0.bytes(duration: media.duration), src: $0.url) },
                                           transcript: lookup.transcript(of: preferred.url), number: numbers[preferred.url])
        }

        func article(_ article: XArticle) -> ItemDetail.Article {
            ItemDetail.Article(title: article.title, cover: article.cover.map(medium), blocks: article.blocks.map(block))
        }

        func block(_ block: XArticle.Block) -> ItemDetail.Block {
            switch block {
            case .paragraph(let text): ItemDetail.Block(kind: .paragraph, text: text)
            case .heading(let level, let text): ItemDetail.Block(kind: .heading, text: text, level: level)
            case .bullet(let text): ItemDetail.Block(kind: .bullet, text: text)
            case .numbered(let text): ItemDetail.Block(kind: .numbered, text: text)
            case .quote(let text): ItemDetail.Block(kind: .quote, text: text)
            case .code(let text): ItemDetail.Block(kind: .code, text: text)
            case .markdown(let text): ItemDetail.Block(kind: .markdown, text: text)
            case .media(let media): ItemDetail.Block(kind: .media, medium: medium(media))
            case .tweet(let url): ItemDetail.Block(kind: .tweet, url: url)
            case .divider: ItemDetail.Block(kind: .divider)
            }
        }
    }
}
