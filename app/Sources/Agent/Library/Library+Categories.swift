import Foundation
import Shared

// 分类（CategoryAPI，第 1 段第 13 张工单）：放进、移出、删掉分类以后，变了的那几条推给窗口（列表那一行、侧栏的数字跟着变）。
// 推的时候记成「只是标记」：和标星一样，不让收件写回时以为内容被改过。改了分类名单本身（新建、改名、图标、说明、删掉、排顺序、挪上一层）另推一句
//   「名单变了」，开着的窗口都再要一遍：从窗口外面改的也马上看得到（待定第 140 张）。
// 能撤销（第 15 张工单，照新原型 状态.js）：新建、删掉分类，放进、移出分类；改名、换图标、改说明、排顺序、挪上一层不记。
extension Library {
    func categories() throws -> CategoryAPI.Categories {
        CategoryAPI.Categories(categories: try database.categories.all())
    }

    /// source 是正在看哪个来源：建在它用的那一套里
    func createCategory(_ name: String, under parent: Int64? = nil, for source: String? = nil) throws -> Undoable<CategoryAPI.Category> {
        let made = try database.categories.create(name, under: parent, in: source.flatMap(CategoryAPI.set(of:)), at: now())
        offerFind(made)
        categoriesChanged()
        return Undoable(made, undo: undoLog.record(.created(category: made.id)))
    }

    func renameCategory(_ id: Int64, to name: String) throws -> CategoryAPI.Category {
        try listed { try database.categories.rename(id, to: name) }
    }

    func setCategoryIcon(_ id: Int64, to icon: String?) throws -> CategoryAPI.Category {
        try listed { try database.categories.setIcon(id, to: icon) }
    }

    /// 只管以后新存的怎么判，已经放好的不动；尚未归类的问用户要不要照新说明找一遍（规格「什么时候问」，Library+Finding）
    func setCategoryNote(_ id: Int64, to note: String?) throws -> CategoryAPI.Category {
        let was = try database.categories.one(id).note
        let saved = try listed { try database.categories.setNote(id, to: note) }
        if saved.note != was { reofferFind(saved) }
        return saved
    }

    /// 存进来的来源自己有一套分类（图片、GitHub）、还没建过：先建几个常用的（StarterCategories）。建不成只记日志，不挡着存收藏
    func startCategories(for source: String) {
        guard let starter = StarterCategories.all.first(where: { $0.source == source }) else { return }
        do {
            if try database.startCategories(starter, at: now()) { categoriesChanged() }
        } catch {
            AgentLog.write("\(source) 的分类没建上：\(error)")
        }
    }

    /// children：连子分类一起删；不然子分类升到最上层
    func removeCategory(_ id: Int64, children: Bool = false) throws -> Undoable<CategoryAPI.Removed> {
        let snapshot = try database.categories.snapshot(id, children: children)
        let had = try database.categories.remove(id, children: children)
        changes.record(had, content: false)
        categoriesChanged()
        return Undoable(CategoryAPI.Removed(items: had), undo: undoLog.record(.removed(snapshot)))
    }

    /// 停用一个（GitHub这条线第 17 张）：里面的搬到 to，nil 是尚未归类；AI 以后不往里放
    func shelveCategory(_ id: Int64, to: Int64?) throws -> Undoable<CategoryAPI.Removed> {
        let (had, step) = try database.categories.shelve(id, to: to, at: now())
        changes.record(had, content: false)
        categoriesChanged()
        return Undoable(CategoryAPI.Removed(items: had), undo: undoLog.record(.shelved(step)))
    }

    func unshelveCategory(_ id: Int64) throws -> CategoryAPI.Category { try listed { try database.categories.unshelve(id) } }

    func shelvedCategories() throws -> CategoryAPI.Shelf {
        CategoryAPI.Shelf(shelved: try database.categories.shelf().compactMap { one in
            guard let at = CoreDatabase.date(from: one.at) else { return nil }
            let was = one.snapshot
            return .init(id: one.id, name: was.name, icon: was.icon, note: was.note, source: was.source, children: was.children.map(\.name), at: at)
        })
    }

    func orderCategories(_ ids: [Int64]) throws -> CategoryAPI.Categories {
        CategoryAPI.Categories(categories: try listed { try database.categories.order(ids) })
    }

    /// 挪到 parent 下面，nil 是挪回最上层
    func moveCategory(_ id: Int64, under parent: Int64?) throws -> CategoryAPI.Categories {
        CategoryAPI.Categories(categories: try listed { try database.categories.move(id, under: parent) })
    }

    /// 分类名单变了：告诉窗口，还尚未归类的图片照新的再判一回（Library+PhotoFiling）
    func categoriesChanged() {
        changes.recordCategories()
        photoBell.ring()
    }

    /// 改成了才说名单变了
    private func listed<Value>(_ change: () throws -> Value) rethrows -> Value {
        let value = try change()
        categoriesChanged()
        return value
    }

    func file(_ filing: CategoryAPI.Filing) throws -> Undoable<MarkAPI.Marked> {
        // 移出之前记下那几条是什么时候放进来的，撤的时候照原来的时间放回去
        let added = filing.add ? [:] : try database.categories.addedAt(category: filing.category, items: filing.ids)
        let changed = try database.categories.file(filing, at: now())
        changes.record(changed, content: false)
        guard !changed.isEmpty else { return Undoable(MarkAPI.Marked(changed: changed), undo: nil) }
        let step: UndoLog.Step = filing.add ? .filed(category: filing.category, items: changed)
            : .unfiled(category: filing.category, members: added.filter { changed.contains($0.key) })
        return Undoable(MarkAPI.Marked(changed: changed), undo: undoLog.record(step))
    }
}
