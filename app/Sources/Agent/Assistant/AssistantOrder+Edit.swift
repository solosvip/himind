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

    // MARK: - 认

    /// 不是改东西的那几样是 nil
    static func editing(_ one: JSONValue) throws(Unfit) -> Step? {
        if one["list"] != .null { return .list(try filter(one["list"], "list")) }
        if one["categories"] == .bool(true) { return .categories }
        if one["change"] != .null { return .change(try change(one)) }
        if one["category"] != .null { return .category(try shelf(one)) }
        if one["undo"] != .null { return .undo(try undo(one, "undo")) }
        if one["redo"] != .null { return .undo(try undo(one, "redo")) }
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
            throw Unfit(why: "\(word) 要写是哪一批，像 b7")
        }
        return Undo(batch: id, only: names(one["only"]), redo: word == "redo")
    }

    private static func filter(_ one: JSONValue, _ name: String) throws(Unfit) -> Filter {
        guard case .object = one else { throw Unfit(why: "\(name) 要写成 {\"in\":\"分类\",\"source\":\"平台\"} 这样，几样条件挑着写") }
        var filter = Filter(category: text(one["in"]), source: text(one["source"]), from: text(one["from"]), to: text(one["to"]),
                            starred: bool(one["starred"]), read: bool(one["read"]), trashed: one["trashed"] == .bool(true))
        if let category = filter.category, Filter.unsortedNames.contains(category) { (filter.category, filter.unsorted) = (nil, true) }
        return filter
    }

    /// 一个名字，或者一串
    private static func names(_ value: JSONValue) -> [String] {
        var had: Set<String> = []
        return (value.array ?? [value]).compactMap(text).filter { had.insert($0).inserted }
    }

    private static func text(_ value: JSONValue) -> String? {
        let text = (value.string ?? value.int.map(String.init) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    private static func bool(_ value: JSONValue) -> Bool? {
        if case .bool(let on) = value { on } else { nil }
    }
}
