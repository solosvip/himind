import Foundation

/// AI 写好的一页，还没进知识树（知识库第 42 张）：KeepWriting 读出来，KeepCheck 逐行核对，KnowledgeStore+Keep 写进去
struct KeepDraft: Equatable, Sendable {
    /// 一处出处：哪一条收藏、照抄的哪一句、外文的中文意思。kept 是在原文里核对到的那一句
    struct Cite: Equatable, Sendable {
        var key: String
        var quote: String
        var sense: String
        var kept: KeptQuote?
    }

    /// 一行：一件事。相反的一边、表里的一行也是它
    struct Row: Equatable, Sendable {
        var label = ""
        var text: String
        var kind = Knowledge.Kind.fact
        var cites: [Cite] = []
        /// 没有人直接这么说，是对照几条推出来的
        var derived = false
        /// 相反的一边：谁这么说
        var who = ""
        /// 表里的一行：一格一格
        var cells: [String] = []
        /// 页上原来的一句：和它什么关系
        var was: Was?
    }

    /// 补进旧页时，这几条和页上原来的一句：也这么说、说法相反、现在不这样了
    struct Was: Equatable, Sendable {
        enum Relation: Equatable, Sendable { case same, against, ended }
        var claim: String
        var relation: Relation
    }

    struct Section: Equatable, Sendable {
        var name: String
        var rows: [Row]
    }

    /// 两边说法相反的一件事：各说各的，最后一句说怎么选
    struct Clash: Equatable, Sendable {
        var about: String
        var sides: [Row]
        var choose: String
        /// 页上已经有这处争议了：并进哪一句，只写多出来的几边
        var joins: String?
    }

    struct Table: Equatable, Sendable {
        var section: String
        var head: [String]
        var rows: [Row]
    }

    /// 能直接拿去用的一份：交代单、清单、话术
    struct Handy: Equatable, Sendable {
        var title: String
        var note: String
        var text: String
    }

    struct Left: Equatable, Sendable {
        var title: String
        var why: String
    }

    var line: String
    var sections: [Section] = []
    var clashes: [Clash] = []
    var tables: [Table] = []
    var handy: Handy?
    /// 看图才明白的，带哪几条的原图（来源/平台编号）
    var shots: [String] = []
    var olds: [Row] = []
    var left: [Left] = []

    /// 一行在哪儿：核对没过的照它退回去重写
    enum Spot: Hashable, Sendable { case section(Int, Int), side(Int, Int), table(Int, Int), old(Int) }

    var spots: [Spot] {
        sections.indices.flatMap { one in sections[one].rows.indices.map { Spot.section(one, $0) } }
            + clashes.indices.flatMap { one in clashes[one].sides.indices.map { Spot.side(one, $0) } }
            + tables.indices.flatMap { one in tables[one].rows.indices.map { Spot.table(one, $0) } } + olds.indices.map(Spot.old)
    }

    subscript(spot: Spot) -> Row {
        get {
            switch spot {
            case .section(let one, let row): sections[one].rows[row]
            case .side(let one, let row): clashes[one].sides[row]
            case .table(let one, let row): tables[one].rows[row]
            case .old(let row): olds[row]
            }
        }
        set {
            switch spot {
            case .section(let one, let row): sections[one].rows[row] = newValue
            case .side(let one, let row): clashes[one].sides[row] = newValue
            case .table(let one, let row): tables[one].rows[row] = newValue
            case .old(let row): olds[row] = newValue
            }
        }
    }

    /// 去掉这几行。相反的只剩一边，就不算相反了，整件不写；一行都不剩的节、表也不写
    func without(_ gone: Set<Spot>) -> KeepDraft {
        var draft = self
        func kept(_ rows: [Row], _ spot: (Int) -> Spot) -> [Row] { rows.enumerated().filter { !gone.contains(spot($0.offset)) }.map(\.element) }
        for one in sections.indices { draft.sections[one].rows = kept(sections[one].rows) { .section(one, $0) } }
        for one in clashes.indices { draft.clashes[one].sides = kept(clashes[one].sides) { .side(one, $0) } }
        for one in tables.indices { draft.tables[one].rows = kept(tables[one].rows) { .table(one, $0) } }
        draft.olds = kept(olds, Spot.old)
        draft.sections.removeAll(where: \.rows.isEmpty)
        draft.clashes.removeAll { $0.sides.count < ($0.joins == nil ? 2 : 1) }
        draft.tables.removeAll(where: \.rows.isEmpty)
        return draft
    }

    /// 一行都没有：不算写成
    var isEmpty: Bool { sections.isEmpty && clashes.isEmpty && tables.isEmpty && olds.isEmpty }
    /// 一共几件事
    var count: Int { sections.reduce(0) { $0 + $1.rows.count } + tables.reduce(0) { $0 + $1.rows.count } + olds.count }
}
