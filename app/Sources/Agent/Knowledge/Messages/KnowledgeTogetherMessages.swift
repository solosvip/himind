import Foundation
import Shared

// 和助手一起整理出来的一页比别的页多的几样（知识库第 42 张；样例 topics 里有一页写全了）。
extension Knowledge {
    /// 看中的是画面时，页上带着的原图：哪条收藏的、小图的地址、宽高；是片子的带上片子的地址，指着就放
    struct Shot: Codable, Sendable, Equatable {
        var item: String
        var thumb: String
        var film: String?
        var width: Int
        var height: Int
    }

    /// 一起整理的一回：从哪条收藏开始、它是什么内容、为他点的那件事写成了哪一种、选了什么、自己写的一句、给了没选的、没写进来的和为什么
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
        var picked: [AssistantFormAPI.Chosen]
        var said: String?
        var passed: [String]?
        var left: [Left]?
    }
}
