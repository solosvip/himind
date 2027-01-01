import Foundation

/// 头一问：读开头那一条，替他想这是什么、为什么收、分类对不对、以后做什么事用得上。挑得出的都照表核对，表里没有的不算
struct KeepThinking: Sendable {
    let desk: KeepDesk

    /// 一屏最多摆几件事；原因、分类各最多几个
    static let mostUses = 4, mostReasons = 2, mostShelves = 2

    func ask(_ room: Int) -> String {
        let several = desk.heads.count > 1, this = several ? "这几条" : "这一条"
        var parts = ["他点了「存到知识库」。先读\(this)，替他想清楚下面几样；他看一眼，点几下就定。\n\n\(KeepScript.heads(desk, in: room))"]
        parts += [reasons, shelves, recent, guides].compactMap(\.self)
        var steps = ["""
            「内容」：这是什么，一两句话。先说它是哪一种东西，再说讲的是哪件事。是哪一种照实说：一份完整的做法、一次亲身经历、一个看法、\
            几样东西放在一起比、一条消息、一件作品、一份查数用的资料……不限这几种。作者在卖东西、数是他自己报的、过一阵就不准的，在这里点出来。
            """]
        if let reasons = desk.reasons.isEmpty || several ? nil : reasonStep { steps.append(reasons) }
        if let shelves = desk.names.all.isEmpty || several ? nil : shelfStep { steps.append(shelves) }
        steps.append("""
            「用处」：以后做什么事用得上\(this)，最多 \(Self.mostUses) 件，每件是他将来会去做的一件事。替他想得比他自己想到的还全：
               - 先想最近的：照着它，做同一件事。
               - 再往外想：它的办法换到完全不同的事上还能不能用；碰上哪个决定，它能当凭据；要讲给别人听、教别人的时候，它能当什么材料。
               - 每想出一件，拿两句话试：没读过\(this)的人，看到这一句，知道是要去做什么吗？换成另一篇讲同类事的内容，这一句还说得通吗？\
            有一个答「不」，就是写小了，往上提一层再写。
               - 两件事要留下的东西差不多，就并成一件。原文撑不起来的不写。
               每一件写这几格：
               · 「事」：动词开头，二十个字以内。不写原文里的某一个做法、某一个数、某一个名字。
               · 「写成」：打开以后看到的是哪一种内容，一个普通的词：做法、对比、判断的依据、能借的点子、查数的表、一个例子……\
            给「照着做」的和给「拿主意」的，不是同一种。
               · 「写什么」：为了这件事，会从\(this)里留下哪几样，三十个字以内。细节写在这里。
               · 「推荐」：只给一件写 true：原文讲得最足、又和他收它的原因最对得上的。
               · 「找」：为了把这件事讲全，拿去他全部收藏里找的两句话，每句十到二十个字。一句找讲同一件事的，一句找\(this)没讲到、做这件事又绕不开的。\
            写要找的内容，不写\(this)里的名字。
            \(desk.guides.isEmpty ? "" : "   · 「照哪份」：他自己写的整理办法里，有一份正好讲这种内容的，写它的名字；没有就空着。\n")\
            「不用写」：\(this)不值得写进知识库的（一条已经过去的消息、一句感慨、只是好看的一张图、广告），用一句话说为什么，「用处」可以空着。值得写的，这里空着。
            """)
        parts.append("想清楚这几样：\n" + steps.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n"))
        parts.append("交这一个 JSON：\n" + sample)
        return parts.joined(separator: "\n\n")
    }

    private var single: Bool { desk.heads.count == 1 }

    private var reasons: String? {
        guard single, !desk.reasons.isEmpty else { return nil }
        let marked = named(desk.marked)
        let now = marked.isEmpty ? "现在一个都没标" : "现在标着：\(marked.joined(separator: "、"))（\(desk.isMarkedByUser ? "他自己标的，照抄，不换" : "himind 猜的，不一定对")）"
        return "# 收藏原因表\n\(desk.reasons.map(\.name).joined(separator: "、"))\n\(now)"
    }

    private var reasonStep: String {
        """
        「原因」：他为什么收它，从收藏原因表里挑一到两个，照抄。想的是他收下这一条图什么，不是这一条里提到了什么：提到一样工具，不等于图那样工具。\
        现在标着的不对就换掉，对就照抄。「换原因」：换了的，用一句话说为什么，二十个字以内；没换就空着。
           「猜」：他最近在忙什么、为什么偏偏收下它，一句话，三十个字以内，称呼他「你」，话说得留余地（「多半」「像是」）。只凭「他最近存的」那张单子猜；\
        「凭据」写单子里讲同一件事的那几条的编号，全写上；「凭据讲的」写那几条共同在讲什么，十个字以内。单子里看不出来的，这三格都空着。
        """
    }

    private var shelves: String? {
        guard single, !desk.names.all.isEmpty else { return nil }
        let placed = desk.placed.map(desk.names.path)
        let now = placed.isEmpty ? "现在还没有放进哪一类" : "现在放在：\(placed.joined(separator: "、"))（\(desk.isPlacedByUser ? "他自己放的，照抄，不换" : "himind 放的，不一定对")）"
        return "# 分类表（› 后面是下一层的小类，冒号后面是他写的说明）\n\(desk.names.listed(in: desk.shelf))\n\(now)"
    }

    private var shelfStep: String {
        """
        「分类」：从分类表里挑一到两个，写全名，照抄，挑讲的那件事所在的、最细的那一类，不照一个词去套。现在的对就照抄。表里没有合适的，交空的。\
        「换分类」：换了的，用一句话说为什么，二十个字以内；没换就空着。
        """
    }

    private var recent: String? {
        guard single, !desk.recent.isEmpty else { return nil }
        let rows = desk.recent.map { one in
            "\(one.key)｜\(one.day)｜\(one.title.prefix(40))" + (one.reasons.isEmpty ? "" : "｜\(one.reasons.joined(separator: "、"))")
        }
        return "# 他最近存的（编号｜哪天存的｜题目｜收藏原因），近的在前\n" + AssistantHands.wrapped(rows.isEmpty ? [] : [rows.joined(separator: "\n")])
    }

    private var guides: String? {
        desk.guides.isEmpty ? nil : "# 他自己写的整理办法\n" + desk.guides.map { "「\($0.name)」\n\($0.text.prefix(1_200))" }.joined(separator: "\n\n")
    }

    private var sample: String {
        let labels = single ? [desk.reasons.isEmpty ? "" : #""原因":["……"],"换原因":"……","猜":"……","凭据":["……"],"凭据讲的":"……","#,
                               desk.names.all.isEmpty ? "" : #""分类":["……"],"换分类":"……","#].joined() : ""
        let guide = desk.guides.isEmpty ? "" : #","照哪份":"""#
        return #"{"内容":"……",\#(labels)"用处":[{"事":"……","写成":"……","写什么":"……","推荐":true,"找":["……","……"]\#(guide)}],"不用写":""}"#
    }

    private func named(_ ids: [Int64]) -> [String] { ids.compactMap { id in desk.reasons.first { $0.id == id }?.name } }

    // MARK: - 认

    func read(_ fields: KeepFields) throws -> KeepPlan {
        var plan = KeepPlan(heads: desk.heads.map(\.source.key))
        plan.told = KnowledgeWording.ended(fields.text("内容", most: 160))
        guard !plan.told.isEmpty else { throw KeepTalk.Miss(why: "「内容」是空的") }
        plan.skip = fields.text("不用写", most: 60)
        plan.uses = try fields.rows("用处").prefix(Self.mostUses).enumerated().compactMap { index, one in
            let text = one.text("事", most: 40)
            guard !text.isEmpty else { return nil }
            let makes = one.text("写成", most: 10), note = one.text("写什么", most: 60), asks = one.texts("找", most: 60)
            guard !makes.isEmpty, !note.isEmpty else { throw KeepTalk.Miss(why: "「用处」第 \(index + 1) 件少了「写成」或者「写什么」") }
            let guide = one.text("照哪份").trimmingCharacters(in: ["「", "」"])
            return KeepPlan.Use(id: "u\(index + 1)", text: text, makes: makes, note: note, suggested: one.flag("推荐") && plan.skip.isEmpty,
                                asks: asks.isEmpty ? [text] : Array(asks.prefix(2)), guide: desk.guides.first { $0.name == guide && !guide.isEmpty }?.id)
        }
        guard !plan.uses.isEmpty || !plan.skip.isEmpty else { throw KeepTalk.Miss(why: "「用处」和「不用写」都是空的：写得出用处就写，写不出就说为什么不用写") }
        // 只推荐一件
        if let first = plan.uses.firstIndex(where: \.suggested) { for index in plan.uses.indices { plan.uses[index].suggested = index == first } }
            else if plan.skip.isEmpty, !plan.uses.isEmpty { plan.uses[0].suggested = true }
        guard single else { return plan }
        label(&plan, fields)
        return plan
    }

    /// 原因和分类：他自己标的、放的不动；表里没有的不算，一个都没认出来就照现在的
    private func label(_ plan: inout KeepPlan, _ fields: KeepFields) {
        let picked = fields.texts("原因").compactMap { name in desk.reasons.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }?.id }
        plan.reasons = desk.isMarkedByUser || picked.isEmpty ? desk.marked : Array(Self.unique(picked).prefix(Self.mostReasons))
        let shelves = Self.unique(fields.texts("分类").compactMap { desk.names.find($0, in: desk.shelf) })
        plan.shelves = desk.isPlacedByUser || shelves.isEmpty ? desk.placed : Array(shelves.prefix(Self.mostShelves))
        plan.shelfNote = Self.changed(desk.placed.map(desk.names.path), plan.shelves.map(desk.names.path), fields.text("换分类", most: 40)) ?? ""
        plan.whyGuess = [guess(fields), Self.changed(named(desk.marked), named(plan.reasons), fields.text("换原因", most: 40))].compactMap(\.self).joined()
    }

    /// 猜他为什么收：凭据只认单子里真有的，几条由 himind 数
    private func guess(_ fields: KeepFields) -> String? {
        let known = Set(desk.recent.map(\.key)), proofs = Self.unique(fields.texts("凭据").filter(known.contains))
        let text = Self.bare(fields.text("猜", most: 50)), about = Self.bare(fields.text("凭据讲的", most: 20))
        guard !text.isEmpty, !about.isEmpty, proofs.count > 1 else { return nil }
        return "\(text)：最近存的 \(desk.recent.count) 条里，讲\(about.hasPrefix("讲") ? String(about.dropFirst()) : about)的有 \(proofs.count) 条。"
    }

    /// 换掉了哪几个、为什么；没换的不说
    private static func changed(_ old: [String], _ new: [String], _ why: String) -> String? {
        let gone = old.filter { !new.contains($0) }, fresh = new.filter { !old.contains($0) }
        guard !gone.isEmpty || (!old.isEmpty && !fresh.isEmpty) else { return nil }
        let what = gone.isEmpty ? "加上了\(fresh.map { "「\($0)」" }.joined())" : "\(gone.map { "「\($0)」" }.joined())去掉了", why = bare(why)
        return what + (why.isEmpty ? "。" : "，\(why)。")
    }

    private static func bare(_ text: String) -> String { text.trimmingCharacters(in: ["。", "，", "；", "：", " "]) }
    private static func unique<One: Hashable>(_ all: [One]) -> [One] {
        var had: Set<One> = []
        return all.filter { had.insert($0).inserted }
    }
}
