import Foundation

// 一套（提示词第 16 张）：先拿几条把图画出来、再喂给后面一条去用的。后面那条记着它的前几步，照先后；墙上只露它，前几步收在里面。
extension PromptRecords {
    /// 做这一条以前要先做的，换成这几条
    func setSteps(_ steps: [Int64], of id: Int64) throws {
        try database.execute("DELETE FROM prompt_steps WHERE prompt_id = ?", [.integer(id)])
        for (position, step) in steps.enumerated() {
            try database.execute("INSERT INTO prompt_steps (prompt_id, position, step_id) VALUES (?, ?, ?)",
                                 [.integer(id), .integer(Int64(position)), .integer(step)])
        }
    }

    /// 照给的先后
    func titles(_ ids: [Int64]) throws -> [String] {
        let rows = try database.rows("SELECT id, title FROM prompts \(Self.only("id", ids))", Self.bound(ids))
        let names = Dictionary(uniqueKeysWithValues: rows.compactMap { row in row[0].integer.map { ($0, row[1].text ?? "") } })
        return ids.compactMap { names[$0] }
    }

    func steps(_ ids: [Int64]?) throws -> [Int64: [Int64]] {
        try database.rows("SELECT prompt_id, step_id FROM prompt_steps \(Self.only("prompt_id", ids)) ORDER BY prompt_id, position", Self.bound(ids))
            .reduce(into: [:]) { found, row in
                if let id = row[0].integer, let step = row[1].integer { found[id, default: []].append(step) }
            }
    }
}

extension PromptFinding {
    /// 每一条要先做哪几条，写的是在 found 里排第几：前几步自己还要更前面的，也排进来，要用的在前。绕回自己的不算
    static func steps(_ found: [PromptFinding]) -> [[Int]] {
        /// 几回问的合起来时，同一条可能留了圈得长的那份：头不一样，落在它里面也认
        func place(_ head: PromptText.Spot) -> Int? {
            found.firstIndex { $0.parts.first?.start == head } ?? found.firstIndex { $0.parts.contains { !head.before($0.start) && head.before($0.end) } }
        }
        let needs = found.map { ($0.uses ?? []).compactMap(place) }
        return found.indices.map { whole in
            var order: [Int] = [], seen: Set<Int> = [whole]
            func walk(_ index: Int) {
                for need in needs[index] where seen.insert(need).inserted {
                    walk(need)
                    order.append(need)
                }
            }
            walk(whole)
            return order
        }
    }
}
