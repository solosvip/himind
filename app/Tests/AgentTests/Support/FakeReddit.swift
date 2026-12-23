import Foundation
@testable import Agent

/// 编的 Reddit 帖子：字段照插件从页面上 shreddit-post、shreddit-comment 读出来拼的那一份（Reddit这条线第 02 张，RedditPost 写着），内容全是编的。
/// 插件交来的 raw 是 { post, comments }；原帖、评论的字是浏览器序列化的 XHTML
enum FakeReddit {
    static let postId = "1fake01"
    static let author = "made_up_maker"
    static let board = "r/MadeUpModels"
    static let permalink = "/r/MadeUpModels/comments/\(postId)/a_madeup_post_about_small_models/"
    static let url = "https://www.reddit.com" + permalink
    static let avatar = "https://styles.redditmedia.com/t5_fake/styles/profileIcon_fake01.png"
    /// 2026-12-15 20:00（上海），毫秒
    static let created: Int64 = 1_797_336_000_000

    static func xhtml(_ inner: String) -> String { "<div xmlns=\"http://www.w3.org/1999/xhtml\">\(inner)</div>" }

    static let body = xhtml("""
        <p>Small models are <strong>fine</strong> for notes, see <a href="https://example.com/notes">my notes</a>.</p>\
        <ul><li>fast</li><li>cheap</li></ul>\
        <pre><code>run --small

        done</code></pre>\
        <p># not a heading</p>
        """)

    static func comment(_ id: String, parent: String? = nil, author: String, text: String, score: Int64 = 12, more: Int64? = nil) -> JSONValue {
        var fields: [String: JSONValue] = [
            "id": .string(id), "author": .string(author), "created": .int(created + 3_600_000), "score": .int(score),
            "body": .string(xhtml("<p>\(text)</p>")), "avatar": .string("https://styles.redditmedia.com/t5_fake/styles/profileIcon_\(id).png"),
        ]
        if let parent { fields["parent"] = .string(parent) }
        if let more { fields["more"] = .int(more) }
        return .object(fields)
    }

    /// 页面上显示的评论，照页面先后平铺：c1 下面楼主回了 c2、c2 下面有人回 c3（还有两条没展开）；c4 另起一条
    static let comments: [JSONValue] = [
        comment("c1", author: "curious_reader", text: "Which one do you use?", score: 1_000),
        comment("c2", parent: "c1", author: author, text: "The <em>tiny</em> one.", score: 152),
        comment("c3", parent: "c2", author: "third_voice", text: "Same here", score: -3, more: 2),
        comment("c4", author: "another_reader", text: "Nice write-up"),
    ]

    static func post(id: String = postId, title: String? = "A made-up post about small models", body: String = body, flair: String? = "Discussion",
                     link: String? = nil, extra: [String: JSONValue] = [:]) -> JSONValue {
        var fields: [String: JSONValue] = [
            "id": .string(id), "author": .string(author), "avatar": .string(avatar), "created": .int(created),
            "score": .int(1_700), "upvote_ratio": .double(0.95), "comment_count": .int(610), "subreddit": .string(board),
            "type": .string(link == nil ? "text" : "link"), "language": .string("en"), "permalink": .string(permalink), "body": .string(body),
        ]
        if let title { fields["title"] = .string(title) }
        if let flair { fields["flair"] = .string(flair) }
        if let link { fields["link"] = .string(link) }
        fields.merge(extra) { $1 }
        return .object(fields)
    }

    /// 帖子里的一张图：原图地址照 i.redd.it 的写法（检查里换成假图片服务，sources）；path 是假图片服务认的那段（photo/1600x900.jpg）
    static func image(_ path: String, width: Int64, height: Int64, caption: String? = nil) -> JSONValue {
        var fields: [String: JSONValue] = ["url": .string(RedditPost.imageHost + path), "width": .int(width), "height": .int(height)]
        if let caption { fields["caption"] = .string(caption) }
        return .object(fields)
    }

    /// 检查用的来源名单：Reddit 的原图从 imageHost、视频从 videoHost（假图片服务，FakeRedditVideo）取，别的照正式的
    static func sources(imageHost: String, videoHost: String = RedditPost.videoHost) -> [Source] {
        let reddit = Source.reddit
        let local = Source(id: reddit.id, folder: reddit.folder, images: reddit.images, videos: reddit.videos, remoteUntilStored: reddit.remoteUntilStored,
                           platform: reddit.platform, adapter: RedditAdapter(imageHost: imageHost, videoHost: videoHost))
        return Source.all.map { $0.id == reddit.id ? local : $0 }
    }

    /// 视频帖：视频编号、封面（照 i.redd.it 的写法，检查里换成假图片服务）、3 秒、1280×720
    static func videoPost(_ id: String = "fakevid01", poster: Bool = true) -> JSONValue {
        var video: [String: JSONValue] = ["id": .string(id), "duration": .int(3), "width": .int(1280), "height": .int(720)]
        if poster { video["poster"] = .string(RedditPost.imageHost + "photo/640x360.jpg") }
        return post(extra: ["type": .string("video"), "video": .object(video)])
    }

    static func raw(post: JSONValue = post(), comments: [JSONValue] = comments) -> JSONValue {
        .object(["post": post, "comments": .array(comments)])
    }

    /// 插件照第 2 版发来的收件请求
    static func collect(_ action: String = "save", rootId: String = postId, kind: String = "post", raw: JSONValue = raw()) -> JSONValue {
        .object([
            "version": .int(PluginProtocol.version),
            "source": .string(Source.reddit.id),
            "action": .string(action),
            "page_url": .string(url),
            "root": .object(["kind": .string(kind), "id": .string(rootId), "url": .string(url)]),
            "raw": raw,
            "captured_at": .string("2026-12-17T01:00:00Z"),
        ])
    }
}
