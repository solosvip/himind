import Foundation

// 正文是一行一件事的页（知识库第 35 张）：用户在页上改一行，老页换成这种排法。
extension KnowledgeEditing {
    /// 改一行，改的是这条说法：这一页照他的字写；整句先由程序拼上页名和小名字，别的页上先写整句。
    /// 记一笔（kb_rewords），等 AI 把整句和别的页上的短句改成一样的意思；问不成就一直这样
    func editRow(_ id: String, _ change: Change, _ text: String) throws {
        let there = try turn.claim(id), topic = try turn.node(try needed(change.to, "在哪一页"), [.topic], "主题")
        guard let place = try turn.place(of: there.id, on: topic.id) else { throw Rejection(status: 404, message: "这一页上没有这句说法") }
        let text = text.split(whereSeparator: \.isNewline).joined(separator: " "), written = place.row["short"]?.text
        guard (KnowledgeTable.mine(place.row["mine"]?.text)["short"] ?? written) != text else { return }
        let head = [KnowledgeTurn.name(topic.row), place.row["label"]?.text ?? ""].filter { !$0.isEmpty }.joined(separator: "，")
        try unword(there.id)
        // 改得和 AI 写的一样，就是不改了
        if text != written {
            try turn.own(.places, place.id, "short", text, written: written)
            try turn.own(.claims, there.id, "text", head + "：" + text, written: there.row["text"]?.text)
            try database.execute("INSERT OR REPLACE INTO kb_rewords (claim, topic) VALUES (?, ?)", [.text(there.id), .text(topic.id)])
        } else { try turn.disown(.claims, there.id, "text") }
        try settled(there.id)
        try turn.stale(citing: there.id)
        for place in try turn.places(of: there.id) {
            try turn.bump(facet: place.facet)
            if let topic = try turn.topic(ofFacet: place.facet) { try turn.did(topic, .edit, "修改一条说法") }
        }
    }

    func touch(_ claim: String) throws { try turn.update(.claims, claim, ["updated_at": .text(turn.stamp)]) }

    /// 用户给了准话：以前写着「说不准」「有新的说法」的，不再写
    func settled(_ claim: String) throws {
        let row = try turn.claim(claim).row, state = row["state"]?.text
        guard state == "unsure" || (state == "current" && row["because"] ?? .null != .null) else { return try touch(claim) }
        try turn.update(.claims, claim, ["state": .text("current"), "because": .null, "became": .null, "turned_by": .null, "updated_at": .text(turn.stamp)])
    }

    /// 整句另定了：各页上照以前那句写的短句都不算了，也不等着 AI 改了
    func unword(_ claim: String) throws {
        for place in try turn.places(of: claim) { try turn.disown(.places, place.id, "short") }
        try database.execute("DELETE FROM kb_rewords WHERE claim = ?", [.text(claim)])
    }

    /// 以前写成一段段的一页，换成一行一件事
    func layOut(_ change: Change) throws {
        let id = try turn.node(try needed(change.id, "哪一个主题"), [.topic], "主题").id
        guard try turn.layOut(id) else { return }
        try turn.bump(topic: id)
        try turn.did(id, .edit, KnowledgeTurn.laidOut)
    }
}
