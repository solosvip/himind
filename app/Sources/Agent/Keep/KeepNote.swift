import Foundation

/// 他在一屏底下另写的一段话，先分清是什么（知识库第 42 张）：自己的想法放进页里，吩咐照办、不放进页里；说的是另一件以后要做的事，另写一页；
/// 说收藏原因、分类该是什么的，改成那样。什么都没认出来的算吩咐，不悄悄丢掉
struct KeepNote: Sendable {
    struct Read: Equatable, Sendable {
        var idea = "", order = ""
        /// 他说的就是一屏上的哪几件
        var named: [String] = []
        var other: KeepPlan.Use?
        var skips = false
        var reasons: [Int64] = [], shelves: [Int64] = []
    }

    let desk: KeepDesk
    let plan: KeepPlan
    /// 他点着的几件
    let picked: [String]
    let text: String

    /// 补进旧页的没有「以后做什么事」；几条一起的不改原因、分类
    private var asks: Bool { plan.topic == nil }
    private var labels: Bool { asks && desk.heads.count == 1 && (!desk.reasons.isEmpty || !desk.names.all.isEmpty) }

    func ask() -> String {
        var parts = ["""
            他要把收藏整理进知识库。你看过以后说：\(plan.told)
            himind 摆了一屏给他点，他交出来的时候，在底下另写了一段话：「\(text)」
            """]
        if asks, !plan.uses.isEmpty {
            let uses = plan.uses.map { "- \($0.id)「\($0.text)」，写成\($0.makes)" + (picked.contains($0.id) ? "，他点着" : "") }
            parts.append("那一屏上的几件事：\n" + uses.joined(separator: "\n"))
        }
        if labels { parts.append("收藏原因表：\(desk.reasons.map(\.name).joined(separator: "、"))\n分类表：\n\(desk.names.listed(in: desk.shelf))") }
        var steps = ["- 「想法」：他自己的看法、经验、打算，过后翻开那一页想看到的。原话照抄，一个字不改。",
                     "- 「吩咐」：叫人怎么写的：只要哪几样、别写什么、写多长、写成什么样。原话照抄。"]
        if asks {
            steps += ["- 「就写」：他说的就是那一屏上的哪几件，写它们的号。",
                      """
                      - 「另写」：他说了以后要做的一件事，那一屏上哪一件都不是，才写。「事」动词开头，二十个字以内；「写成」打开以后看到的是哪一种内容，\
                      一个普通的词：做法、对比、判断的依据、能借的点子；「写什么」为了这件事要留下哪几样，三十个字以内；\
                      「找」拿去他全部收藏里找的两句话，每句十到二十个字。归了这一样的，不再抄进「想法」「吩咐」。
                      """,
                      "- 「不写」：他说不要写进知识库的，写 true。"]
        }
        if labels { steps.append("- 「原因」「分类」：他说收藏原因、分类该是哪个，从表里挑，照抄名字。没说就空着。") }
        parts.append("分清这段话里有哪几样，没有的交空的：\n" + steps.joined(separator: "\n"))
        let other = asks ? #","就写":[],"另写":{"事":"","写成":"","写什么":"","找":[]},"不写":false"# : "", shelf = labels ? #","原因":[],"分类":[]"# : ""
        parts.append("交这一个 JSON：\n" + #"{"想法":"","吩咐":""\#(other)\#(shelf)}"#)
        return parts.joined(separator: "\n\n")
    }

    func read(_ fields: KeepFields) throws -> Read {
        var read = Read(idea: quoted(fields.whole("想法")), order: fields.whole("吩咐"))
        if asks {
            let named = fields.texts("就写").joined(separator: " ")
            read.named = plan.uses.map(\.id).filter { AssistantHands.named([$0], in: named).count == 1 }
            read.skips = fields.flag("不写")
            if let one = fields.rows("另写").first, !one.text("事").isEmpty {
                let about = one.text("事", most: 40), asks = one.texts("找", most: 60)
                read.other = .init(id: KeepPlan.own, text: about, makes: one.text("写成", most: 10).orNil ?? "做法", note: one.text("写什么", most: 60).orNil ?? about,
                                   asks: asks.isEmpty ? [about] : Array(asks.prefix(2)))
            }
        }
        if labels {
            read.reasons = fields.texts("原因").compactMap { name in desk.reasons.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }?.id }
            read.shelves = fields.texts("分类").compactMap { desk.names.find($0, in: desk.shelf) }
        }
        if read == .init() { read.order = text }
        return read
    }

    /// 放进页里的得是他的原话：抄走了样的，用他写的整段
    private func quoted(_ idea: String) -> String {
        func bare(_ text: String) -> String { String(text.filter { !$0.isWhitespace }) }
        return idea.isEmpty || bare(text).contains(bare(idea)) ? idea : text
    }
}
