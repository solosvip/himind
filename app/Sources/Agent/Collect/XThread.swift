import Foundation

// 一个 X 对话分成给人看的三块（规格「资料库」里 内容.md 的顺序）：第一条；作者接着回复自己发的推文串；
// 其余都是评论（作者在评论区回别人的也算），回复挂在被回复的那条下面。分法和插件一样（推文数据.js 的 threadLength）。
struct XThread: Sendable {
    struct Comment: Sendable {
        let tweet: XTweet
        let replies: [Comment]
    }

    let root: XTweet
    /// 推文串里第一条之后的那些，按编号先后（也就是发布先后）
    let thread: [XTweet]
    /// 最外层的评论按编号先后，每条下面挂着回它的
    let comments: [Comment]

    /// 照收藏文件夹里的 .原始数据.json 分（详情、翻译、另下一档都照它现算）；第一条不在里面是 nil
    init?(raw: JSONValue) {
        self.init(tweets: (raw["tweets"].array ?? []).compactMap(XTweet.init), rootId: raw["id"].string ?? "")
    }

    /// rootId 不在 tweets 里时是 nil
    init?(tweets: [XTweet], rootId: String) {
        let sorted = tweets.sorted { XTweet.precedes($0.id, $1.id) }
        guard let root = sorted.first(where: { $0.id == rootId }) else { return nil }
        var chain: Set = [rootId]
        var thread: [XTweet] = []
        var others: [XTweet] = []
        for tweet in sorted where tweet.id != rootId {
            if !root.authorId.isEmpty, tweet.authorId == root.authorId, let parent = tweet.replyTo, chain.contains(parent) {
                thread.append(tweet)
                chain.insert(tweet.id)
            } else {
                others.append(tweet)
            }
        }
        // 回复的是另一条评论就挂在它下面；回的是第一条、推文串，或者被回复的那条没加载到，都放在最外层
        let commentIds = Set(others.map(\.id))
        let isReplyToComment = { (tweet: XTweet) in tweet.replyTo.map(commentIds.contains) == true }
        let children = Dictionary(grouping: others.filter(isReplyToComment), by: { $0.replyTo ?? "" })
        func tree(_ tweet: XTweet) -> Comment {
            Comment(tweet: tweet, replies: (children[tweet.id] ?? []).map(tree))
        }
        self.root = root
        self.thread = thread
        comments = others.filter { !isReplyToComment($0) }.map(tree)
    }
}
