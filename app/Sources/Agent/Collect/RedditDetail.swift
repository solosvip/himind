import Foundation
import Shared

// Reddit 帖子的详情（Shared 的 ItemDetail，Reddit这条线第 02 张）：照 .原始数据.json 现算，和 内容.md 是同一回事。
// 帖子照 X 的长文那样给：标题、一段段原帖（每段是 Markdown，网页用 markdown 模块排；翻译也按段对），版块、帖子标签、赞同比例、链接帖的网址放 reddit 里；
// 评论一层层挂着，每条的字是 Markdown，楼主回的标出来，页面上没展开的回复写几条。头像按用户名查。
// 图（第 03 张）放在帖子的 media 里：存好的给本机那一份，没下的、还在下的给原图地址（i.redd.it 一直取得到，不用等）。
// 视频（第 04 张）接在图后面：封面同上；视频存好的放本机那一份，没下的、在下的、没下成的在线放 HLS（下载记的 DASH 清单播放器放不了），
// 转文字转到哪了按 DASH 清单的地址查（和 speechVideos、内容.md 记的同一个）。
// 外文的帖子、评论标出能翻（RedditTranslation），翻过的带着译文。
enum RedditDetail {
    static func detail(_ post: RedditPost, lookup: DetailLookup) throws -> DetailParts {
        let body = try RedditContents.markdown(post.body)
        let blocks = MarkdownBlocks.split(body.lines).map { ItemDetail.Block(kind: .markdown, text: $0) }
        let article = ItemDetail.Article(title: post.title, cover: nil, blocks: blocks)
        let reddit = ItemDetail.Reddit(board: post.board, flair: post.flair.isEmpty ? nil : post.flair, upvoteRatio: post.upvoteRatio, link: post.link,
                                       crosspost: post.crosspost)
        let stats = WindowAPI.Stats(replies: post.commentCount.map(Int64.init), reposts: nil, likes: post.score.map(Int64.init), views: nil)
        let root = ItemDetail.Post(id: post.id, url: post.url, authorHandle: post.author, authorName: post.author, avatar: lookup.avatars[post.author],
                                   text: "", publishedAt: post.created, stats: stats, media: media(post, lookup), article: article,
                                   translatable: RedditTranslation.translatable(post) ? true : nil,
                                   translation: lookup.translation(post.id) { try? RedditTranslation.units(post, part: TranslateAPI.Request.main).first },
                                   reddit: reddit)
        func comment(_ node: RedditPost.Comment) throws -> ItemDetail.Comment {
            let text = try RedditContents.markdown(node.body).lines.joined(separator: "\n")
            let name = RedditContents.name(node.author)
            let one = ItemDetail.Post(id: node.id, url: post.url + node.id + "/", authorHandle: name, authorName: name,
                                      avatar: node.author.isEmpty ? nil : lookup.avatars[node.author], text: text, publishedAt: node.created,
                                      stats: WindowAPI.Stats(replies: nil, reposts: nil, likes: node.score.map(Int64.init), views: nil), media: [],
                                      translatable: RedditTranslation.translatable(node) ? true : nil,
                                      translation: lookup.translation(node.id) { try? RedditTranslation.units(post, part: node.id).first })
            return ItemDetail.Comment(post: one, byAuthor: node.author == post.author, replies: try node.replies.map(comment),
                                      more: node.more > 0 ? node.more : nil)
        }
        return DetailParts(root: root, comments: try post.comments.map(comment))
    }

    private static func media(_ post: RedditPost, _ lookup: DetailLookup) -> [ItemDetail.Medium] {
        let images = zip(post.images, RedditContents.images(post)).map { image, file in
            let found = lookup.files[file.name]
            return ItemDetail.Medium(kind: .image, width: image.width, height: image.height, src: found?.src ?? image.url, state: found?.state ?? .remote,
                                     error: found?.error, file: file.name)
        }
        // 动图帖（第 08 张）：照推文的动图，没下好时先放页面上那段
        if let gif = post.clip, let moving = RedditContents.gif(post) {
            let found = lookup.files[moving.name]
            return images + [ItemDetail.Medium(kind: .clip, width: gif.width, height: gif.height, src: found?.src ?? gif.url, state: found?.state ?? .remote,
                                               error: found?.error, file: moving.name)]
        }
        guard let video = post.video, let clip = RedditContents.video(post) else { return images }
        let cover = clip.poster.map { lookup.files[$0.name] } ?? nil
        let found = lookup.files[clip.video.name]
        let play: String? = switch found?.state {
        case .done: found?.src
        case .gone: nil
        default: video.play
        }
        let moving = ItemDetail.Medium.Video(file: clip.video.name, src: play, state: found?.state ?? .remote, error: found?.error, lines: video.height,
                                             qualities: [], transcript: lookup.transcript(of: video.manifest))
        return images + [ItemDetail.Medium(kind: .video, width: video.width, height: video.height, src: cover?.src ?? video.poster,
                                           state: cover?.state ?? .pending, error: cover?.error, link: post.url, video: moving, file: clip.poster?.name)]
    }
}
