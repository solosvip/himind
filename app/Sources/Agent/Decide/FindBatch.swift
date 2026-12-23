import Foundation

// 「找一遍」一次问一批（快速决策和技能第 18 张，2026-12-15 用户定）：以前一条一问，每条都把分类说明再发一遍、来回一趟，
// 用户的 Gemini 免费档问到四十几条就报太频繁。现在照编号取下一批（Library.nextFindBatch），编好号放进同一段材料，
// 题目问「第 3 条收藏的内容适合放进分类 1「露营」吗？」。
// - 一批装几条：不超过 items（20）；题数（条数 × 分类数）不超过模型一次能问的（多了它会拆成几次、每次重发整段材料，反而更费）；
//   材料不超过 chars（2.4 万字：免费档一分钟只给几万个字的输入，一批太大一次就超）。第一条再长也装，不然永远问不出去。
// - 分类和说明在材料开头写一回，题目里只写编号和分类名。
// - 这一批只有一条有字可看：照原来一条一问的样子问（材料、题目和自动放分类一样）。
// - 没字可看的照旧不发，和别的一起往后挪。
struct FindBatch: Sendable {
    /// 照编号排的这几条，没字可看的也在里面
    let works: [Library.FindWork]
    let material: String
    let questions: [String]
    /// 第几道题问的是 works 里第几条的哪个分类
    let slots: [Slot]

    struct Slot: Sendable, Equatable {
        var work: Int
        var category: Int64
    }

    /// 分类在材料开头怎么写：「父」下面的「子」，和它的说明
    struct Place: Sendable, Equatable {
        var place: String
        var note: String?
    }

    static let items = 20
    static let chars = 24_000

    /// 一批装不装得下下一条：第一条怎么都装
    static func fits(_ taken: [Library.FindWork], next: Library.FindWork, questions most: Int, chars limit: Int = FindBatch.chars) -> Bool {
        guard !taken.isEmpty else { return true }
        let all = taken + [next]
        let asked = all.filter(\.asks).map(\.questions.count).reduce(0, +)
        let length = all.compactMap(\.material).map(\.count).reduce(0, +)
        return taken.count < items && asked <= most && length <= limit
    }

    init(_ works: [Library.FindWork], places: [Int64: Place]) {
        self.works = works
        let live = works.indices.filter { works[$0].asks }
        guard live.count > 1 else {
            let one = live.first
            material = one.flatMap { works[$0].material } ?? ""
            questions = one.map { works[$0].questions.map(\.text) } ?? []
            slots = one.map { at in works[at].questions.map { Slot(work: at, category: $0.category) } } ?? []
            return
        }
        var order: [Int64] = []
        for at in live { for question in works[at].questions where !order.contains(question.category) { order.append(question.category) } }
        let number = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0 + 1) })
        let name = { (category: Int64) in places[category]?.place ?? "" }
        var head = ["下面是 \(live.count) 条收藏，每条以「【第几条】」开头。要判断的分类："]
        for category in order {
            let note = places[category]?.note.map { "分类说明：" + $0 } ?? ""
            head.append("分类 \(number[category] ?? 0)：\(name(category))。\(note)")
        }
        let bodies = live.enumerated().map { "【第 \($0.offset + 1) 条】\n" + (works[$0.element].material ?? "") }
        material = (head.joined(separator: "\n") + "\n\n" + bodies.joined(separator: "\n\n"))
        var texts: [String] = []
        var spots: [Slot] = []
        for (index, at) in live.enumerated() {
            for question in works[at].questions {
                let category = question.category
                texts.append("第 \(index + 1) 条收藏的内容适合放进分类 \(number[category] ?? 0)\(name(category))吗？")
                spots.append(Slot(work: at, category: category))
            }
        }
        questions = texts
        slots = spots
    }

    /// 回来的一串答案分回每一条，照那一条自己的题目排（没字可看的是空的）；数目对不上回 nil
    func answers(_ all: [Double?]) -> [[Double?]]? {
        guard all.count == slots.count else { return nil }
        var found: [Int: [Int64: Double]] = [:]
        for (slot, answer) in zip(slots, all) { if let answer { found[slot.work, default: [:]][slot.category] = answer } }
        return works.indices.map { (at: Int) -> [Double?] in
            guard works[at].asks else { return [] }
            return works[at].questions.map { found[at]?[$0.category] }
        }
    }
}

extension Library.FindWork {
    /// 有字可看、有题要问
    var asks: Bool { material != nil && !questions.isEmpty }
}
