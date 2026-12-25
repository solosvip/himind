import Foundation
import Shared

// 从 HiGitHub 搬来的一个个收下（GitHub这条线第 06 张）：新的照导出里的几样存成一条，介绍、封面一起放好，说明书排上以后去取；
// himind 里已经有的只补它缺的（介绍、封面、分类），保存时间不动，用户改过的不动；在废纸篓里的一概不动。
extension Library {
    private static let highKey = "higithub_import"

    /// 导到哪了（HiGitHubImporter.Record 写成的一段字），关掉再开还在
    func higithubRecord() throws -> String? { try database.setting(Self.highKey) }
    func setHigithubRecord(_ value: String) throws { try database.setSetting(Self.highKey, value) }

    /// 这几个编号里 himind 已经有的（在废纸篓里的也算）
    func knownProjects(_ ids: [String]) throws -> Set<String> {
        Set(try ids.filter { try database.item(source: Source.github.id, sourceId: $0) != nil })
    }

    /// 收下一个，回是不是新添的。categories 是导出里的分类编号 → himind 的分类（matchCategories）
    func collectMoved(_ project: HiGitHubExport.Project, categories: [String: Int64]) throws -> Bool {
        let picture = project.picture.flatMap { (try? ImageCoder.decode($0)) != nil ? $0 : nil }
        let had = try database.item(source: Source.github.id, sourceId: project.id)
        if let had {
            guard !had.trashed else { return false }
            try fill(had.id, folder: had.folder, project, picture)
        } else {
            let request = CollectRequest(kind: .project, rootId: project.id, rootURL: project.link.url, pageURL: project.link.url,
                                         capturedAt: CoreDatabase.timestamp(now()), raw: project.raw)
            var capture = try Source.github.adapter.capture(request)
            capture.published = project.at
            var intro = project.intro
            intro?.tags = try settleTags(project.intro?.tags ?? [])
            _ = try collect(capture, dated: Dated(at: project.at, old: true)) { folder in
                if let intro { try GitHubIntro.write(intro, to: folder) }
                if let picture { try ProjectCover.put(picture, named: ProjectCover.moved, in: folder) }
            }
        }
        guard let item = try database.item(source: Source.github.id, sourceId: project.id)?.id else { return false }
        if had == nil { try database.readmes.add(item) }
        // 还没归类的放进同名的那个，算用户放的；用户从里面移出去过的不放回
        if let category = project.category.flatMap({ categories[$0] }), try database.categories.of([item]).isEmpty,
           try !database.categories.filing.refused(item).contains(category) {
            changes.record(try database.categories.file(CategoryAPI.Filing(ids: [item], category: category, add: true), at: now()), content: false)
        }
        // 手机发来过、没收成的，收件箱里不再列着
        try crossOffGitHub([project.link])
        // 点过星的记下：以后跟着星标收新的，看到它就知道早有了，在 himind 里删掉的也不会又冒出来
        if let at = project.starredAt { try database.stars.keep(project.link, id: project.id, at: at, seen: now()) }
        // 那边归档着的，搬来也归档着
        if had == nil, project.archived { changes.record(try database.trash.move([item], to: .archive(.user), at: now()).map(\.id), content: false) }
        return had == nil
    }

    /// 已经有的补上缺的
    private func fill(_ item: Int64, folder: String, _ project: HiGitHubExport.Project, _ picture: Data?) throws {
        let home = root.appending(path: folder, directoryHint: .isDirectory)
        if let picture, ProjectCover.address(in: home) == nil, let raw = try existingRawData(in: home), let found = try database.detailItem(item) {
            try keepOriginalCover(item: item, in: home, natural: GitHubAdapter.page(in: raw)?.cover ?? ProjectCover.look(in: home)?.found)
            try ProjectCover.put(picture, named: ProjectCover.moved, in: home)
            try rebuild(item: item, source: .github, raw: raw, saved: found.savedAt, in: home, rule: .init(download: try downloadsMedia(.github)))
        }
        if let intro = project.intro, GitHubIntro.read(in: home) == nil { try saveIntro(intro, item: item, later: true) }
    }

