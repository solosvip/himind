import Foundation

// 助手的单子里改东西的那几样（助手第 07 张）：列收藏、列分类、改收藏、改分类、撤一批、整理一遍。只认字，不管怎么改（Library+EditOrders、Assistant+Sort）。
extension AssistantOrder {
    /// 要哪些收藏：几样都写的都要满足
    struct Filter: Equatable, Sendable {
        /// 在哪一类里；unsorted 是一类都没放的
        var category: String?
        var unsorted = false
        var source: String?
        /// 哪几天存的，写成 2026-11-03
        var from: String?, to: String?
        var starred: Bool?, read: Bool?
        /// 只要废纸篓里的
        var trashed = false

        var isEmpty: Bool { self == Filter() }
        static let unsortedNames = ["没分类", "没分类的", "未分类", "尚未归类", "未归类"]
    }

    /// 改几条收藏
    struct Change: Equatable, Sendable {
        /// 点名的几条：收藏的编号，或者一份报告（它用到的那几条）；照条件挑的写 filter
        var keys: [String] = []
        var filter: Filter?
        /// 放进哪几类、从哪几类拿出来（写「全部」是都拿出来）
        var into: [String] = [], out: [String] = []
        var star: Bool?, read: Bool?, trash: Bool?
        var reasons: [String] = [], unreasons: [String] = []
        var why: String?

        var isEmpty: Bool { into.isEmpty && out.isEmpty && star == nil && read == nil && trash == nil && reasons.isEmpty && unreasons.isEmpty }
    }

    /// 改一个分类
    struct Shelf: Equatable, Sendable {
        enum Work: Equatable, Sendable {
            case make(under: String?, note: String?)
            case rename(String)
            case note(String)
            /// 空的是挪到最上层
            case move(String)
            case merge(String)
            /// 连小类一起删；不然小类升到最上层
            case remove(children: Bool)
        }
        var name: String
        /// 有自己一套分类的来源（图片、GitHub）；共用的不写
        var source: String?
        var work: [Work]
        var why: String?
    }

    /// 撤一批；only 是只撤哪几处：收藏的编号，或者列出来时是第几处
    struct Undo: Equatable, Sendable {
        var batch: Int64
        var only: [String] = []
        /// 撤了的再改一次
        var redo = false
    }

    /// 整理一遍：没分类的归类，分好的看放没放错
    struct Sorting: Equatable, Sendable {
        var unsorted = false, sorted = false
        /// 只看哪些
        var filter = Filter()
        /// 他还交代了什么
        var ask: String?
    }

    /// 一回最多点名几条
    static let mostNamed = 200

    /// 规矩里教它改东西的那一段
    static let editGuide = """
        他叫你动收藏、动分类的，直接改，不用先问他行不行：每一处 himind 都记着原来的样子，他点一下就撤得回去。只改他说到的，不顺手多改。回：
        {"do":[{"change":["x/123","x/456"],"into":"影像","out":"设计","why":"讲的是拍摄"}]}
        - change 写改哪几条：一串编号；写过的一份报告（"r12"，就是它用到的那几条）；或者照条件挑：{"in":"影像","source":"X","from":"2026-11-03"}，\
        "in" 写「没分类」是一类都没放的。
        - 怎么改，用得着的写：into 放进哪几类；out 从哪几类拿出来，写「全部」是都拿出来；star、read、trash（废纸篓）写 true 或 false；\
        reason 记上哪个收藏原因，unreason 去掉哪个。why 用一句话写为什么。
        - 「挪到」「改放」是 into、out 都写；「也放进」只写 into。
        - 改分类：{"category":"影像","rename":"影视"}。除了 rename，还有 "note" 改说明，"under" 挪到哪个大类下面（空的是挪到最上层），"merge" 并进哪一类，\
        "remove":true 删掉，再加 "children":true 连小类一起删。新建写 {"category":"露营","new":true,"under":"户外","note":"收什么"}。
        - 分类的名字写全，小类写成「AI › 教程」。不知道有哪几类，先 {"categories":true}；要看哪一类里有哪几条，{"list":{"in":"影像"}}，条件的写法和 change 一样。
        - 他说撤回、撤掉：{"undo":"b7"}；只撤几处的加 "only":["x/123"]，也可以写第几处；撤了又要改回去的 {"redo":"b7"}。
        - 他的话后面带着「他标注了几处」的：他在那一批改动里指着几处，各写了一句。照每一句改那一处，还是用 change、category、undo，一回里都写上；\
        没标注的不动。「放某类」「该放某类」就是改放，into、out 都写；「不用归」「拿出来」写 undo，加 only；只说了哪里不对、没说放哪的，\
        照那一条讲什么，从现有的分类里挑最合适的改放。
        - 一回里把要改的都写上。改好了用一两句话说改了什么、几处；有没改成的，说是哪几条、为什么。窗口里跟着就有「撤销」，编号、记在哪、撤得回去都不用说。

        他要把一大片收藏归类，或者看有没有放错的（「把没分类的归一下」「影像里有没有放错的」），别自己一条条改，回：
        {"do":[{"tidy":["没分类的","放错的"]}]}
        - tidy 写他要的：「没分类的」是把它们归好，「放错的」是把分好的看一遍，两样都要就都写。只看一部分的加 "where":{"in":"影像","source":"X"}。\
        他还交代了怎么归，原样写进 "ask"。
        - himind 会一条条另外看，看完告诉他，这一回别的都不用写。
        """

