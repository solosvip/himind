import Foundation

/// 写一页（知识库第 42 张）：为他以后要做的一件事，把这几条收藏里用得上的，一行一件事地写下来，每一行照抄原话作凭据。
/// 补进已经有的一页时只写新的；页上原来的一句，说它是又有人这么说、说法相反，还是不算数了。
struct KeepWriting: Sendable {
    /// 已经有的那一页：一句一行，前面是那一句的编号
    struct Old: Sendable {
        let id: String, name: String, body: String
        let claims: Set<String>
        var clashes: [KeepClash] = []
    }

    static let mostSections = 6, mostRows = 9, mostClashes = 3, mostTables = 2, mostShots = 3

    let use: KeepPlan.Use
    /// 开头那条是什么内容
    let told: String
    /// 他交代的（只要做法）：照办，不写进页里；他自己写的想法：himind 放进页里
    var order = ""
    var idea = ""
    var guide: KeepDesk.Guide?
    /// 开头的那条在最前，再是他勾着的几条
    var materials: [ReportMaterial]
    var old: Old?

    /// 挑长文里的哪几段带着：照这件事挑
    var topic: String { [use.text, use.note, use.page].filter { !$0.isEmpty }.joined(separator: "\n") }

    func ask(_ texts: [String]) -> String {
        let notes = use.ties.filter { tie in !tie.note.isEmpty && materials.contains { $0.source.key == tie.key } }.map { "- \($0.key)：\($0.note)" }
        let mine = [idea.isEmpty ? nil : "他自己的想法：「\(idea)」。himind 会原样放进页里，你不用重复，也不用评；照着它想要什么去挑。",
                    order.isEmpty ? nil : "他交代：「\(order)」。照办，不写进页里。",
                    guide.map { "他自己写过这种内容怎么整理，取它想留下的是哪几样；怎么排、交什么格式，照下面的：\n\($0.text.prefix(1_500))" }].compactMap(\.self)
        return ([head, mine.joined(separator: "\n"),
                 "材料（第一条是他点开的那条）：\n\n" + AssistantHands.wrapped(zip(materials, texts).map(KeepScript.material)),
                 notes.isEmpty ? "" : "先前看过，它们各带来什么：\n" + notes.joined(separator: "\n"),
                 "怎么写：\n" + Self.numbered(rules), "交这一个 JSON：\n" + sample]).filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    private var head: String {
        guard let old else {
            return """
                写知识库里的一页，给他以后做这件事的时候用：「\(use.text)」
                这一页叫「\(use.page)」，写成\(use.makes)，从材料里留下：\(use.note)
                """
        }
        return """
            往知识库里已经有的一页里补东西。这一页叫「\(old.name)」\(use.text == old.name ? "" : "，他以后做这件事的时候用：「\(use.text)」")
            现在页上写着（每一行前面是它的编号）：
            \(AssistantHands.wrapped([old.body]))
            """
    }

    private var rules: [String] {
        let fresh = """
            「节」：二到五节，节名照这件事起，一看就知道里面是什么，照先后排：做法类的像「交出去以前」「怎么验收」「出错以后」，比较类的像「各要花多少」「什么情况选哪个」。\
            不用「概述」「背景」「总结」「核心要点」。一节两到七行。
            """
        let adding = "只写页上还没有的。放得进现有的节的，「节」照抄它的名字；放不进的才起新的。页上已经有的意思不再写一遍，写在「旧的」里。"
        let all: [String?] = [
            "打开这一页的人手上正要做「\(use.text)」，他要能直接照着用的东西，不是读后感，也不是这几条的摘要。用不上的不写，宁可少。",
            old == nil ? "「一句」：这一页最要紧的一句话，六十字以内，直接说结论：该怎么做、选哪个、凭什么。不写「本页介绍了……」。"
                : "「一句」：补上以后，页首那句话不对了，才写新的；还对就空着。",
            old == nil ? fresh : adding,
            """
            一行只说一件事。「名」二到八个字，是这一行在说哪一样；「句」四十个字以内，说清做什么、做到什么程度，原文给了条件、数目、反例的带上。\
            「很重要」「要注意」「因人而异」这种没有内容的不写。「类」四选一：做法、事实、数据、观点（作者自己的看法、判断）。
            """,
            kinds,
            """
            「出处」：每一行都要有。「编号」是哪一条；「原话」从那一条里一字不差抄一小句，十到六十个字，撑得住这一行；几条都这么说的，各抄一句。\
            原话不是中文的，「意思」写它的中文意思；是中文的，「意思」空着。
            """,
            "没有人直接这么说、是你对照几条推出来的，「联想」写 true，「出处」写你凭的是哪几句。一页最多三行，要真帮得上他。",
            "数照原文写，不改、不换算、不自己加起来。作者说自己赚了多少、涨了多少的，写明是他自己说的；他在卖课、卖东西、放推荐链接的，写一行提醒。",
            "「相反」：两条说法对不上、照哪个做结果不一样的，不硬合成一句，写在这里，不在「节」里再写：两边各写「说」（四个字左右，这一边的主张）、「谁」、「句」、「出处」；"
                + "「怎么选」写看什么来定，定不了就写定不了、差什么。没有就空着。"
                + (old?.clashes.isEmpty == false ? "页上「有争议」里已经写着的那件事不另写一份：「哪件事」照抄它的名字，「两边」里只写页上还没有的说法，一边也行；没有新的说法就不写。" : ""),
            "「表」：几样东西放在一起比，或者一查就要数的，才用表，二到四列，每格十几个字；「节」是这张表的名字。用了表的，不在「节」里再写一遍。没有就空着。",
            "「拿去用」：做这件事要发给别人、发给 AI、或者自己照着填的一份东西（交代单、清单、话术、提示词），材料里有现成的或者拼得出来的才写；要他自己填的写成〔……〕。没有就空着。",
            "「原图」：不看图、不看片子就不明白的，写是哪几条的编号，最多 \(Self.mostShots) 条。没有就空着。",
            "「没写进来」：材料里有、这一页没收的，写是什么、为什么没收（各十几个字），最多三样。没有就空着。",
            old == nil ? nil : """
                「旧的」：材料说到了页上原来的哪一行。「行」照抄它的编号；「关系」三选一：一样（又有人这么说）、相反（说法对不上，「说」写对不上在哪）、\
                过时（材料清清楚楚说现在不是这样了，「说」写为什么）。「出处」同上。只写真说到了的。
                """,
        ]
        return all.compactMap(\.self)
    }

    /// 各种内容各写什么：写成什么词是它自己起的，所以全给它，照像的那种写
    private var kinds: String {
        """
        照它是哪一种内容来写：
           · 做法：照先后，每一步写做什么、做到什么样算好、哪里容易错。
           · 看法、判断的依据：先写他主张什么，再写他凭什么，最后写什么情况下不成立。
           · 数、行情、事实：数写全，多少、哪天的、谁说的、怎么来的；几个数能放在一起比的用表。
           · 工具、资料、地方：它能干什么、怎么开始、要不要钱、什么时候不该用它。
           · 灵感、作品、写法：好在哪一处，换到他自己的事上怎么用，写成一招；「很有感染力」这种夸的话不写。
        """
    }

    private static func numbered(_ rules: [String]) -> String { rules.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n") }

    private var sample: String {
        let cite = #"[{"编号":"……","原话":"……","意思":""}]"#
        let olds = old == nil ? "" : #""旧的":[{"行":"……","关系":"一样","说":"","出处":\#(cite)}],"#
        return #"{"一句":"……","节":[{"节":"……","行":[{"名":"……","句":"……","类":"做法","出处":\#(cite),"联想":false}]}],"#
            + #""相反":[{"哪件事":"……","两边":[{"说":"……","谁":"……","句":"……","出处":\#(cite)}],"怎么选":"……"}],"#
            + #""表":[{"节":"……","头":["……","……"],"行":[{"格":["……","……"],"出处":\#(cite)}]}],\#(olds)"#
            + #""拿去用":{"题目":"","说明":"","正文":""},"原图":[],"没写进来":[{"什么":"……","为什么":"……"}]}"#
    }

    // MARK: - 认

    func read(_ fields: KeepFields) throws -> KeepDraft {
        let fields = fields.naming(materials.map { ($0.source.key, $0.source.author ?? KeepWords.brief($0.source.title)) })
        var draft = KeepDraft(line: KnowledgeWording.ended(fields.text("一句", most: 120)))
        guard old != nil || !draft.line.isEmpty else { throw KeepTalk.Miss(why: "「一句」是空的") }
        // 同一节写了两回的并成一节
        for one in fields.rows("节").prefix(Self.mostSections * 2) {
            let rows = one.rows("行").compactMap(Self.row), name = Self.section(one.text("节", most: 16))
            guard !rows.isEmpty else { continue }
            if let at = draft.sections.firstIndex(where: { $0.name == name }) {
                draft.sections[at].rows += rows
            } else {
                draft.sections.append(.init(name: name, rows: rows))
            }
        }
        draft.sections = draft.sections.prefix(Self.mostSections).map { .init(name: $0.name, rows: Array($0.rows.prefix(Self.mostRows))) }
        draft.clashes = fields.rows("相反").prefix(Self.mostClashes).compactMap { one in
            let sides = one.rows("两边").compactMap { side -> KeepDraft.Row? in
                guard var row = Self.row(side) else { return nil }
                (row.label, row.who) = (side.text("说", most: 12), side.text("谁", most: 20))
                return row
            }
            let about = Self.bare(one.text("哪件事", most: 30))
            let joins = old?.clashes.first { $0.isNamed(about) }?.claim
            guard !about.isEmpty, sides.count >= (joins == nil ? 2 : 1) else { return nil }
            return .init(about: about, sides: sides, choose: KnowledgeWording.ended(one.text("怎么选", most: 120)), joins: joins)
        }
        draft.tables = fields.rows("表").prefix(Self.mostTables).compactMap(Self.table)
        let handy = (fields.rows("拿去用").first ?? .init(.null)), text = handy.whole("正文")
        if !text.isEmpty {
            let title = Self.bare(handy.text("题目", most: 20)).orNil ?? "拿去用"
            draft.handy = .init(title: title, note: KnowledgeWording.ended(handy.text("说明", most: 40)), text: text)
        }
        let keys = materials.map(\.source.key)
        draft.shots = keys.filter(Set(fields.texts("原图")).contains).prefix(Self.mostShots).map(\.self)
        draft.left = fields.rows("没写进来").prefix(3).compactMap { one in
            let what = Self.bare(one.text("什么", most: 30))
            return what.isEmpty ? nil : .init(title: what, why: Self.bare(one.text("为什么", most: 40)))
        }
        if let old {
            draft.olds = fields.rows("旧的").compactMap { one in
                guard let claim = old.claims.first(where: one.text("行").contains), let relation = Self.relations[one.text("关系")] else { return nil }
                return .init(text: KnowledgeWording.ended(one.text("说", most: 60)), cites: Self.cites(one), was: .init(claim: claim, relation: relation))
            }
        }
        guard !draft.isEmpty else { throw KeepTalk.Miss(why: old == nil ? "一行都没有写" : "「节」「旧的」都是空的，材料里有页上没有的就写进去") }
        return draft
    }

    private static let relations: [String: KeepDraft.Was.Relation] = ["一样": .same, "相反": .against, "过时": .ended]

    private static func row(_ one: KeepFields) -> KeepDraft.Row? {
        let text = KnowledgeWording.ended(one.text("句", most: 120))
        guard !text.isEmpty else { return nil }
        return .init(label: bare(one.text("名", most: 14)), text: text, kind: Knowledge.Kind(rawValue: one.text("类")) ?? .fact, cites: cites(one),
                     derived: one.flag("联想"))
    }

    private static func table(_ one: KeepFields) -> KeepDraft.Table? {
        let head = (one.raw["头"].array ?? []).map { $0.string ?? "" }
        guard (2...5).contains(head.count) else { return nil }
        let rows = one.rows("行").prefix(12).compactMap { row -> KeepDraft.Row? in
            let cells = Self.cells(row, head.count)
            return cells.allSatisfy(\.isEmpty) ? nil : .init(text: cells.joined(separator: "，"), kind: .data, cites: cites(row), cells: cells)
        }
        return rows.isEmpty ? nil : .init(section: section(one.text("节", most: 16)), head: head, rows: Array(rows))
    }

    /// 一格一格对着表头：少了的补空的
    static func cells(_ row: KeepFields, _ count: Int) -> [String] {
        let cells = (row.raw["格"].array ?? []).map { KeepFields(.object(["格": $0]), names: row.names).text("格", most: 60) }
        return (0..<count).map { cells.indices.contains($0) ? cells[$0] : "" }
    }

    static func cites(_ one: KeepFields) -> [KeepDraft.Cite] {
        one.rows("出处").prefix(4).compactMap { cite in
            let key = cite.text("编号"), quote = cite.whole("原话")
            return key.isEmpty && quote.isEmpty ? nil : .init(key: key, quote: quote, sense: KnowledgeWording.ended(cite.text("意思", most: 120)))
        }
    }

    /// 这几个名字页上另有用处，不让它拿来当节名
    private static func section(_ name: String) -> String {
        let name = bare(name)
        return name.isEmpty || KnowledgePage.sections.contains(name) || name == KnowledgePage.old ? StudyDraft.basics : name
    }

    static func bare(_ text: String) -> String { text.trimmingCharacters(in: CharacterSet(charactersIn: "「」《》\"。，；： ")) }
}
