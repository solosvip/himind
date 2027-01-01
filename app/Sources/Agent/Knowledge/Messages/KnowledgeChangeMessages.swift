import Foundation

// 用户改的每一样（样例 changes）：一问一答。每改一次算一回，回话里的 turn 拿去就能退。
extension Knowledge {
    struct Change: Codable, Sendable, Equatable {
        enum Action: String, Codable, Sendable, CaseIterable {
            /// 改一栏：id、field，字写 text，开关写 on。field 是 short 的是在一页（to）上改一行：那一页照这几个字写，整句和别的页跟着改意思
            case edit
            /// 换回 AI 写的：id、field。说法的 text 换回去，各页上改过的短句一起换回
            case reset
            /// 标星：id、on
            case star
            /// 选题写没写过：id、state；写了的可以带发出去的网址 url，不带就是没有
            case status
            /// 挪：ids 是几个主题、分支、下级分支、几句说法、几面；to 是挪到哪，主题也能放到树上另一个主题下面。
            /// 说法放在几页上的，page 写从哪一页（主题）挪走
            case move
            /// 几个主题并成一个：ids 并进 into
            case merge
            /// 几个主题（ids）不是同一样，以后不再提
            case apart
            /// 把几面（ids）分出去成一个新主题：name、to
            case divide
            /// 新建：kind 是 trunk、branch、topic、paragraph、direction
            case create
            /// 排先后：ids 照新的顺序，要在同一层
            case order
            /// 拿掉：一段、一句说法、一个主题、空的分支、一个条目、待归类里的一格或一句、一根想添的主干、一个方向。
            /// 说法放在几页上的，page 写从哪一页（主题）拿掉，别的页上的还在
            case remove
            /// 从一个主题的「相关资源」里移除一个条目：id 是条目，to 是主题。条目还在知识库里
            case hide
            /// 待归类里的一格（或一句）放进一个主题：id、to。to 是主干、分支的就新建一个主题，name 是它的名字（不写就用那一格的）
            case place
            /// 想添的主干点头：id，name、takes、excludes 可以改
            case accept
            /// 以前写成一段段正文的主题，换成一行一件事的排法：id
            case layout
            /// 删掉「整理时的选择」里的一回：turn 是 Together 那个 turn。页上写好的不动
            case forget
            /// 退回一回：turn
            case undo
        }

        enum Making: String, Codable, Sendable, CaseIterable {
            case trunk, branch, topic, paragraph, direction
        }

        var op: Action
        var id: String?
        var ids: [String]?
        var to: String?
        var page: String?
        var into: String?
        var field: String?
        var text: String?
        var on: Bool?
        var kind: Making?
        var name: String?
        var takes: String?
        var excludes: String?
        var when: String?
        var use: Direction.Use?
        var state: Idea.State?
        var url: String?
        var turn: String?
    }

    struct Changed: Codable, Sendable, Equatable {
        var turn: String
        /// 动到了哪几个主题
        var topics: [String]
        /// 新建的那个
        var id: String?
        /// 退回时留着没退的：后来又改过
        var kept: [String]?
    }
}
