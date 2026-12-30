import Foundation
import Shared

// 沉淀的队伍在资料库这一头（知识库第 05 张）。没有另存一张队伍表：等着归的就是还没归进知识树的条目，等着写的就是说法动过、还没重写的主题，都是现查的。
// 没成的、用户停下的先放着，记在 kb_stuck（SettleStuck）。真正干活的是 Settler。
extension Library {
    /// 要归的一份。seen 是取它的那一刻它是什么时候改的：问的这会儿又变过，归好的那份就不能用了
    struct ToPlace: Sendable {
        let entry: Knowledge.Pending
        let seen: String
    }

    /// 要写的一页。since 是上回写过以后头一回动它是什么时候
    struct ToWrite: Sendable {
        let topic: String
        let since: Date
    }

    private var stuck: SettleStuck { SettleStuck(knowledge.database) }

    // MARK: - 下一件

    /// 选没选沉淀用的模型
    func settles() throws -> Bool { try storedAIModels().uses[AIModelAPI.Feature.knowledgeSettle.rawValue] != nil }

    /// 拆出来的还往不往树上归：开着「每存一条，自己读一遍」就不归了
    func settlesEntries() throws -> Bool { try settles() && studySince() == nil }

    func nextToPlace() throws -> ToPlace? {
        guard let entry = try knowledgePending(limit: 1, ready: now()).first, let seen = try settleSeen(entry.entry) else { return nil }
        return .init(entry: entry, seen: seen)
    }

    /// 现在能写的主题，等得久的在前
    func topicsToWrite(limit: Int = 50) throws -> [ToWrite] {
        let now = now()
        return try knowledge.database.rows(KnowledgeStore.nextTopics, [.text(CoreDatabase.timestamp(now)), .integer(Int64(limit))]).compactMap { row in
            row[0].text.map { .init(topic: $0, since: row[1].text.flatMap(CoreDatabase.date(from:)) ?? now) }
        }
    }

    /// 用户最近一回自己改主题是什么时候：正改着，先不写，免得写好了又要重写。加主干、标星这些没动到哪个主题的不算
    func lastTopicEdit() throws -> Date? {
        try knowledge.database.rows("""
            SELECT MAX(at) FROM (SELECT at, hand, kind FROM kb_turns ORDER BY seq DESC LIMIT 50) WHERE hand = 'user' AND kind != 'other'
            """).first?[0].text.flatMap(CoreDatabase.date(from:))
    }

    /// 拆的那边这会儿还有能做的：一批正拆着，先归不写，一页不反复写
    func extracting() throws -> Bool { try extractStopped() == nil && database.extracts.working() }

    /// 没成的里头最早什么时候又该来一回
    func settleNextAt() throws -> Date? { try stuck.nextAt(after: now()) }

    /// 是哪条收藏；条目、主题是 nil
    private func studied(_ what: String) -> Int64? { what.hasPrefix(SettleStuck.item) ? Int64(what.dropFirst()) : nil }

    /// 条目、主题、说法、收藏是什么时候改的；没了是 nil
    private func settleSeen(_ what: String) throws -> String? {
        if let item = studied(what) { return try knowledge.database.rows("SELECT updated_at FROM items WHERE id = ?", [.integer(item)]).first?[0].text }
        let table = switch KnowledgeID.kind(of: what) {
        case .entry: "kb_entries"
        case .claim: "kb_claims"
        default: "kb_nodes"
        }
        return try knowledge.database.rows("SELECT updated_at FROM \(table) WHERE id = ?", [.text(what)]).first?[0].text
    }

    // MARK: - 整队停住

    private static let settleStopped = "knowledge.settle.stopped"

    /// 整队停在这里的原因（密钥不对、余额不足、连着几回没成）；没停是 nil
    func settleStopped() throws -> String? {
        let why = try database.setting(Self.settleStopped)
        return why?.isEmpty == false ? why : nil
    }

    func setSettleStopped(_ why: String?) throws {
        guard try settleStopped() != why else { return }
        try database.setSetting(Self.settleStopped, why ?? "")
        // 每一件上都写着：说一件的名字，窗口就把整串重取一回
        if let job = try database.extracts.listed().first { changes.recordKnowledge([job.name]) }
        if try studySince() != nil { studySaid() }
    }

    // MARK: - 做完一件

    /// 归好的交进去；回这一份还有没有没归的。问的这会儿它自己变过的不收
    func storePlaced(_ steps: [Knowledge.Settle.Step], from one: ToPlace, model: String) throws -> Bool {
        guard try settleSeen(one.entry.entry) == one.seen else { throw Rejection(status: 409, message: "归类的时候这一份又改过") }
        _ = try knowledge.settle(.init(entry: one.entry.entry, model: model, ops: steps), at: now())
        return try waits(one.entry.entry)
    }

    /// 写好的存回去；回还等着写的几面。nil：问的这会儿那一页动过，没存
    func finishWriting(_ steps: [Knowledge.Settle.Step], asked page: WriteQuestion.Page, model: String) throws -> Set<String>? {
        guard try storeWritten(steps, asked: page, model: model) != nil else { return nil }
        return try knowledge.unwritten(in: page.id)
    }

    /// 做到一件、做完一件：跟窗口说一声
    func settleStepped(_ what: String) throws {
        if studied(what) != nil { return studySaid() }
        if let job = try settleJob(what) { changes.recordKnowledge([job.name]) }
    }

