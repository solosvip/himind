import Foundation
import Shared
import Testing
@testable import Shell

// Reddit 帖子的详情样例（app/Tests/Samples/WindowMessages.json 的 redditDetail，Reddit这条线第 02 张）：
// 后台写出来的帖子（原帖照长文、版块那一项）、一层层的评论和「还有几条没展开」和样例一样，网页那边照同一份核对读得懂。
// 和 WindowMessageSamplesTests 同一组，单放一个文件（那个文件快 500 行了）。
extension WindowMessageSamplesTests {
    @Test("Reddit 帖子的详情：后台写出来的和样例一样（版块、帖子标签、赞同比例，评论里没展开的还有几条）") func redditDetail() throws {
        let url = "https://www.reddit.com/r/LocalLLaMA/comments/1fake01/a_made_up_post/"
        let day = Date(timeIntervalSince1970: 1_797_321_600)  // 2026-12-15T08:00:00Z
        func comment(_ id: String, _ handle: String, _ text: String, likes: Int64) -> ItemDetail.Post {
            ItemDetail.Post(id: id, url: url + id + "/", authorHandle: handle, authorName: handle, avatar: nil, text: text,
                            publishedAt: day.addingTimeInterval(3600), stats: .init(replies: nil, reposts: nil, likes: likes, views: nil), media: [],
                            translatable: true)
        }
        let blocks = ["First paragraph with **bold**.", "- one\n- two"].map { ItemDetail.Block(kind: .markdown, text: $0) }
        let root = ItemDetail.Post(id: "1fake01", url: url, authorHandle: "made_up_user", authorName: "made_up_user",
                                   avatar: "himind://files/avatar/reddit/made_up_user?v=1", text: "", publishedAt: day,
                                   stats: .init(replies: 610, reposts: nil, likes: 1700, views: nil), media: [],
                                   article: .init(title: "A made up post", cover: nil, blocks: blocks), translatable: true,
                                   reddit: .init(board: "r/LocalLLaMA", flair: "Discussion", upvoteRatio: 0.75))
        let reply = ItemDetail.Comment(post: comment("c2", "made_up_user", "Which one?", likes: 7), byAuthor: true, replies: [], more: 3)
        let comments = [ItemDetail.Comment(post: comment("c1", "made_up_reader", "Works fine on **my** laptop.", likes: 42), byAuthor: false,
                                           replies: [reply])]
        let detail = ItemDetail.Detail(id: 21, source: "reddit", url: url, savedAt: Date(timeIntervalSince1970: 1_797_469_200),
                                       file: "/Users/me/himind资料库/收藏/Reddit/@made_up_user/2026-12-15 A made up post/内容.md",
                                       root: root, thread: [], comments: comments)
        let wrote = try written(detail)
        #expect(wrote == (try? json(sample("redditDetail"))), "后台写出来的：\(wrote)")
    }
}
