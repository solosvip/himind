import Foundation

/// 撑着一句话的一处：哪条收藏、谁写的、哪天、从哪知道的、网址、原话。查证、写成一页，材料里的一处都照这个样子写。
struct SettleSource: Sendable, Equatable {
    /// 一处最多带几句原话、一句多长
    static let quotes = 2
    static let longest = 300

    /// 哪条收藏（Knowledge.Item.key）
    var item: String
    var title: String
    var author: String
    /// 哪天发的；原件里没写的，写哪天存下的
    var day: String
    /// 条目里的那一句，和它在原文里照抄的几句
    var text: String
    var quotes: [String] = []
    var from: Knowledge.Origin?
    var who: String?
    var url = ""
    /// 利害关系
    var stake: String?
    /// 用户拖进来的文件：里头可能是他自己的稿子、合同，不带着它的字上网
    var local = false
    /// 条目里那一句的号
    var said = ""
    /// 上回查出来，这句差在哪
    var fault: Knowledge.Fault?
    var note: String?

    /// 算谁说的
    var voice: String { KnowledgeStore.voice(from, who, author: author, item: item) }

    /// 写给用户看时叫什么；没写是谁的，没有
    var name: String? {
        let name = (from == .relayed ? who : nil) ?? author
        return name.isEmpty ? nil : name
    }

    /// 转的是「网友」「有人」这种，没写是谁的：说不定和别的几处是同一个人，拿它证明不了又有一个人这么说
    var isHearsay: Bool { from == .relayed && who.map(Speaker.isUnknown) == true }

    /// 自己夸自己的不算数
    var fair: Bool { stake?.isEmpty ?? true }

    /// 发在谁都能发的地方的一条（推特、小红书……，不是网页、代码仓库、文件）：它自己的网址，证明不了它说得对
    static func isPost(_ item: String) -> Bool { !["web", "github", "file", "video", "image"].contains(item.prefix { $0 != "/" }) }

    /// 《三杯都酸？先看水温》，小林，2026-11-02，亲历，https://……：「88 度全酸」。利害关系：……
    var line: String {
        let head = ["《\(SettleText.line(title, limit: 80))》", author, day, from?.said(by: who) ?? "", local ? "" : url].filter { !$0.isEmpty }
        let said = quotes.isEmpty ? [text] : Array(quotes.prefix(Self.quotes))
        let quoted = said.map { "「" + SettleText.line($0, limit: Self.longest) + "」" }.joined()
        return SettleText.line(head.joined(separator: "，")) + "：" + quoted + (fair ? "" : SettleText.line("。利害关系：" + (stake ?? "")))
    }
}
