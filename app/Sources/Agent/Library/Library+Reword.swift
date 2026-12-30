import Foundation

// 用户在页上改过一行、等着 AI 把整句和别的页上的短句改成一样意思的几句（知识库第 35 张，kb_rewords）。
extension Library {
    /// 他后来又撤回的、换回 AI 写的、挪走的不算。等着的就那么几句，从它们找起（CROSS JOIN 定死先后）。一个参数：现在几点（先放着的不算）
    static let rewordQueue = """
        SELECT r.claim FROM kb_rewords r CROSS JOIN kb_claims c ON c.id = r.claim AND c.gone_at IS NULL AND json_extract(c.mine, '$.text') IS NOT NULL
          JOIN kb_places p ON p.claim = c.id AND p.gone_at IS NULL AND json_extract(p.mine, '$.short') IS NOT NULL
          JOIN kb_nodes f ON f.id = p.facet AND f.parent = r.topic
        WHERE NOT \(SettleStuck.held("c")) ORDER BY c.updated_at, r.claim LIMIT 1
        """

    func nextToReword() throws -> String? {
        try knowledge.database.rows(Self.rewordQueue, [.text(CoreDatabase.timestamp(now()))]).first?[0].text
    }

    /// 给 AI 看的那一行；已经不用改了是 nil
    func rowToReword(_ claim: String) throws -> Rewording.Row? {
        let database = knowledge.database
        guard let topic = try database.rows("SELECT topic FROM kb_rewords WHERE claim = ?", [.text(claim)]).first?[0].text,
              let said = try knowledge.rows(.claims, "WHERE id = ? AND gone_at IS NULL", [.text(claim)]).first else { return nil }
        var row: Rewording.Row?, others: [Rewording.Row.Spot] = []
        for found in try database.rows("""
            SELECT f.parent, COALESCE(json_extract(t.mine, '$.name'), t.name), p.label, p.short, json_extract(p.mine, '$.short')
            FROM kb_places p JOIN kb_nodes f ON f.id = p.facet JOIN kb_nodes t ON t.id = f.parent AND t.gone_at IS NULL
            WHERE p.claim = ? AND p.gone_at IS NULL ORDER BY p.id
            """, [.text(claim)]) {
            guard let page = found[0].text else { continue }
            let name = found[1].text ?? "", label = found[2].text ?? "", short = found[3].text ?? ""
            if page != topic {
                if !short.isEmpty { others.append(.init(topic: page, name: name, label: label, short: short)) }
            } else if let after = found[4].text {
                row = .init(claim: claim, page: name, label: label, before: short, after: after, whole: said.row["text"]?.text ?? "", holds: said["holds"])
            }
        }
        row?.others = others
        return row
    }

    /// 改好的存回去；问的这会儿他又改过，回 false，没存
    func finishReword(_ row: Rewording.Row, _ result: Rewording.Result) throws -> Bool {
        guard try rowToReword(row.claim) == row else { return false }
        typealias Step = Knowledge.Settle.Step
        let shorts = row.others.compactMap { spot in result.shorts[spot.topic].map { Step(op: .reword, topic: spot.topic, claim: row.claim, text: $0) } }
        // settle 自己是一整笔，外面不能再套一层；记着的那一行后拿掉：半路断了，下次再问一遍
        _ = try knowledge.settle(.init(entry: nil, model: result.model, ops: [Step(op: .reword, claim: row.claim, text: result.whole)] + shorts), at: now())
        try knowledge.database.execute("DELETE FROM kb_rewords WHERE claim = ?", [.text(row.claim)])
        return true
    }
}