    // MARK: - 标签、分类

    /// 那边的标签表并进来：没有的添上，himind 里还没写说明的带上说明；用户在 himind 里写过的不动
    func matchTags(_ list: [(name: String, note: String)]) throws {
        _ = try usageTags()
        try database.together {
            for (name, note) in list {
                guard var row = try database.tags.one(name) else {
                    _ = try database.tags.add(name, note: note)
                    continue
                }
                guard row.note.isEmpty, !note.isEmpty else { continue }
                row.note = note
                try database.tags.put(row)
            }
        }
    }

    /// 导出里的分类在 himind 的 GitHub 那一套里各是哪个；没有的新建，说明带过来。GitHub 那一套还没建过的先建好。
    /// himind 里那个还没写说明、写的还是先建好时那一句的，换成用户在 HiGitHub 写的
    func matchCategories(_ list: [HiGitHubExport.Category]) throws -> [String: Int64] {
        let own = Source.github.id, starters = Dictionary(uniqueKeysWithValues: StarterCategories.github.list.map { ($0.name, $0.note) })
        var found: [String: Int64] = [:], changed = try database.startCategories(.github, at: now(), early: true)
        let tops = Self.tops(list), names = Dictionary(grouping: list) { Self.fitting($0.name) }
        // 上一层先建
        for one in list.filter({ tops[$0.id] == nil }) + list.filter({ tops[$0.id] != nil }) {
            let name = Self.fitting(one.name), now = try database.categories.all().filter { $0.source == own }
            var parent = tops[one.id].flatMap { found[$0] }
            if let above = parent, now.first(where: { $0.id == above })?.parent != nil { parent = nil }
            // 同一层里同名的；用户在 himind 里挪到别处去了的也认（导出里不止一个叫这个名字的除外）
            let elsewhere = names[name]?.count == 1 ? now.first { $0.name == name } : nil
            if let same = now.first(where: { $0.name == name && $0.parent == parent }) ?? elsewhere {
                found[one.id] = same.id
                if !one.note.isEmpty, same.note == nil || same.note == starters[name], same.note != one.note {
                    _ = try database.categories.setNote(same.id, to: String(one.note.prefix(CategoryAPI.maxNote)))
                    changed = true
                }
                continue
            }
            let made = try database.categories.create(name, under: parent, in: own, at: self.now()).id
            if !one.note.isEmpty { _ = try database.categories.setNote(made, to: String(one.note.prefix(CategoryAPI.maxNote))) }
            (found[one.id], changed) = (made, true)
        }
        if changed { categoriesChanged() }
        return found
    }

    /// 看一眼时说的：几个有同名的，要新建的叫什么
    func plannedCategories(_ list: [HiGitHubExport.Category]) throws -> (matched: Int, fresh: [String]) {
        var names = try database.categories.all().filter { $0.source == Source.github.id }.map(\.name)
        if try names.isEmpty && database.setting(StarterCategories.github.started) == nil { names = StarterCategories.github.list.map(\.name) }
        var fresh: [String] = []
        for name in list.map({ Self.fitting($0.name) }) {
            if let index = names.firstIndex(of: name) { names.remove(at: index) } else { fresh.append(name) }
        }
        return (list.count - fresh.count, fresh)
    }

    private static func fitting(_ name: String) -> String { String(name.prefix(CategoryAPI.maxName)) }

    /// 每个下一层的最上面那一层是谁：himind 只分两层，再深的都算第二层；最上层的不写
    private static func tops(_ list: [HiGitHubExport.Category]) -> [String: String] {
        let parents = Dictionary(list.map { ($0.id, $0.parent) }) { first, _ in first }
        var tops: [String: String] = [:]
        for one in list {
            var top = one.id
            // 防着写成一圈的：最多走这么多步
            for _ in list { if let above = parents[top] ?? nil, parents.keys.contains(above) { top = above } else { break } }
            if top != one.id { tops[one.id] = top }
        }
        return tops
    }
}
