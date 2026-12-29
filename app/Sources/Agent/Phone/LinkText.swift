import Foundation

// 从一段字里找出链接（第 1 段第 25、26 张工单；公众号这条线第 09 张）：iPhone 收件箱里的小文件、Telegram 发来的消息都用它。
// 去掉粘在链接后面的标点（中文句子里常见），同一个链接只算一次。X 的只留 XLink 认得的推文，公众号的只留 WechatLink 认得的文章，
// 小红书的只留 XhsLink 认得的笔记（长链接、短链接；小红书这条线第 05 张），抖音的只留 DouyinLink 认得的视频（抖音这条线第 05 张），
// Reddit 的只留 RedditLink 认得的帖子（Reddit这条线第 06 张），YouTube 的只留 YouTubeLink 认得的视频（YouTube这条线第 07 张），
// GitHub 的只留 GitHubLink 认得的项目主页（GitHub这条线第 05 张；议题、代码文件、别人的主页照旧是网页）。
// 哔哩哔哩的只留 BiliLink 认得的视频、动态、专栏（哔哩哔哩这条线第 10 张；App 分享出来的 b23.tv 先算普通网页，问到跳去哪再认）。
// Instagram 的只留 InsLink 认得的帖子和短视频（Instagram这条线第 08 张；App 给的 /share/ 链接也算，记的时候再问是哪一条）。
// 剩下的普通网址，插件在那一页放得出小圆钮的（PageButton）归进「网页」（网页这条线第 05 张），放不出的算「别的」。
enum LinkText {
    /// 一个普通网页的链接：打开用的地址，认哪一条（WebLink 的 key；跳转问过以后是跳到的那一页的，见 ShortLinks）
    struct Web: Equatable, Sendable {
        let url: String
        var key: String
    }

    /// 找到的：X 的推文链接（照原样）、公众号的文章链接（只留认文章的几项，同一篇只算一次）、小红书的笔记链接、抖音的视频链接（同上）
    struct Found: Sendable {
        var x: [String] = []
        var wechat: [WechatLink] = []
        var xhs: [XhsLink] = []
        var douyin: [DouyinLink] = []
        var reddit: [RedditLink] = []
        var youtube: [YouTubeLink] = []
        var github: [GitHubLink] = []
        var bili: [BiliLink] = []
        var ins: [InsLink] = []
        var web: [Web] = []
        /// 别的网址（本机和局域网的、插件不放小圆钮的网站上不是单条内容的），照原样
        var other: [String] = []

        /// 一条存得了的都没有（别的网址不算）
        var isEmpty: Bool {
            x.isEmpty && wechat.isEmpty && xhs.isEmpty && douyin.isEmpty && reddit.isEmpty && youtube.isEmpty && github.isEmpty
                && bili.isEmpty && ins.isEmpty && web.isEmpty
        }

        /// 接上另一段字里找到的，已经有的不重复
        mutating func add(_ other: Found) {
            for link in other.x where !x.contains(link) { x.append(link) }
            for link in other.wechat where !wechat.contains(link) { wechat.append(link) }
            for link in other.xhs where !xhs.contains(link) { xhs.append(link) }
            for link in other.douyin where !douyin.contains(link) { douyin.append(link) }
            for link in other.reddit where !reddit.contains(link) { reddit.append(link) }
            for link in other.youtube where !youtube.contains(link) { youtube.append(link) }
            for link in other.github where !github.contains(where: { $0.key == link.key }) { github.append(link) }
            for link in other.bili where !bili.contains(where: { $0.key == link.key }) { bili.append(link) }
            for link in other.ins where !ins.contains(where: { $0.code == nil ? $0 == link : $0.code == link.code }) { ins.append(link) }
            for link in other.web where !web.contains(where: { $0.key == link.key }) { web.append(link) }
            for link in other.other where !self.other.contains(link) { self.other.append(link) }
        }

        /// 每样最多留几个
        func prefix(_ count: Int) -> Found {
            Found(x: Array(x.prefix(count)), wechat: Array(wechat.prefix(count)), xhs: Array(xhs.prefix(count)), douyin: Array(douyin.prefix(count)),
                  reddit: Array(reddit.prefix(count)), youtube: Array(youtube.prefix(count)), github: Array(github.prefix(count)),
                  bili: Array(bili.prefix(count)), ins: Array(ins.prefix(count)), web: Array(web.prefix(count)), other: Array(other.prefix(count)))
        }
    }

    static func find(in text: String) -> Found {
        var found = Found()
        for link in links(in: text) { found.add(one(link)) }
        return found
    }

    /// 写着的每个网址，照原来的先后
    static func links(in text: String) -> [String] {
        text.matches(of: /https?:\/\/[^\s<>"]+/).map {
            String($0.output).trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?)]}'。，；：！？）」』"))
        }
    }

    /// 一个链接归哪一样（跳转问到的去处也照它认）
    static func one(_ link: String) -> Found {
        var one = Found()
        if (try? XLink(link)) != nil { one.x = [link] }
        if let wechat = WechatLink(link) { one.wechat = [wechat] }
        if let xhs = XhsLink(link) { one.xhs = [xhs] }
        if let douyin = DouyinLink(link) { one.douyin = [douyin] }
        if let reddit = RedditLink(link) { one.reddit = [reddit] }
        if let youtube = YouTubeLink(link) { one.youtube = [youtube] }
        if let github = GitHubLink(link) { one.github = [github] }
        if let bili = BiliLink(link) { one.bili = [bili] }
        if let ins = InsLink(link) { one.ins = [ins] }
        if one.isEmpty {
            if let page = WebLink(link), PageButton.shows(on: page.url) {
                one.web = [Web(url: page.url, key: page.key)]
            } else {
                one.other = [link]
            }
        }
        return one
    }
}
