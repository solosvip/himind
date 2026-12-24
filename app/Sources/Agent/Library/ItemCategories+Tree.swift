import Foundation
import Shared

// 分类的上下两层（快速决策和技能第 09 张，用户 12-13 选「侧栏里一棵树，全部摊开」）：最多再分一层。
// position 就是侧栏里从上往下第几行：子分类总跟在自己的上一层后面，所有改顺序的地方最后都经 arrange 排一遍。
// 放进子分类的只记在子分类里，不另记一份在上一层；看上一层、数上一层有几条时，后台把子分类里的一起算（withChildrenSQL）。
extension ItemCategories {
    /// 这个分类自己和它的子分类（一个问号：分类的编号）
    static let withChildrenSQL = "SELECT id FROM categories WHERE ? IN (id, parent_id)"

    /// 照这个先后排：最上层的照先后，子分类收到各自的上一层后面，从 0 重新编 position
    func arrange(_ ids: [Int64]) throws {
        let parents = try database.rows("SELECT id, parent_id FROM categories WHERE parent_id IS NOT NULL").reduce(into: [Int64: Int64]()) { all, row in
            if let id = row[0].integer, let parent = row[1].integer { all[id] = parent }
        }
        let children = Dictionary(grouping: ids.filter { parents[$0] != nil }) { parents[$0]! }
        let sorted = ids.filter { parents[$0] == nil }.flatMap { [$0] + (children[$0] ?? []) }
        for (position, id) in sorted.enumerated() {
            try database.execute("UPDATE categories SET position = ? WHERE id = ?", [.integer(Int64(position)), .integer(id)])
        }
    }

    /// 挪到 parent 下面，排在它的子分类最后；parent 是 nil 挪回最上层，排在原来那个上一层（连它的子分类）后面
    func move(_ id: Int64, under parent: Int64?) throws -> [CategoryAPI.Category] {
        try database.transaction {
            var order = try all()
            guard let one = order.first(where: { $0.id == id }) else { throw Problem.missing }
            guard one.parent != parent else { return order }
            if let parent {
                // 自己有子分类的不能再到别人下面（会变成三层）
                guard parent != id, !order.contains(where: { $0.parent == id }) else { throw Problem.nested }
                try requireTop(parent)
                guard order.first(where: { $0.id == parent })?.source == one.source else { throw Problem.otherSet }
            }
            try requireFree(one.name, under: parent, in: one.source, except: id)
            try database.execute("UPDATE categories SET parent_id = ? WHERE id = ?", [parent.map { .integer($0) } ?? .null, .integer(id)])
            order.removeAll { $0.id == id }
            let old = order.lastIndex { $0.id == one.parent || $0.parent == one.parent } ?? order.count - 1
            order.insert(one, at: parent == nil ? old + 1 : order.count)
            try arrange(order.map(\.id))
            return try all()
        }
    }

    func children(of id: Int64) throws -> [Int64] {
        try database.rows("SELECT id FROM categories WHERE parent_id = ? ORDER BY position, id", [.integer(id)]).compactMap { $0[0].integer }
    }

    /// 能在它下面放子分类：有这个分类，而且它自己在最上层
    func requireTop(_ id: Int64) throws {
        guard let row = try database.rows("SELECT parent_id FROM categories WHERE id = ?", [.integer(id)]).first else { throw Problem.missing }
        guard row[0].integer == nil else { throw Problem.nested }
    }
}
