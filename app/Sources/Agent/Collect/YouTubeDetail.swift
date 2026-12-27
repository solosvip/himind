import Foundation
import Shared

// YouTube 视频的详情（Shared 的 ItemDetail，YouTube这条线第 03 张备好，第 05 张接窗口）：照 .原始数据.json 现算，和 内容.md 是同一回事。
// 视频照长文那样给：标题、简介按空行分段（纯文字段落，不当 Markdown 排：简介里的 * # 是作者打的字）；翻译也按段对（YouTubeTranslation）。
// 视频那一格：封面存好的给本机那一份、没下的给 i.ytimg.com 的地址；视频不下，在线放的地址是视频页（窗口放官方播放器，第 05 张）；
// 视频文字（字幕）转到哪了按视频页的地址查，和 内容.md、.视频文字.json 是同一个。
// 评论一层层挂着，频道主回的标出来，页面上没展开的回复写几条；头像按频道编号查。外文的标题简介、评论标出能翻，翻过的带着译文。
enum YouTubeDetail {
    static func detail(_ video: YouTubeVideo, lookup: DetailLookup) -> DetailParts {
        let blocks = YouTubeTranslation.paragraphs(video.description).map { ItemDetail.Block(kind: .paragraph, text: $0) }
        let article = ItemDetail.Article(title: video.title, cover: nil, blocks: blocks)
        let stats = WindowAPI.Stats(replies: nil, reposts: nil, likes: video.likes.map(Int64.init), views: video.views.map(Int64.init))
        let name = YouTubeContents.channelName(video)
        let root = ItemDetail.Post(id: video.id, url: video.url, authorHandle: video.handle.isEmpty ? name : video.handle, authorName: name,
                                   avatar: lookup.avatars[video.channelId], text: "", publishedAt: video.published, stats: stats,
                                   media: [medium(video, lookup)], article: article,
                                   translatable: YouTubeTranslation.translatable(video) ? true : nil,
                                   translation: lookup.translation(video.id) { try? YouTubeTranslation.units(video, part: TranslateAPI.Request.main).first })
        func comment(_ node: YouTubeVideo.Comment) -> ItemDetail.Comment {
            let author = node.author.isEmpty ? "YouTube 用户" : node.author
            let one = ItemDetail.Post(id: node.id, url: video.url + "&lc=" + node.id, authorHandle: author, authorName: author,
                                      avatar: node.channelId.isEmpty ? nil : lookup.avatars[node.channelId], text: node.text, publishedAt: nil,
                                      stats: WindowAPI.Stats(replies: nil, reposts: nil, likes: node.likes.map(Int64.init), views: nil), media: [],
                                      translatable: YouTubeTranslation.translatable(node) ? true : nil,
                                      translation: lookup.translation(node.id) { try? YouTubeTranslation.units(video, part: node.id).first })
            return ItemDetail.Comment(post: one, byAuthor: node.byOwner, replies: node.replies.map(comment), more: node.more > 0 ? node.more : nil)
        }
        return DetailParts(root: root, comments: video.comments.map(comment))
    }

    /// 视频那一格：封面（存好的本机那份，不然原地址），在线放视频页；文件名用视频编号（窗口点「校对」「翻译」视频文字时照它说是哪个，SpeechVideo.name）
    private static func medium(_ video: YouTubeVideo, _ lookup: DetailLookup) -> ItemDetail.Medium {
        let cover = lookup.files[YouTubeContents.coverName]
        let moving = ItemDetail.Medium.Video(file: video.id, src: video.url, state: .remote, lines: video.height, qualities: [],
                                             transcript: lookup.transcript(of: video.url))
        return ItemDetail.Medium(kind: .video, width: video.width, height: video.height, src: cover?.src ?? video.thumbnail,
                                 state: cover?.state ?? (video.thumbnail == nil ? .gone : .remote), error: cover?.error, link: video.url,
                                 video: moving, file: video.thumbnail == nil ? nil : YouTubeContents.coverName)
    }
}
