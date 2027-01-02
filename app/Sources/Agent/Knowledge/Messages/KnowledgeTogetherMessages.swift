import Foundation
import Shared

// 和助手一起整理出来的一页比别的页多的几样（知识库第 42 张；样例 topic 里写全了）。
extension Knowledge {
    /// 看中的是画面时，页上带着的原图：哪条收藏的、小图的地址、宽高；是片子的带上片子的地址，指着就放
    struct Shot: Codable, Sendable, Equatable {
        var item: String
        var thumb: String
        var film: String?
        var width: Int
        var height: Int
    }

    /// 点了哪几样。advised 是他没动过、照推荐的来
    struct Chosen: Codable, Sendable, Equatable {
        var title: String
        var texts: [String]
        var advised: Bool?
    }

    /// 一起整理的一回：从哪条收藏开始、点了哪几句回话、自己写的话。what、makes、passed、left 是以前摆一屏给他点的时候记的：
    /// 它是什么内容、写成了哪一种、给了没选的、没写进来的和为什么
    struct Together: Codable, Sendable, Equatable {
        struct Left: Codable, Sendable, Equatable {
            var title: String
            var why: String?
        }

        /// 删掉这份记录时写它（Change.forget）
        var turn: String
        var at: Date
        var item: String
        var title: String
        var what: String?
        var makes: String?
        var picked: [Chosen]
        var said: String?
        var passed: [String]?
        var left: [Left]?
    }
}