    /// 做一件问 AI 花了的：记在它那条收藏的那一件「拆」上，也记进账本。什么时候拆完的不变，进度窗口照它排先后。
    /// 那一件已经没了的，账照记
    func settleSpent(_ what: String, _ spent: ExtractSpent, model: String) throws {
        guard spent.asks > 0 else { return }
        if let item = studied(what) { return try studySpent(item, spent, model: model) }
        try database.together {
            try knowledgeSpent(spent, .settle, model: model)
            guard var job = try settleJob(what) else { return }
            job.report.add(spent)
            try database.extracts.save(job)
        }
    }

    private func settleJob(_ what: String) throws -> ExtractRecords.Job? {
        guard studied(what) == nil else { return nil }
        return try settleItem(what).flatMap { try database.extracts.job(item: $0) }
    }

    /// 算在哪条收藏上：条目是它自己那条，主题是最后归进它的那条
    private func settleItem(_ what: String) throws -> Int64? {
        try knowledge.database.rows(KnowledgeID.kind(of: what) == .entry ? Self.entryItem : Self.topicItem, [.text(what)]).first?[0].integer
    }

    static let entryItem = "SELECT k.item_id FROM kb_entries e JOIN kb_items k ON k.id = e.item WHERE e.id = ?"
    static let topicItem = """
        SELECT k.item_id FROM kb_did d JOIN kb_turns t ON t.seq = d.turn JOIN kb_entries e ON e.id = t.entry JOIN kb_items k ON k.id = e.item
        WHERE d.topic = ? ORDER BY d.turn DESC LIMIT 1
        """

    // MARK: - 没成的、停下的

    /// 没成，先放着：同一个样子连着没成，隔得越来越久再来，retries 用完了等用户点重试。seen 不写的照它现在的样子
    func settleMissed(_ what: String, seen: String? = nil, _ why: String, retries: [TimeInterval]) throws {
        guard let seen = try seen ?? settleSeen(what) else { return }
        let before = try stuck.row(what).flatMap { $0.seen == seen ? $0 : nil }
        // 正好这会儿用户停了它：照用户的
        guard before?.tries != 0 else { return }
        let tries = (before?.tries ?? 0) + 1, at = now()
        try stuck.put(.init(what: what, seen: seen, tries: tries, againAt: tries > retries.count ? nil : at.addingTimeInterval(retries[tries - 1]),
                            why: why), at: at)
        settleSaid(what)
    }

    func settleDone(_ what: String) throws {
        guard try stuck.row(what) != nil else { return }
        try stuck.clear(what)
        settleSaid(what)
    }

    /// 用户停着的，后来又没变过
    func settleHeld(_ what: String) throws -> Bool {
        guard let row = try stuck.row(what), row.tries == 0 else { return false }
        return try row.seen == settleSeen(what)
    }

    /// 用户停下一条收藏：没归的几份、等着写的几页都停着，等用户点重试；后来又改过、又来了新的，照样接着来。回停了哪几样
    func holdSettle(_ item: Int64) throws -> Set<String> {
        let held = try settleThings(item).filter { try KnowledgeID.kind(of: $0) == .entry ? waits($0) : !knowledge.unwritten(in: $0).isEmpty }
        for what in held {
            guard let seen = try settleSeen(what) else { continue }
            try stuck.put(.init(what: what, seen: seen, tries: 0, againAt: nil, why: "已停止"), at: now())
            settleSaid(what)
        }
        return Set(held)
    }

    /// 用户点了重试、又点了开始：这条收藏里没成的、停下的马上再来
    func releaseSettle(_ item: Int64) throws { for what in try settleThings(item) + [SettleStuck.item + String(item)] { try settleDone(what) } }

    /// 主题那一页上点了重试：并进别处的跟过去。没有这个主题是 nil
    func releaseSettle(topic asked: String) throws -> String? {
        guard let topic = try knowledge.home(asked), try knowledge.shape[topic]?.kind == .topic else { return nil }
        try settleDone(topic)
        return topic
    }

    /// 换了沉淀用的模型：没成的都重新来，用户自己停的照旧停着
    func forgetSettleTries() throws { try stuck.forgetTried() }

    /// 后台启动时：后来又变过的、已经没了的几行不留
    func tidySettle() throws { try stuck.tidy() }

    /// 一条收藏的几份（归知识树的方向的）、归进去过的几个主题
    private func settleThings(_ item: Int64) throws -> [String] {
        let topics = try knowledge.database.rows(Self.grownTopics, [.integer(item)]).compactMap { try $0[0].text.flatMap(knowledge.home) }
        return try knowledge.settlingEntries(of: [item]).map(\.entry) + topics.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }

    static let grownTopics = """
        SELECT DISTINCT d.topic FROM kb_items k JOIN kb_entries e ON e.item = k.id JOIN kb_turns t ON t.entry = e.id JOIN kb_did d ON d.turn = t.seq
        WHERE k.item_id = ? AND t.undone_at IS NULL
        """

    /// 这一份还有没归的话
    private func waits(_ entry: String) throws -> Bool {
        try !knowledge.database.rows("SELECT 1 FROM kb_sayings WHERE entry = ? AND state = 'pending' LIMIT 1", [.text(entry)]).isEmpty
    }

    /// 主题那一页写着上回没写成没有，变了说一声；条目的写在它那条收藏的那一件上（settleStepped）
    private func settleSaid(_ what: String) { if KnowledgeID.kind(of: what) == .node { changes.recordKnowledge([what]) } }
}