    // MARK: - 认

    /// 不是改东西的那几样是 nil
    static func editing(_ one: JSONValue) throws(Unfit) -> Step? {
        if one["list"] != .null { return .list(try filter(one["list"], "list")) }
        if one["categories"] == .bool(true) { return .categories }
        if one["change"] != .null { return .change(try change(one)) }
        // 提示词的也写着 category（挪到哪一类），先认它
        if one["prompt"] != .null { return .prompts(try prompts(one)) }
        if one["category"] != .null { return .category(try shelf(one)) }
        if one["undo"] != .null { return .undo(try undo(one, "undo")) }
        if one["redo"] != .null { return .undo(try undo(one, "redo")) }
        if one["claim"] != .null { return .claims(try claims(one)) }
        if one["topic"] != .null { return .page(try page(one)) }
        return nil
    }

    static func sorting(_ one: JSONValue) throws(Unfit) -> Sorting {
        let asked = names(one["tidy"])
        var sorting = Sorting(unsorted: asked.contains { Filter.unsortedNames.contains($0) }, sorted: asked.contains { ["放错的", "分好的"].contains($0) })
        sorting.filter = try filter(one["where"] == .null ? .object([:]) : one["where"], "where")
        sorting.ask = text(one["ask"])
        // 说了是哪一类的，就是看那一类里放没放错
        if sorting.filter.unsorted { (sorting.unsorted, sorting.filter.unsorted) = (true, false) }
        if sorting.filter.category != nil { sorting.sorted = true }
        guard sorting.unsorted || sorting.sorted else { throw Unfit(why: "tidy 里写要整理哪些：\"没分类的\"、\"放错的\"，或者两样都写") }
        return sorting
    }

    private static func change(_ one: JSONValue) throws(Unfit) -> Change {
        var change = Change(into: names(one["into"]), out: names(one["out"]), star: bool(one["star"]), read: bool(one["read"]), trash: bool(one["trash"]),
                            reasons: names(one["reason"]), unreasons: names(one["unreason"]), why: text(one["why"]))
        if case .object = one["change"] {
            let filter = try filter(one["change"], "change")
            guard !filter.isEmpty else { throw Unfit(why: "change 要写改哪几条的编号，或者照什么条件挑") }
            change.filter = filter
        } else {
            change.keys = names(one["change"])
            guard !change.keys.isEmpty else { throw Unfit(why: "change 要写改哪几条的编号，或者照什么条件挑") }
            guard change.keys.count <= mostNamed else { throw Unfit(why: "一回最多点名 \(mostNamed) 条，再多就写条件") }
        }
        guard !change.isEmpty else { throw Unfit(why: "没写怎么改：into、out、star、read、trash、reason 至少写一样") }
        return change
    }

    private static func shelf(_ one: JSONValue) throws(Unfit) -> Shelf {
        guard let name = text(one["category"]) else { throw Unfit(why: "category 要写是哪个分类") }
        var work: [Shelf.Work] = []
        if one["new"] == .bool(true) {
            work.append(.make(under: text(one["under"]), note: text(one["note"])))
        } else {
            if let new = text(one["rename"]) { work.append(.rename(new)) }
            if let note = one["note"].string { work.append(.note(note.trimmingCharacters(in: .whitespacesAndNewlines))) }
            if let under = one["under"].string { work.append(.move(under.trimmingCharacters(in: .whitespacesAndNewlines))) }
            if let other = text(one["merge"]) { work.append(.merge(other)) }
            if one["remove"] == .bool(true) { work.append(.remove(children: one["children"] == .bool(true))) }
        }
        guard !work.isEmpty else { throw Unfit(why: "没写怎么改这个分类：new、rename、note、under、merge、remove 写一样") }
        return Shelf(name: name, source: text(one["source"]), work: work, why: text(one["why"]))
    }

    private static func undo(_ one: JSONValue, _ word: String) throws(Unfit) -> Undo {
        guard let id = text(one[word]).flatMap({ $0.wholeMatch(of: /b([0-9]+)/) }).flatMap({ Int64($0.output.1) }) else {
            throw Unfit(why: "\(word) 要写是哪一批，像 b7；替他点的一样，像 d41")
        }
        return Undo(batch: id, only: names(one["only"]), redo: word == "redo")
    }

    static func filter(_ one: JSONValue, _ name: String) throws(Unfit) -> Filter {
        guard case .object = one else { throw Unfit(why: "\(name) 要写成 {\"in\":\"分类\",\"source\":\"平台\"} 这样，几样条件挑着写") }
        var filter = Filter(category: text(one["in"]), source: text(one["source"]), from: text(one["from"]), to: text(one["to"]),
                            starred: bool(one["starred"]), read: bool(one["read"]), trashed: one["trashed"] == .bool(true))
        if let category = filter.category, Filter.unsortedNames.contains(category) { (filter.category, filter.unsorted) = (nil, true) }
        return filter
    }

    /// 一个名字，或者一串
    static func names(_ value: JSONValue) -> [String] {
        var had: Set<String> = []
        return (value.array ?? [value]).compactMap(text).filter { had.insert($0).inserted }
    }

    static func text(_ value: JSONValue) -> String? {
        let text = (value.string ?? value.int.map(String.init) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    static func bool(_ value: JSONValue) -> Bool? {
        if case .bool(let on) = value { on } else { nil }
    }
}
