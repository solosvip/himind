import Foundation
import Shared

/// 知识库以前自带一份「提示词」拆解方向；提示词有了自己的一页，它退下来（提示词第 09 张）。打开资料库时看一眼，定过就不再看：
/// - 说明和头上几行没改过、拆出来的几份也都能重新整理的：方向拿走，那几份移出知识库（和用户删掉一个方向走同一条路），
///   原来那几条收藏排进整理提示词的队伍，圈好了出现在「提示词」那一页。没选整理模型的先记成没做成，选了接着来。
/// - 改过的，拆出来的有标过星、改过字的，有一条收藏已经整理不了的（彻底删掉了、只有链接、GitHub 的项目）：整个留着，往后是用户自己的方向。
struct OldPromptDirection {
    static let id = "d0000000002"

    /// 放进资料库时头上写着的。「启用」「默认选中」随手就会拨，不算改过
    private static let heading: KnowledgeTable.Row = [
        "name": .text("提示词"), "icon": .text("sparkles"), "use": .text(Knowledge.Direction.Use.copy.rawValue), "group": .text("用途"),
        "when": .text("有一整段可以直接复制给 AI 使用的内容：提示词、指令、技能文件、规则文件"),
        "when_not": .text("只讲怎么写提示词，没有给出全文；只展示成品；要留言才能领取"), "settles": .integer(0),
    ]

    let database: CoreDatabase
    let knowledge: KnowledgeStore

    /// gathers：给「整理提示词」选了模型
    func retire(gathers: Bool, at time: Date) throws {
        guard let untouched = try knowledge.directions.untouched(Self.id, Self.heading) else { return }
        if untouched, let items = try movable() {
            // 先排上再拿掉：停在半道上的，下回打开接着拿，不会两头都没有
            for item in items { try database.promptJobs.moved(item, gathers: gathers, at: time) }
            _ = try knowledge.turn(.user, at: time) { _ = try KnowledgeEditing($0).run(.init(op: .remove, id: Self.id)) }
            AgentLog.write("知识库：自带的「提示词」方向拿掉了，\(items.count) 条收藏重新整理")
        }
        try knowledge.directions.disown(Self.id)
    }

    /// 拆出来的几份是从哪几条收藏来的；有一份挪不过去是 nil
    private func movable() throws -> [Int64]? {
        var items: [Int64] = []
        for row in try knowledge.database.rows("""
            SELECT k.item_id, e.starred = 1 OR e.mine IS NOT NULL FROM kb_entries e JOIN kb_items k ON k.id = e.item
            WHERE e.direction = ? AND e.aside_at IS NULL AND e.removed_at IS NULL ORDER BY e.made_at, e.position, e.id
            """, [.text(Self.id)]) {
            guard row[1].integer == 0, let item = row[0].integer, let kept = try database.detailItem(item), !kept.needsCompletion,
                  kept.source != Source.github.id else { return nil }
            if !items.contains(item) { items.append(item) }
        }
        return items
    }
}
