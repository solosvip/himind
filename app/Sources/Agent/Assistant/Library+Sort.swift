import Foundation
import Shared

// 归一遍类（助手第 07 张）在资料库这边的几步：挑出要看的、给它看哪些字、照它说的放、最后建新分类。
// 看的那会儿用户自己动过的、自动归类刚放好的，照用户和它的，不动。
extension Library {
    struct SortWork: Sendable {
        /// 同一套分类的放一起看：没分类的在前
        struct Group: Sendable {
            let source: String?
            var ids: [Int64]
        }
        let title: String
        let groups: [Group]
        /// 里面没分类的几条
        let unsorted: Int
        var total: Int { groups.reduce(0) { $0 + $1.ids.count } }
    }

    func sortWork(_ one: AssistantOrder.Sorting) throws -> SortWork {
        var open = one.filter
        open.unsorted = true
        let unsorted = one.filter.category == nil ? try picked(open) : [], had = Set(unsorted)
        let sorted = one.sorted ? try picked(one.filter).filter { !had.contains($0) } : [], ids = (one.unsorted ? unsorted : []) + sorted
        return .init(title: Self.title(of: one), groups: try trays(ids), unsorted: one.unsorted ? unsorted.count : 0)
    }

    /// 用同一套分类的放一起
    func trays(_ ids: [Int64]) throws -> [SortWork.Group] {
        let groups = try Dictionary(grouping: ids) { try database.categories.set(of: $0) }
        return ([nil] + CategoryAPI.own).compactMap { source in groups[source].map { .init(source: source, ids: $0) } }
    }

    private static func title(of one: AssistantOrder.Sorting) -> String {
        let place = one.filter.category.map { "「\($0)」" } ?? one.filter.source ?? ""
        switch (one.unsorted, one.sorted) {
        case (true, true): return "整理\(place)尚未归类的和放错的"
        case (true, false): return "整理\(place)尚未归类的"
        default: return "检查\(place)放错的分类"
        }
    }

    func beginSort(_ work: SortWork, _ one: AssistantOrder.Sorting, by: EditBy) throws -> Int64 {
        var was = try filedNow(one.filter)
        // 只看放错的，没分类的有几条和它不相干
        was.unsorted = work.unsorted
        let id = try database.together {
            try database.edits.begin(.sort, work.title, line: by.line, model: by.model, total: work.total, was: was, at: now())
        }
        sortingNow = id
        changes.recordAssistant()
        return id
    }

    func endSort(_ id: Int64, _ state: EditAPI.Batch.State, problem: String? = nil) throws {
        sortingNow = nil
        try database.edits.end(id, state, problem: problem, at: now())
        changes.recordAssistant()
    }

    func sortScript(_ group: SortWork.Group, said: String, ask: String?) throws -> SortScript {
        .init(names: CategoryNames(try database.categories.all()), source: group.source, counts: try database.categories.counts(), said: said, ask: ask)
    }

    /// 给它看的几条；放进了废纸篓、标了「不给其他 AI 看」的跳过
    func sortItems(_ ids: [Int64]) throws -> [SortScript.Item] {
        let items = Dictionary(uniqueKeysWithValues: try lookup(ids).map { ($0.id, $0) }), marks = try database.marks.states(ids)
        let homes = try database.categories.of(ids)
        return try ids.compactMap { id in
            guard let item = items[id], marks[id]?.withheld == false, try database.trash.isTrashed(id) == false else { return nil }
            let facts = [source(item.source)?.folder ?? item.source, item.authorName, LocalTime.day(item.savedAt, timeZone)].filter { !$0.isEmpty }
            let text = (try? sortText(id)) ?? ""
            return .init(id: id, facts: facts.joined(separator: "｜"), text: text.isEmpty ? KnowledgeStore.title(item.lead) : text, homes: homes[id] ?? [])
        }
    }

    /// 一条给它看多少字
    static let sortLength = 400

