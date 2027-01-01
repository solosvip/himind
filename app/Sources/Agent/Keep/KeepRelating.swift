import Foundation

/// 第二问：照想到的几件事，看在收藏里找到的哪几条能一起写进来、哪里说法相反、还缺什么，写成哪一页。编号、主干都核对过，对不上的不摆
struct KeepRelating: Sendable {
    /// 找到的一条：给它看开头和最像的那一段
    struct Found: Sendable {
        let key: String, title: String, author: String?, text: String
    }

    /// 知识树上已经有的一页
    struct Page: Sendable {
        let id: String, name: String, line: String
    }

    /// 在收藏里最多找几条、一条给它看多少字、一件事最多列几条
    static let mostFound = 24, excerpt = 650, mostTies = 8, mostGaps = 3
    static let longestName = 16

    let desk: KeepDesk
    var found: [Found]
    var pages: [Page]
    var trunks: [String]
    /// 都对不上时放哪：这一条的分类
    var home: String

    static let steps = """
        - 「收藏」：找到的这些里，哪几条和这件事有关，要紧的在前，最多 \(mostTies) 条。「关系」四选一：
          · 补充：多讲了开头那条没有的一样，而且做这件事用得上
          · 相反：和开头那条、或者和别的一条，说法对不上，照哪个做结果不一样
          · 一样：讲的差不多，没有新的
          · 不大：乍看像，其实帮不上这件事
          「说」二十五个字以内，写它多讲的是哪一样、哪里对不上、为什么帮不上。「补充了更多细节」这种看不出内容的话不写。
          名字里有同一个词，不等于讲同一件事：看它真在讲什么。只给了最像的一段，看不准的不列。一条都没有就空着。
        - 「还缺」：真去做这件事，还有哪几样绕不开、可这几条都没讲到的，最多 \(mostGaps) 样，具体说缺什么，三十个字以内。都讲到了就空着。
        - 「页名」：十二个字以内，一看名字就知道打开是干什么用的。不写「指南」「大全」「笔记」「方法论」。
        """

