import Foundation
import Shared

// 用途标签表的几个动作（GitHub这条线第 15 张，表在 TagRecords）：
// - 第一次用到时建表：HiGitHub 定稿的那一份（UsageTags）打底，加上已有的介绍里用着的。
// - 改名、合并、删除：表和项目上的一起换，没换上的那份草稿（第 13 张）里的也换；每一步都能撤。
// - 用户自己写的、从 HiGitHub 搬来的新标签当场收进表（saveIntro 那一处）；AI 想用的新标签、新分类只记成建议，用户同意了才加。
extension Library {
    private static let tagsReadyKey = "usage_tags_ready"

    func usageTags() throws -> [TagRecords.Row] {
        if try database.setting(Self.tagsReadyKey) == nil { try startTags() }
        return try database.tags.all()
    }

    private func startTags() throws {
        let used = try database.tags.projects().flatMap { GitHubIntro.read(in: folder($0.folder))?.tags ?? [] }
        try database.together {
            for (name, note) in UsageTags.all.map({ ($0.name, $0.note) }) + used.map({ ($0, "") }) where try database.tags.one(name) == nil {
                _ = try database.tags.add(name, note: note)
            }
            try database.setSetting(Self.tagsReadyKey, "1")
        }
    }

    /// 换成表里的写法、去掉重复的；表里没有的收进表
    func settleTags(_ tags: [String]) throws -> [String] {
        guard !tags.isEmpty else { return [] }
        var names = Dictionary(try usageTags().map { (TagRecords.key($0.name), $0.name) }) { first, _ in first }
        var kept: [String] = []
        for tag in tags {
            let key = TagRecords.key(tag)
            guard !key.isEmpty else { continue }
            if names[key] == nil {
                _ = try database.tags.add(tag)
                names[key] = tag
            }
            if let name = names[key], !kept.contains(name) { kept.append(name) }
        }
        return kept
    }

    /// AI 另提的标签和分类：表里已经有的、忽略过的不记
    func noteProposals(_ tags: [String], category: String? = nil, item: Int64) throws {
        for tag in tags where try database.tags.one(tag) == nil { try database.tags.propose(.tag, tag, by: item, at: now()) }
        if let name = category, try !database.categories.isShelved(name) { try database.tags.propose(.category, name, by: item, at: now()) }
    }

    /// 待确认的几条，连同提它的项目叫什么
    func tagProposals() throws -> [ProjectTagsAPI.Proposal] {
        try database.tags.proposals().map { one in
            .init(id: one.id, kind: one.kind, name: one.name, projects: try one.items.compactMap { item in
                try database.detailItem(item).map { .init(id: item, name: GitHubLink($0.url)?.name ?? "") }
            })
        }
    }

    struct TagsChanged {
        var undo: Int64?
        var projects = 0
        var full = 0
    }

    func changeTags(_ change: ProjectTagsAPI.Change) throws -> TagsChanged {
        _ = try usageTags()
        var step = TagRecords.Step(), full = 0
        switch change.action {
        case .add: step.added = [try addTag(change.name ?? "", note: change.note ?? "")]
        case .edit: try edit(change, &step)
        case .merge: try merge(change, &step)
        case .delete:
            let row = try database.tags.require(change.name ?? "")
            try database.tags.remove(row.id)
            step.rows = [row]
            step.swaps = try retag([TagRecords.key(row.name): nil])
        case .accept, .fold: full = try settle(change, &step)
        case .ignore:
            let one = try database.tags.proposal(change.proposal ?? 0)
            try database.tags.ignore(one.id)
            step.proposals = [one]
        }
        guard step != TagRecords.Step() else { return TagsChanged() }
        let touched = Set(step.swaps.keys).union(step.filed?.items ?? [])
        changes.record(touched.sorted(), content: false)
        if step.made != nil || step.filed != nil { categoriesChanged() }
        return TagsChanged(undo: undoLog.record(.tags(step)), projects: touched.count, full: full)
    }

    private func addTag(_ typed: String, note: String) throws -> Int64 {
        let name = try TagRecords.checked(typed), note = try TagRecords.checkedNote(note)
        if let same = try database.tags.one(name) { throw TagRecords.Problem.taken(same.name) }
        return try database.tags.add(name, note: note)
    }

    private func edit(_ change: ProjectTagsAPI.Change, _ step: inout TagRecords.Step) throws {
        let was = try database.tags.require(change.name ?? "")
        var row = was
        if let to = change.to { row.name = try TagRecords.checked(to) }
        if let note = change.note { row.note = try TagRecords.checkedNote(note) }
        guard row != was else { return }
        if let same = try database.tags.one(row.name), same.id != was.id { throw TagRecords.Problem.taken(same.name) }
        try database.tags.put(row)
        step.rows = [was]
        if row.name != was.name { step.swaps = try retag([TagRecords.key(was.name): row.name]) }
    }

