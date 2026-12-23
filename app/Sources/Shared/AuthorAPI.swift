import Foundation

// 作者（第 1 段第 14 张工单，规格「资料库」作者改名的规矩）：按账号（作者编号）认人，不按名字——改了名、换了 @名字还是同一个人，
// 作者页里新旧推文在一起；写的名字、@名字跟着最近存的那一条。侧栏的作者、作者目录要全部作者（AuthorAPI.authors），
// 作者页的资料卡要那一个人（profile）；作者页的列表、时间轴是 WindowAPI.items 的 ?author=（按发布时间排）。
// 置顶到侧栏只记在核心库。网页经外框转过来（docs/adr/0007），后台只收不带 Origin 的。
// 网页那边照同一份格式写（web/src/bridge），样例在 app/Tests/Samples/WindowMessages.json，三边的小测试照它核对。
public enum AuthorAPI {
    /// GET 一个来源的全部作者：?source=x，回 Authors（只存了链接、还不知道是谁的不算）
    public static let authors = "/v1/authors"
    /// GET 一个作者的资料卡：?source=x&id=<作者编号>，回 Profile；这个来源里没有他存的了回 404
    public static let profile = "/v1/authors/profile"
    /// POST 置顶到侧栏、取消置顶：正文 Pin，回 Author
    public static let pin = "/v1/authors/pin"

    public static let paths: Set<String> = [authors, profile, pin]

    public struct Author: Codable, Sendable, Equatable {
        /// 作者编号（X 是账号的数字编号，改名也不变）
        public var id: String
        /// 最近存的那条里写的名字、@名字（不带 @）
        public var name: String
        public var handle: String
        /// 头像地址（ListImage）；还没下好是 nil（消息里不写这一项）
        public var avatar: String?
        /// 名字每个字（词）拼音的头一个字母，小写（「工具箱阿木」是 gjxam，「Prompt 研究所」是 pyjs）：作者目录里打首字母能找到
        public var initials: String
        /// 作者目录里分在哪个字母下：A～Z，别的（数字、符号开头）是 #
        public var letter: String
        /// 这个来源里存了他几条
        public var count: Int
        /// 最近一次存他的推文是什么时候
        public var lastSaved: Date
        /// 置顶到侧栏了没有
        public var pinned: Bool

        public init(id: String, name: String, handle: String, avatar: String?, initials: String, letter: String, count: Int,
                    lastSaved: Date, pinned: Bool) {
            self.id = id
            self.name = name
            self.handle = handle
            self.avatar = avatar
            self.initials = initials
            self.letter = letter
            self.count = count
            self.lastSaved = lastSaved
            self.pinned = pinned
        }
    }

    public struct Authors: Codable, Sendable, Equatable {
        /// 不排顺序（侧栏按最近存的排、作者目录按名字或条数排，各排各的）
        public var authors: [Author]
        public init(authors: [Author]) { self.authors = authors }
    }

    /// 作者页的资料卡
    public struct Profile: Codable, Sendable, Equatable {
        public var author: Author
        /// 简介（最近存的那条里写的）；没写是 nil（消息里不写这一项）
        public var bio: String?
        /// 平台上他的主页
        public var url: String

        public init(author: Author, bio: String?, url: String) {
            self.author = author
            self.bio = bio
            self.url = url
        }
    }

    public struct Pin: Codable, Sendable, Equatable {
        public var source: String
        public var id: String
        /// true 置顶，false 取消
        public var pinned: Bool
        public init(source: String, id: String, pinned: Bool) {
            self.source = source
            self.id = id
            self.pinned = pinned
        }
    }
}