    /// fresh：前面没说过开头那条（会话断了重开），一起带上
    func ask(_ plan: KeepPlan, _ uses: [KeepPlan.Use], _ room: Int, fresh: Bool) -> String {
        var parts: [String] = []
        if fresh {
            parts.append("他要把这一条整理进知识库：\n\n\(KeepScript.heads(desk, in: room * 2 / 3))\n\n你看过以后说：\(plan.told)")
        }
        parts.append("他以后可能做的几件事：\n" + uses.map { "- \($0.id)「\($0.text)」，写成\($0.makes)：\($0.note)" }.joined(separator: "\n"))
        let others = desk.heads.dropFirst().map(\.source.key)
        if !others.isEmpty { parts.append("他选中了几条一起整理，\(others.joined(separator: "、"))也要列在「收藏」里，写它们各带来什么。") }
        let shown = trimmed(to: fresh ? room / 3 : room)
        parts.append(shown.isEmpty ? "在他全部收藏里找了一遍，没有找到别的。" : "himind 拿这几件事在他全部收藏里找了一遍，找到这些（每条只有开头和最像的一段）：\n\n"
            + AssistantHands.wrapped(shown.map { "# 编号 \($0.key)《\($0.title)》\n\($0.text)" }))
        if !pages.isEmpty {
            parts.append("他的知识树上已经有的页：\n" + pages.map { "\($0.id)「\($0.name)」" + ($0.line.isEmpty ? "" : "：\($0.line.prefix(60))") }.joined(separator: "\n"))
        }
        parts.append("知识树的主干：\(trunks.joined(separator: "、"))")
        parts.append("""
            一件事一件事地想，每一件写这几格：
            \(Self.steps)
            \(pages.isEmpty ? "" : "- 「接到」：已经有的页里，有一页讲的就是这件事，写它的编号；只是沾边的不算。没有就空着。\n")\
            - 「放在」：放在哪根主干下面，从上面挑一个，照抄。
            """)
        parts.append("交这一个 JSON，「号」照抄：\n"
            + #"{"用处":[{"号":"\#(uses.first?.id ?? "u1")","收藏":[{"编号":"……","关系":"补充","说":"……"}],"还缺":["……"],"页名":"……","接到":"","放在":"……"}]}"#)
        return parts.joined(separator: "\n\n")
    }

    /// 材料太长就从最不像的那头去掉几条
    private func trimmed(to room: Int) -> [Found] {
        var left = room
        return Array(found.prefix { one in
            left -= one.text.count
            return left >= 0
        })
    }

    /// 补进已经有的一页：几条新来的各带来什么，一问就齐
    func ask(adding page: Page, _ body: String, _ room: Int) -> String {
        """
        他的知识树上有这一页，要把下面几条收藏补进去：

        \(AssistantHands.wrapped(["# 已经有的这一页：\(page.name)\n\(body.prefix(room / 3))"]))

        要补的：

        \(KeepScript.heads(desk, in: room * 2 / 3))

        想清楚这几样：
        - 「内容」：这几条给这一页带来什么，一两句话。没有新的就直说。
        - 「收藏」：一条一条写。「关系」四选一：补充（多讲了页上没有的）、相反（和页上的哪一句对不上）、一样（页上都有了）、不大（帮不上这一页）。\
        「说」二十五个字以内，写它多讲的是哪一样、哪里对不上。
        - 「还缺」：补上这几条以后，这一页讲的事还缺什么，最多 \(Self.mostGaps) 样，三十个字以内。没有就空着。
        - 「不用写」：几条都没有新的，用一句话说为什么；有新的就空着。

        交这一个 JSON：
        {"内容":"……","收藏":[{"编号":"……","关系":"补充","说":"……"}],"还缺":["……"],"不用写":""}
        """
    }

    // MARK: - 认

    /// 照号把每件事的几格填上。漏了的那件问它再要
    func read(_ fields: KeepFields, _ uses: [KeepPlan.Use]) throws -> [KeepPlan.Use] {
        let rows = named(fields).rows("用处")
        return try uses.enumerated().map { index, use in
            // 只有一件的，号写错了也是它
            guard let one = rows.first(where: { $0.text("号") == use.id }) ?? (uses.count == 1 ? rows.first : nil) else {
                throw KeepTalk.Miss(why: "「用处」里少了 \(use.id)")
            }
            var use = use
            use.page = Self.name(one.text("页名"))
            guard !use.page.isEmpty else { throw KeepTalk.Miss(why: "\(use.id) 的「页名」是空的") }
            (use.ties, use.gaps) = (ties(one), gaps(one))
            let joined = one.text("接到")
            use.topic = pages.first { joined.contains($0.id) }?.id ?? pages.first { Self.key($0.name) == Self.key(use.page) }?.id
            if let topic = use.topic, let page = pages.first(where: { $0.id == topic }) { use.page = page.name }
            let trunk = one.text("放在")
            use.trunk = trunks.first { Self.key($0) == Self.key(trunk) } ?? home
            return use
        }
    }

    /// 补进旧页的：只有一件事，就是这一页
    func read(_ fields: KeepFields, adding page: Page) throws -> KeepPlan {
        let fields = named(fields)
        var plan = KeepPlan(heads: desk.heads.map(\.source.key), topic: page.id)
        plan.told = KeepWords.sentence(fields.text("内容", most: 160))
        guard !plan.told.isEmpty else { throw KeepTalk.Miss(why: "「内容」是空的") }
        plan.skip = fields.text("不用写", most: 60)
        var use = KeepPlan.Use(id: KeepPlan.page, text: page.name, makes: "", note: "", suggested: true, page: page.name, topic: page.id)
        (use.ties, use.gaps) = (ties(fields, all: true), gaps(fields))
        plan.uses = [use]
        return plan
    }

    private func named(_ fields: KeepFields) -> KeepFields {
        fields.naming(desk.heads.map { ($0.source.key, $0.source.author ?? KeepWords.brief($0.source.title)) } + found
            .map { ($0.key, $0.author ?? KeepWords.brief($0.title)) })
    }

    private func ties(_ fields: KeepFields, all: Bool = false) -> [KeepPlan.Tie] {
        let heads = desk.heads.map(\.source.key), picked = Set(all ? heads : Array(heads.dropFirst())), known = picked.union(found.map(\.key))
        var had: Set<String> = []
        var ties = fields.rows("收藏").compactMap { one -> KeepPlan.Tie? in
            let key = one.text("编号")
            guard known.contains(key), had.insert(key).inserted, let relation = Self.relations[one.text("关系")] else { return nil }
            return .init(key: key, relation: relation, note: KnowledgeWording.ended(one.text("说", most: 50)), isPicked: picked.contains(key) && !all)
        }
        // 他选中的，它漏说了也列着
        ties += (all ? heads : Array(heads.dropFirst())).filter { !had.contains($0) }.map { .init(key: $0, relation: .adds, note: "", isPicked: !all) }
        return ties.filter(\.isPicked) + ties.filter { !$0.isPicked }.prefix(all ? .max : Self.mostTies)
    }

    private func gaps(_ fields: KeepFields) -> [String] { fields.texts("还缺", most: 60).prefix(Self.mostGaps).map(KnowledgeWording.ended) }

    static let relations: [String: KeepPlan.Relation] = ["补充": .adds, "相反": .against, "一样": .same, "不大": .aside]

    static func name(_ text: String) -> String {
        let name = text.trimmingCharacters(in: CharacterSet(charactersIn: "「」《》\"。 "))
        return name.count > longestName * 2 ? String(name.prefix(longestName * 2)) : name
    }

    static func key(_ name: String) -> String { String(name.lowercased().filter { $0.isLetter || $0.isNumber }) }
}
