import Foundation
import Shared

// 阅读状态和标星（MarkAPI，第 1 段第 12 张工单）：标了以后照样推给窗口（列表那一行、侧栏的未读数跟着变）。
// 推的时候记成「只是标记」：收件写回前核对「等网络那会儿这条有没有被改过」只看内容，打开一条算读过不会让补全推文白干。
// 能撤销（第 15 张工单）：标之前记下这几条原来的样子；写了 quiet 的（打开一条自己算读过）不记。
extension Library {
    func mark(_ change: MarkAPI.Mark) throws -> Undoable<MarkAPI.Marked> {
        let quiet = change.quiet == true
        let before = quiet ? [:] : try database.marks.states(change.ids)
        let changed = try database.marks.mark(change)
        changes.record(changed, content: false)
        if change.withheld == false { vectorsAllowed(changed) }
        let undo = quiet || changed.isEmpty ? nil
            : undoLog.record(.marks(before.filter { changed.contains($0.key) }, read: change.read != nil, starred: change.starred != nil,
                                     withheld: change.withheld != nil))
        return Undoable(MarkAPI.Marked(changed: changed), undo: undo)
    }

    /// 各来源各几条，连同每个分类几条（侧栏分类旁的数字，第 13 张工单）
    func tallies() throws -> MarkAPI.Tallies {
        var tallies = try database.marks.tallies()
        tallies.categories = try database.categories.tallies()
        return tallies
    }
}