    /// 合成一个：留下的是 to 那一个；to 是新名字的，拿用得多的那个改名，说明跟着留下
    private func merge(_ change: ProjectTagsAPI.Change, _ step: inout TagRecords.Step) throws {
        let to = try TagRecords.checked(change.to ?? "")
        var rows: [TagRecords.Row] = []
        for name in change.names ?? [] {
            let row = try database.tags.require(name)
            if !rows.contains(row) { rows.append(row) }
        }
        guard rows.count > 1 else { throw TagRecords.Problem.few }
        let same = try database.tags.one(to)
        if let same, !rows.contains(same) { throw TagRecords.Problem.taken(same.name) }
        var kept = same ?? rows[0]
        kept.name = to
        if kept.note.isEmpty { kept.note = rows.first { !$0.note.isEmpty }?.note ?? "" }
        try database.together {
            for row in rows where row.id != kept.id { try database.tags.remove(row.id) }
            try database.tags.put(kept)
        }
        step.rows = rows
        step.swaps = try retag(Dictionary(uniqueKeysWithValues: rows.map { (TagRecords.key($0.name), Optional(to)) }))
    }

    /// 同意一条建议，或者改用已有的：提过它的项目贴上、放进去。回几个标签已经满了没贴上
    private func settle(_ change: ProjectTagsAPI.Change, _ step: inout TagRecords.Step) throws -> Int {
        let one = try database.tags.proposal(change.proposal ?? 0)
        var full = 0
        switch one.kind {
        case .tag:
            var name = one.name
            if change.action == .fold { name = try database.tags.require(change.to ?? "").name } else {
                // 这会儿表里已经有同一个了（刚自己加过）：直接用它
                if let same = try database.tags.one(name) { name = same.name } else { step.added = [try addTag(name, note: "")] }
            }
            for item in one.items {
                guard var intro = try projectIntro(item: item), !intro.tags.contains(name) else { continue }
                guard intro.tags.count < ProjectTagsAPI.perProject else {
                    full += 1
                    continue
                }
                let before = intro.tags
                intro.tags.append(name)
                if try saveIntro(intro, item: item, mine: true) { step.swaps[item] = .init(before: before, after: intro.tags) }
            }
        case .category:
            let category: Int64
            if change.action == .fold {
                guard let chosen = change.category else { throw Rejection.badRequest("请选择一个分类") }
                category = chosen
            } else {
                let made = try database.categories.create(one.name, in: Source.github.id, at: now())
                (category, step.made) = (made.id, made.id)
            }
            // 提了以后用户自己归过类的不动
            let open = try one.items.filter { try database.categories.filing.open($0) }
            step.filed = .init(category: category, items: try database.categories.file(.init(ids: open, category: category, add: true), at: now()))
        }
        try database.tags.settle(one.id)
        step.proposals = [one]
        return full
    }

    func undoTags(_ step: TagRecords.Step) throws -> TrashAPI.Undone {
        try database.together {
            for id in step.added { try database.tags.remove(id) }
            for row in step.rows {
                // 这之后又有别的标签用了这个名字：说清楚是哪个，用户改好了还能再撤
                if let same = try database.tags.one(row.name), !step.rows.contains(where: { $0.id == same.id }) { throw TagRecords.Problem.taken(same.name) }
            }
            // 先都拿掉再放：几行之间换过名字的，一行行改会撞
            for row in step.rows { try database.tags.remove(row.id) }
            for row in step.rows { try database.tags.put(row) }
            for one in step.proposals { try database.tags.putBack(one) }
        }
        var changed: Set<Int64> = []
        for (item, swap) in step.swaps {
            // 这之后又改过这个项目的标签：照用户后来改的，不动
            guard var intro = try projectIntro(item: item), intro.tags == swap.after else { continue }
            intro.tags = swap.before
            if try saveIntro(intro, item: item, mine: true) { changed.insert(item) }
        }
        if let filed = step.filed { changed.formUnion(try database.categories.take(filed.items, from: filed.category)) }
        if let made = step.made { changed.formUnion((try? database.categories.remove(made)) ?? []) }
        return .init(changed: changed.sorted(), categories: step.made != nil || step.filed != nil)
    }

    /// 项目上的标签照这张对照表换：键是 TagRecords.key，写 nil 的去掉。介绍和没换上的草稿都换，回介绍变了的那几个
    private func retag(_ map: [String: String?]) throws -> [Int64: TagRecords.Step.Swap] {
        func swapped(_ tags: [String]) -> [String] {
            tags.reduce(into: []) { kept, tag in
                let next = map[TagRecords.key(tag)] ?? .some(tag)
                if let next, !kept.contains(next) { kept.append(next) }
            }
        }
        var swaps: [Int64: TagRecords.Step.Swap] = [:]
        for (item, path) in try database.tags.projects() {
            let folder = folder(path)
            if var draft = GitHubIntro.read(in: folder, file: GitHubIntro.draftFile), swapped(draft.tags) != draft.tags {
                draft.tags = swapped(draft.tags)
                try GitHubIntro.write(draft, to: folder, file: GitHubIntro.draftFile)
            }
            guard var intro = GitHubIntro.read(in: folder) else { continue }
            let before = intro.tags
            intro.tags = swapped(before)
            if intro.tags != before, try saveIntro(intro, item: item, mine: true) { swaps[item] = .init(before: before, after: intro.tags) }
        }
        try retagReworks(swapped)
        return swaps
    }

    private func folder(_ path: String) -> URL { root.appending(path: path, directoryHint: .isDirectory) }
}
