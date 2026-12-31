import Foundation

/// 「存到知识库」的一件，拆完以后归进知识树到哪了（知识库第 05 张），进度窗口照它写。
struct SettleProgress: Sendable, Equatable {
    /// 还等着归的几份、动到的主题里等着写的几页。没成先放着的、用户停下的不算
    var places: Set<String> = []
    var writes: Set<String> = []
    /// 归进了哪几个主题
    var grew: [Knowledge.ExtractJob.Grew] = []
    /// 归过的里头，还在待归类的几句
    var waiting = 0
    /// 没归成的几份
    var unplaced: Knowledge.ExtractJob.Unplaced?
}

extension Knowledge.ExtractJob {
    /// 拆完的一件添上归进知识树的那一截。settles 是选没选沉淀用的模型：没选，拆完就是做完了
    mutating func settle(_ progress: SettleProgress, _ status: Settler.Status, stopped: String?, settles: Bool) {
        grew = progress.grew.isEmpty ? nil : progress.grew
        waiting = progress.waiting > 0 ? progress.waiting : nil
        guard settles else { return }
        unplaced = progress.unplaced
        guard !(progress.places.isEmpty && progress.writes.isEmpty) else { return }
        state = .settling
        if let stopped {
            (why, until) = (stopped, status.until)
        } else if let doing = status.doing, progress.places.contains(doing) || progress.writes.contains(doing) {
            // 手上正是它：什么都不用等
        } else if let waits = status.waits {
            (self.waits, until) = (waits, status.until)
        } else {
            waits = progress.places.isEmpty ? "已归入知识树，等待更新正文" : "等待归入知识树"
        }
    }
}

extension Library {
    /// 拆完了的这几件各归到哪了，照收藏的号
    func settleProgress(_ jobs: [ExtractRecords.Job]) throws -> [Int64: SettleProgress] {
        let since = jobs.filter { $0.state == .done && !$0.report.made.isEmpty }.reduce(into: [:]) { $0[$1.item] = $1.report.since ?? 0 }
        guard !since.isEmpty else { return [:] }
        let items = try KnowledgeStore.json(since.keys.sorted()), stuck = SettleStuck(knowledge.database), now = now()
        var found: [Int64: SettleProgress] = since.mapValues { _ in .init() }

        for one in try knowledge.settlingEntries(of: since.keys.sorted()) {
            let row = try stuck.row(one.entry).flatMap { $0.seen == one.seen ? $0 : nil }
            guard let row, row.againAt.map({ $0 > now }) ?? true else {
                found[one.item]?.places.insert(one.entry)
                continue
            }
            // 用户自己停的，不说没归成
            guard row.tries > 0 else { continue }
            var missed = found[one.item]?.unplaced ?? .init(entries: 0, why: row.why)
            missed.entries += 1
            missed.until = [missed.until, row.againAt].compactMap { $0 }.min()
            found[one.item]?.unplaced = missed
        }

        // 这一件排进来以后归过的几回：每份归进了哪几个主题、各做了什么
        var placed: [Int64: Set<String>] = [:], topics: [Int64: [(topic: String, seq: Int64, did: [String])]] = [:]
        for row in try knowledge.database.rows(Self.settledTurns, [items]) {
            guard let item = row[0].integer, let seq = row[1].integer, let entry = row[2].text, seq > since[item] ?? 0 else { continue }
            placed[item, default: []].insert(entry)
            guard let topic = try row[3].text.flatMap(knowledge.home), let did = row[4].text else { continue }
            if let at = topics[item]?.firstIndex(where: { $0.topic == topic }) {
                topics[item]?[at].seq = seq
                if topics[item]?[at].did.contains(did) == false { topics[item]?[at].did.append(did) }
            } else {
                topics[item, default: []].append((topic, seq, [did]))
            }
        }
        for (item, some) in topics {
            for one in some {
                guard let name = try knowledge.shape[one.topic]?.name else { continue }
                found[item]?.grew.append(.init(topic: .init(id: one.topic, name: name), did: one.did.joined(separator: "；")))
                if try unwritten(one.topic, since: one.seq, stuck) { found[item]?.writes.insert(one.topic) }
            }
        }
        for (item, entries) in placed {
            found[item]?.waiting = Int(try knowledge.database.rows(Self.waitingSayings, [KnowledgeStore.json(entries.sorted())])[0][0].integer ?? 0)
        }
        return found
    }

    static let settledTurns = """
        SELECT k.item_id, t.seq, e.id, d.topic, d.text FROM kb_items k JOIN kb_entries e ON e.item = k.id JOIN kb_turns t ON t.entry = e.id
        LEFT JOIN kb_did d ON d.turn = t.seq
        WHERE k.item_id IN (SELECT value FROM json_each(?)) AND t.hand = 'ai' AND t.undone_at IS NULL ORDER BY t.seq, d.n
        """
    static let waitingSayings = "SELECT COUNT(*) FROM kb_sayings WHERE entry IN (SELECT value FROM json_each(?)) AND state = 'waiting'"
    static let lastWriting = """
        SELECT MAX(w.seq) FROM kb_did d JOIN kb_turns w ON w.seq = d.turn WHERE d.topic = ? AND w.kind = 'write' AND w.undone_at IS NULL
        """

    /// 那一回归进去以后，这一页的正文还没跟上。跟过一回的，后来又动的是别的收藏的事；写了没写成的，那一页上写着，不算在这件上
    private func unwritten(_ topic: String, since seq: Int64, _ stuck: SettleStuck) throws -> Bool {
        guard try knowledge.database.rows(Self.lastWriting, [.text(topic)]).first?[0].integer ?? 0 < seq, try !knowledge.unwritten(in: topic).isEmpty,
              let seen = try knowledge.rows(.nodes, "WHERE id = ?", [.text(topic)]).first?["updated_at"] else { return false }
        return try stuck.row(topic)?.seen != seen
    }
}