    /// 正文、文字稿的头尾；字太少的带上图里认出来的
    private func sortText(_ id: Int64) throws -> String {
        guard let item = try database.detailItem(id), let source = self.source(item.source) else { return "" }
        let folder = root.appending(path: item.folder, directoryHint: .isDirectory)
        guard let raw = try existingRawData(in: folder) else { return "" }
        let contents = try source.adapter.contents(raw, saved: item.savedAt, timeZone: timeZone, annotations: Annotations.read(in: folder))
        let passages = contents.passages.filter { !$0.comment }, words = passages.filter { $0.media == nil }.map(\.text).joined(separator: "\n")
        guard words.count < Self.sortLength / 4 else { return Self.headAndTail(words, most: Self.sortLength) }
        return Self.headAndTail(passages.map(\.text).joined(separator: "\n"), most: Self.sortLength).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - 照它说的放

    /// 看完一趟；seen 是一共看了几条
    func sorted(_ answers: [(item: SortScript.Item, answer: SortScript.Answer)], seen: Int, in batch: Int64, by model: String) throws {
        var touched = Touched()
        try database.together {
            for (item, answer) in answers {
                switch answer.verdict {
                case .right, .fresh: break
                case .place(let places): try settle(item, in: places, why: answer.why, batch, model, &touched)
                case .unsure(let places):
                    guard item.homes.isEmpty, try stays(item) else { continue }
                    try database.edits.add(nil, item: item.id, options: try places.map(database.categories.place), why: answer.why, to: batch, at: now())
                }
            }
            try database.edits.see(batch, seen)
        }
        tell(touched)
    }

    /// 看完以后定下来的几个新分类：建好、放进去。没建的那几条算拿不准
    func sorted(_ fresh: [SortScript.Fresh], _ wanted: [String: [(item: SortScript.Item, why: String?)]], in source: String?, _ batch: Int64,
                by model: String) throws {
        var touched = Touched(), left = wanted
        try database.together {
            for one in fresh {
                let items = one.from.flatMap { left[$0] ?? [] }
                guard one.known != nil || items.count >= SortScript.fewest, let place = try shelf(one, in: source, batch) else { continue }
                if one.known == nil { touched.categories = true }
                for (item, why) in items { try settle(item, in: [place], why: why, batch, model, &touched) }
                one.from.forEach { left[$0] = nil }
            }
            for (item, why) in left.sorted(by: { $0.key < $1.key }).flatMap(\.value) where try item.homes.isEmpty && stays(item) {
                try database.edits.add(nil, item: item.id, why: why, to: batch, at: now())
            }
        }
        tell(touched)
    }

    private func shelf(_ one: SortScript.Fresh, in source: String?, _ batch: Int64) throws -> Int64? {
        if let known = one.known { return known }
        do {
            let made = try database.categories.create(one.name, under: one.under, in: source, at: now())
            if let note = one.note { _ = try database.categories.setNote(made.id, to: String(note.prefix(CategoryAPI.maxNote))) }
            try database.edits.add(.made(try database.categories.place(made.id), nil), item: nil, why: one.note, to: batch, at: now())
            return made.id
        } catch let problem as ItemCategories.Problem {
            AgentLog.write("助手：新分类「\(one.name)」没建成：\(problem.message)")
            return nil
        }
    }

    private func settle(_ item: SortScript.Item, in places: [Int64], why: String?, _ batch: Int64, _ model: String, _ touched: inout Touched) throws {
        guard try stays(item) else { return }
        let done = try database.categories.refile(item.id, out: item.homes.filter { !places.contains($0) }, into: places, by: model, at: now())
        guard !done.isEmpty else { return }
        try database.edits.add(.filed(done), item: item.id, why: why, to: batch, at: now())
        touched.items.insert(item.id)
    }

    /// 还是给它看的时候那样：没被挪过，也没进废纸篓
    private func stays(_ item: SortScript.Item) throws -> Bool {
        try database.trash.isTrashed(item.id) == false && Set(database.categories.homes(of: item.id).keys) == Set(item.homes)
    }
}
