import Foundation

// 主题页上以前的事（知识库第 18、19 张；样例 topic）：不算数了的旧说法，和时间线上的一条条。
extension Knowledge {
    /// 不算数了的一句
    struct Past: Codable, Sendable, Equatable {
        /// 不再是这样了、换成了新的、当时就说错了
        enum State: String, Codable, Sendable, CaseIterable { case ended, changed, wrong }

        var id: String
        var facet: String
        var label: String?
        var text: String
        var short: String?
        var mark: Mark
        var state: State
        /// 到哪天为止：2026-08-15、2026-08
        var until: String?
        var why: String
        /// 换成了哪一句，或者凭哪一句划掉的
        var became: String?
        /// 哪条收藏一来，它就不算数了（Item.key）
        var over: String?
        /// 当时是谁说的、哪天说的：头一处出处
        var support: Support?
        var day: String?
    }

    /// 时间线上的一条
    struct Moment: Codable, Sendable, Equatable {
        /// 2026-08-15、2026-08
        var on: String
        /// 不知道事情是哪天的，写的是那一份哪天发布
        var published: Bool?
        var text: String
        /// 讲的是页上哪几句（换过的，给现在的那一句）
        var claims: [String]
        /// 那天起不算数了的几句（past 里有）
        var olds: [String]
        /// 谁说的，至多三个
        var who: [String]
        /// 头一处出处是哪条收藏（Item.key）
        var item: String?
    }
}
