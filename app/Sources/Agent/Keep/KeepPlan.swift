import Foundation
import Shared

/// 点「存到知识库」的一回，AI 替用户想到的（知识库第 42 张）：摆成一屏给他看的（KeepForm）、他点完照着写的（KeepWriting）都照它。
/// 和那一屏一起记着（assistant_forms.plan）：交出来可能是几个小时以后，himind 也许已经重开过。
struct KeepPlan: Codable, Equatable, Sendable {
    typealias Relation = AssistantFormAPI.Relation

    /// 以后要做的一件事，写成一页
    struct Use: Codable, Equatable, Sendable {
        /// u1、u2；他另写的一件是 own，补进旧页的是 page
        var id: String
        var text: String
        /// 写成哪一种内容：做法、对比
        var makes: String
        /// 从这一条里留下哪几样
        var note: String
        var suggested = false
        /// 拿去全部收藏里找的两句话
        var asks: [String] = []
        /// 照他自己写的哪一份整理办法（拆解方向的编号）
        var guide: String?
        /// 页名、放在哪根主干；已经有一页讲这件事的，是哪一页
        var page = ""
        var trunk = ""
        var topic: String?
        var ties: [Tie] = []
        var gaps: [String] = []
    }

    /// 一条收藏和这件事什么关系
    struct Tie: Codable, Equatable, Sendable {
        /// 来源/平台编号
        var key: String
        var relation: Relation
        var note: String
        /// 是他自己选中的几条里的：不管什么关系，一摆出来就勾着
        var isPicked = false
        var isOn: Bool { isPicked || relation == .adds || relation == .against }
    }

    static let own = "own", page = "page", none = "none"

    /// 开头的那条和一起选中的几条
    var heads: [String]
    /// 补进哪一页；从头想的是 nil
    var topic: String?
    /// 是什么内容，一两句话
    var told = ""
    /// 收藏原因：他自己标的（不动它们）、这一屏摆成标着的
    var reasons: [Int64] = []
    var whyGuess = ""
    /// 分类：摆成标着的
    var shelves: [Int64] = []
    var shelfNote = ""
    var uses: [Use] = []
    /// 不值得写：为什么
    var skip = ""
    /// 列给 AI 看过的几条：以后说「又有几条相关的」时不再算它们
    var seen: [String] = []
}

/// 他交出来的：点了哪几样，写了什么
struct KeepPicks: Codable, Equatable, Sendable {
    var picks: [String: [String]]
    var touched: [String] = []
    var text = ""
    /// 这一句里列出来的
    var chosen: [AssistantFormAPI.Chosen] = []

    /// 他自己动过哪一块、写过字没有：都没有就是照推荐的
    var isHis: Bool { touched(KeepForm.use) || !text.isEmpty }

    /// 这一块里他自己动过没有
    func touched(_ block: String) -> Bool { touched.contains { $0.hasPrefix(block + "/") } }
}

/// 在着的一屏
struct KeepSheet: Equatable, Sendable {
    let id: Int64, line: Int64
    var form: AssistantFormAPI.Form
    var plan: KeepPlan
}

/// 整理过的一回（kb_keeps）：给了他什么、他点了什么、写成了哪几页。以后定整理的规矩只照它看
struct KeepTurn: Sendable {
    /// 写成的一页
    struct Page: Codable, Equatable, Sendable {
        /// 没写进来的一条：题目、为什么
        struct Left: Codable, Equatable, Sendable {
            var title: String
            var why: String
        }

        var topic: String
        var makes: String
        var left: [Left]
    }

    /// 改了一条收藏的原因、分类：撤的时候照它退
    struct Relabel: Codable, Equatable, Sendable {
        var item: Int64
        var edit: Edit
    }

    /// 开头的那条收藏，在知识库里的编号；存盘的时候填
    var item: Int64 = 0
    var form: Int64
    var line: Int64
    var told: String
    /// 给了哪几件、没选的是哪几件
    var offered: [String]
    var passed: [String]
    /// 他交出来的；记在页底的是里面的 chosen，没动过的写着「照推荐」
    var picks: KeepPicks
    /// 照的是哪几份他自己写的整理办法
    var guides: [String] = []
    var model: String
    /// 知识库的哪一回；没写的 nil
    var turn: String?
    var pages: [Page] = []
    var edits: [Relabel] = []
    var seen: [String] = []
}
