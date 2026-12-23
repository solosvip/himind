import Foundation

extension ItemDetail {
    /// Reddit 帖子才有的那几样（Reddit这条线第 02 张）：详情里作者那一行写版块，标题下面一颗帖子标签，数字那一行写赞同比例；
    /// 链接帖（分享外面网页的）是它指向的网址；转帖是原帖的地址，另写原帖在哪个版块
    public struct Reddit: Codable, Sendable, Equatable {
        /// r/版块（个人主页上发的是 u/名字）
        public var board: String
        public var flair: String?
        /// 0～1；页面没写是 nil
        public var upvoteRatio: Double?
        public var link: String?
        /// 转帖（Reddit这条线第 07 张）：原帖在哪个版块；link 是原帖的地址，详情里那一行写「转自 r/版块」
        public var crosspost: String?

        public init(board: String, flair: String? = nil, upvoteRatio: Double? = nil, link: String? = nil, crosspost: String? = nil) {
            self.board = board
            self.flair = flair
            self.upvoteRatio = upvoteRatio
            self.link = link
            self.crosspost = crosspost
        }
    }
}
