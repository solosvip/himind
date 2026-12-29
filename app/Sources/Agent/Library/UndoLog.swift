import Foundation
import Shared

// 撤销记录（TrashAPI，第 1 段第 15 张工单）：每做一个能撤的操作，记下怎么改回去（Step），回一个撤销编号；⌘Z 和提示条上的「撤销」都拿编号来撤。
// 只在后台的内存里，最多记 TrashAPI.maxUndo 步（再多从最早的扔）；后台重启从头记。撤过的就扔掉，同一步不会撤两回。
// 彻底删除了的那几条从记录里拿掉（forget）：核心库的编号可能被新存的那条再用上，撤销不能改到它头上。
struct UndoLog {
    enum Step: Sendable, Equatable {
        /// 标星、标读、给不给其他 AI 看：这几条原来的样子，当时动的是哪一样
        case marks([Int64: ItemMarks.State], read: Bool, starred: Bool, withheld: Bool = false)
        /// 放进废纸篓、归档、放回：这几条原来的样子
        case trash([Int64: ItemTrash.State])
        /// 放进了一个分类：撤的时候拿出来
        case filed(category: Int64, items: [Int64])
        /// 移出了一个分类：撤的时候照原来放进来的时间放回去
        case unfiled(category: Int64, members: [Int64: String])
        /// 说了「可能是」的那个分类不是（快速决策和技能第 13 张）：撤的时候又算没说过
        case denied(category: Int64, item: Int64)
        /// 收藏原因：加了、删了一个，给一条记上、去掉一个（快速决策和技能第 14 张）
        case reason(ReasonRecords.Step)
        /// 新建了一个分类：撤的时候删掉
        case created(category: Int64)
        /// 删掉了一个分类：撤的时候照原来的编号、位置放回去，里面的也回来
        case removed(ItemCategories.Snapshot)
        /// 停用了一个分类（GitHub这条线第 17 张）：撤的时候照原样放回去，搬走的搬回来
        case shelved(ItemCategories.ShelfStep)
        /// 改了用途标签表、定了一条建议（GitHub这条线第 15 张）
        case tags(TagRecords.Step)
        /// 单独删除了已下载的图片、视频（下载与导出第 02 张）：撤的时候把文件挪回来
        case media(Library.MediaRemoval)
        /// 提示词的题目、分类、图、标星、废纸篓（提示词第 06、13 张）
        case prompt(PromptRecords.Step)

        /// 拿掉这几条以后还剩什么；只跟这几条有关、拿光了的是 nil
        func without(_ gone: Set<Int64>) -> Step? {
            switch self {
            case .marks(let states, let read, let starred, let withheld):
                let left = states.filter { !gone.contains($0.key) }
                return left.isEmpty ? nil : .marks(left, read: read, starred: starred, withheld: withheld)
            case .trash(let before):
                let left = before.filter { !gone.contains($0.key) }
                return left.isEmpty ? nil : .trash(left)
            case .filed(let category, let items):
                let left = items.filter { !gone.contains($0) }
                return left.isEmpty ? nil : .filed(category: category, items: left)
            case .unfiled(let category, let members):
                let left = members.filter { !gone.contains($0.key) }
                return left.isEmpty ? nil : .unfiled(category: category, members: left)
            case .denied(_, let item):
                return gone.contains(item) ? nil : self
            case .reason(let step):
                return step.without(gone).map { .reason($0) }
            case .tags(let step):
                return .tags(step.without(gone))
            case .created, .prompt:
                return self
            case .removed(let snapshot):
                return .removed(snapshot.without(gone))
            case .shelved(var step):
                step.snapshot = step.snapshot.without(gone)
                step.moved.removeAll(where: gone.contains)
                return .shelved(step)
            case .media(let removal):
                let left = removal.files.filter { !gone.contains($0.file.item) }
                return left.isEmpty ? nil : .media(.init(held: removal.held, files: left))
            }
        }
    }

    private var steps: [(id: Int64, step: Step)] = []
    private var last: Int64 = 0

    /// 记一步，回它的撤销编号
    mutating func record(_ step: Step) -> Int64 {
        last += 1
        steps.append((last, step))
        if steps.count > TrashAPI.maxUndo { steps.removeFirst(steps.count - TrashAPI.maxUndo) }
        return last
    }

    /// 这一步怎么撤；撤过了、太早记不住了是 nil
    func step(_ id: Int64) -> Step? {
        steps.first { $0.id == id }?.step
    }

    /// 撤好了：扔掉这一步
    mutating func drop(_ id: Int64) {
        steps.removeAll { $0.id == id }
    }

    /// 这几条彻底删掉了：记录里不再有它们
    mutating func forget(items gone: Set<Int64>) {
        guard !gone.isEmpty else { return }
        steps = steps.compactMap { one in one.step.without(gone).map { (one.id, $0) } }
    }
}
