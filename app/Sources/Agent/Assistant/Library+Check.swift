import Foundation
import Shared

// 每日检查（助手第 09 张）在资料库这边的几步：挑出上回以后新来的、把像是不对的列成一张单子、他点「不改」。点「改」和撤走 Library+Edits。
// 一直只有一张：新的一回把没点过、还作数的带过去。列的只是打算，真改的时候照那会儿的样子再核对一遍。
extension Library {
    static let checkTitle = "每日检查"
    /// 每天几点看；没看成的过多久再来
    static let checkHour = 21, checkAgain: TimeInterval = 3600

    // MARK: - 什么时候看、看哪些

    /// 还要等多少秒；0 是现在就看：从来没看过、到点了、睡过了
    func checkWait() throws -> TimeInterval {
        guard let marks = try checkMarks(), marks.open != true else { return 0 }
        let now = now()
        if let failed = marks.failed.flatMap(CoreDatabase.date) { return max(0, Self.checkAgain - max(0, now.timeIntervalSince(failed))) }
        guard let last = marks.last.flatMap(CoreDatabase.date) else { return 0 }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let next = calendar.nextDate(after: last, matching: DateComponents(hour: Self.checkHour), matchingPolicy: .nextTime)
        return max(0, (next ?? last).timeIntervalSince(now))
    }

    private func checkMarks() throws -> CheckMarks? {
        try database.setting(CheckMarks.setting).flatMap { try? JSONDecoder().decode(CheckMarks.self, from: Data($0.utf8)) }
    }

    private func setCheckMarks(_ change: (inout CheckMarks) -> Void) throws {
        var marks = try checkMarks() ?? CheckMarks(from: now())
        change(&marks)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        try database.setSetting(CheckMarks.setting, String(decoding: try encoder.encode(marks), as: UTF8.self))
    }

    /// 换了模型：上回没看成的不用再等
    func checkModelChanged() throws {
        if try checkMarks()?.failed != nil { try setCheckMarks { $0.failed = nil } }
    }

    /// 上回以后新存的、刚被自动放过类的收藏；新整理出来的提示词；知识库里新写的、新添了出处的几句。他自己放过、改过的不看
    func checkWork(_ limits: DailyCheck.Limits) throws -> CheckWork {
        var marks = try checkMarks() ?? CheckMarks(from: now())
        let items = try fresh("""
            SELECT CAST(i.id AS TEXT) AS key, i.id AS id,
              MAX(i.saved_at, COALESCE((SELECT MAX(f.filed_at) FROM ai_filings f WHERE f.item_id = i.id), '')) AS at
            FROM items i WHERE i.trashed_at IS NULL AND i.withheld = 0
              AND NOT EXISTS (SELECT 1 FROM item_categories c WHERE c.item_id = i.id
                AND NOT EXISTS (SELECT 1 FROM ai_filings f WHERE f.item_id = c.item_id AND f.category_id = c.category_id))
              AND NOT EXISTS (SELECT 1 FROM assistant_changes a WHERE a.item_id = i.id AND a.state = 'done'
                AND json_extract(a.change, '$.edit.filed') IS NOT NULL)
            """, after: &marks.items, limits.items).compactMap(\.integer)
        let prompts = try fresh("""
            SELECT CAST(id AS TEXT) AS key, id, made_at AS at FROM prompts WHERE trashed_at IS NULL AND withheld = 0
            """, after: &marks.prompts, limits.prompts).compactMap(\.integer)
        let claims = try fresh("""
            SELECT o.id AS key, o.claim AS id, o.at AS at FROM kb_sources o JOIN kb_claims c ON c.id = o.claim
            WHERE c.gone_at IS NULL AND c.whole = 0 AND c.state IN ('current', 'unsure') AND json_extract(c.mine, '$.text') IS NULL
            """, after: &marks.claims, limits.claims).compactMap(\.text)
        let once = claims.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        let more = items.count >= limits.items || prompts.count >= limits.prompts || claims.count >= limits.claims
        return .init(groups: try trays(items), prompts: prompts, claims: once,
                     looked: .init(items: items.count, prompts: prompts.count, claims: once.count, more: more), until: marks)
    }

    /// 比记号晚的，先来的在前；记号跟着挪到最后一行
    private func fresh(_ select: String, after spot: inout CheckMarks.Spot, _ most: Int) throws -> [SQLite.Value] {
        let rows = try knowledge.database.rows("SELECT id, at, key FROM (\(select)) WHERE (at, key) > (?, ?) ORDER BY at, key LIMIT ?",
                                               [.text(spot.at), .text(spot.key), .integer(Int64(most))])
        if let last = rows.last, let at = last[1].text, let key = last[2].text { spot = .init(at: at, key: key) }
        return rows.map { $0[0] }
    }

    // MARK: - 一回

    /// 开一张新的：上一张里没点过、还作数的带过来
    func beginCheck(_ work: CheckWork, by model: String) throws -> Int64 {
        let edits = database.edits
        let id = try database.together {
            let last = try edits.sheet(), waiting = try last.map(edits.rows)?.filter { $0.state == .undone && !$0.declined } ?? []
            let id = try edits.begin(.check, Self.checkTitle, line: nil, model: model, was: .init(unsorted: 0, counts: [:], looked: work.looked), at: now())
            let still = Set(try standing(waiting).map(\.id))
            try edits.carry(waiting.map(\.id).filter(still.contains), to: id)
            try edits.drop(waiting.map(\.id).filter { !still.contains($0) })
            if let last { try edits.clear(last) }
            return id
        }
        try setCheckMarks { $0.open = true }
        checkingNow = id
        changes.recordAssistant()
        return id
    }

    /// 一样看完了：下回从这儿往后
    func passed(_ part: CheckWork.Part, _ work: CheckWork) throws {
        try setCheckMarks { marks in
            switch part {
            case .items: marks.items = work.until.items
            case .prompts: marks.prompts = work.until.prompts
            case .claims: marks.claims = work.until.claims
            }
        }
    }

    /// 看完了、没看成；stopped 是后台要关了，下回打开接着看。batch 是 nil 的这一回没有新的，没开单子
    func endCheck(_ batch: Int64?, stopped: Bool = false, problem: String? = nil) throws {
        checkingNow = nil
        let now = now(), stamp = CoreDatabase.timestamp(now)
        if !stopped {
            try setCheckMarks { marks in
                marks.open = nil
                if problem == nil { (marks.last, marks.failed) = (stamp, nil) } else { marks.failed = stamp }
            }
        }
        if let batch { try database.edits.end(batch, stopped ? .stopped : problem == nil ? .done : .failed, problem: stopped ? nil : problem, at: now) }
        changes.recordAssistant()
    }

    // MARK: - 列上去

    func list(_ edit: Edit, _ item: Int64? = nil, _ why: String?, _ batch: Int64) throws {
        try database.edits.add(edit, item: item, why: why, to: batch, as: .undone, at: now())
        changes.recordAssistant()
    }

    /// 没分类的该放哪、放错了的该放哪。它说该新起一类的、拿不准的不列：那些叫助手归一遍类
    func checked(_ answers: [(SortScript.Item, SortScript.Answer)], in batch: Int64) throws {
        let shelves = database.categories
        for (item, answer) in answers {
            guard case .place(let places) = answer.verdict, try !database.edits.isListed(item: item.id) else { continue }
            let refused = try shelves.filing.refused(item.id), homes = try shelves.homes(of: item.id)
            let into = places.filter { homes[$0] == nil && !refused.contains($0) }, out = homes.keys.filter { !places.contains($0) }.sorted()
            // 看的这会儿他动过的不列；已经放好的，只是还能多放一类，不算放错
            guard Set(homes.keys) == Set(item.homes), !into.isEmpty, homes.isEmpty || !out.isEmpty else { continue }
            // 点了改就算他定的：不写是哪个模型放的
            let from = try out.map { try shelves.leaving(item.id, $0, homes[$0] ?? "") }
            let to = try into.map { ItemCategories.Refiled.Into(place: try shelves.place($0)) }
            try list(.filed(.init(out: from, into: to)), item.id, answer.why, batch)
        }
    }

    /// 给它看的几条提示词：题目、分类和开头一截
    func checkPrompts(_ ids: [Int64]) throws -> [CheckScript.Prompt] {
        try ids.compactMap { id in
            guard let now = try promptNow(id), !now.isWithheld, now.trashed == nil, let row = try database.prompts.row(id) else { return nil }
            return .init(id: id, shelf: now.shelf.path, title: now.title, text: String(row.text.prefix(Self.checkLength)))
        }
    }

    /// 一条提示词给它看多少字；一句说法给原话前后各多少字
    static let checkLength = 600, checkAround = 120

    func checked(_ answers: [(CheckScript.Prompt, CheckScript.Fault, String?)], in batch: Int64) throws {
        for (prompt, fault, why) in answers {
            guard try !database.edits.isListed(prompt: prompt.id), let now = try promptNow(prompt.id), !now.isWithheld, now.trashed == nil,
                  let row = try database.prompts.row(prompt.id), let did = try doing(fault, now, row) else { continue }
            try list(.prompted(.init(id: prompt.id, title: now.title, did: did)), nil, why, batch)
        }
    }

    /// 他自己改过的那一样不提；标了星、改过的，不说它不是提示词
    private func doing(_ fault: CheckScript.Fault, _ now: PromptNow, _ row: PromptRecords.Row) throws -> PromptEdit.Did? {
        switch fault {
        case .notPrompt: return row.mine ? nil : .trashed(from: nil, to: CoreDatabase.timestamp(self.now()))
        case .title(let text):
            guard !row.edited.contains(.title), let title = try? Self.promptTitle(text), title != now.title else { return nil }
            return .titled(from: now.title, to: title)
        case .shelf(let name):
            guard !row.edited.contains(.category), let to = try? promptShelf(name, beside: now.shelf.kind), to.id != now.shelf.id else { return nil }
            return .moved(from: now.shelf, to: to)
        }
    }

    // MARK: - 他点的

    /// 这几处不改，以后也不再提；又放回单子
    func decline(_ asked: CheckAPI.Declining) throws -> EditAPI.Done {
        guard let batch = try batch(asked.batch), batch.kind == .check else { throw Rejection(status: 404, message: "找不到这张检查单") }
        let rows = try database.edits.rows(of: batch.id).filter { asked.rows.contains($0.id) && $0.state == .undone }
        try database.together { try database.edits.decline(rows.map(\.id), at: asked.on ? now() : nil) }
        changes.recordAssistant()
        return .init(batch: try editBatch(batch.id))
    }

    // MARK: - 给窗口、给助手的

    func checkSheet() throws -> CheckAPI.Sheet {
        let batch = try database.edits.sheet()
        let left = try batch.map(waiting)?.count ?? 0
        return .init(on: try storedAIModels().uses[AIModelAPI.Feature.dailyCheck.rawValue] != nil, running: checkingNow != nil, batch: batch, left: left,
                     checkedAt: try checkMarks()?.last.flatMap(CoreDatabase.date), off: try automatic(.check) ? nil : true)
    }

    /// 单子上等他点的几处：没点过改，也没说不改
    func waiting(on batch: Int64) throws -> [EditRow] { try standing(try database.edits.rows(of: batch).filter { $0.state == .undone && !$0.declined }) }

    /// 单子上的一处处，照窗口里的先后：收藏、提示词、知识库，各把新列的放前面。
    /// 眼下这张里不作数了的不算；以前的那几张只剩他点过改的，点过不改的不列
    func listed(_ batch: EditRecords.Batch) throws -> [EditRow] {
        var rows = try database.edits.rows(of: batch.id)
        guard batch.kind == .check else { return rows }
        if try batch.id == database.edits.sheet() {
            let still = Set(try standing(rows.filter { $0.state == .undone }).map(\.id))
            rows.removeAll { $0.state == .undone && !still.contains($0.id) }
        } else { rows.removeAll(where: \.declined) }
        func kind(_ row: EditRow) -> Int { row.item != nil ? 0 : row.edit?.page == nil ? 1 : 2 }
        return rows.sorted { (kind($0), -$0.id) < (kind($1), -$1.id) }
    }

    /// 还作数的几处：原来的还是那样，要去的地方还没去，没进废纸篓，也没设成不给其他 AI 看
    private func standing(_ rows: [EditRow]) throws -> [EditRow] {
        let marks = try database.marks.states(rows.compactMap(\.item)), gate = try knowledge.readerGate()
        var pages: [String: Knowledge.Topic] = [:]
        return try rows.filter { row in
            switch row.edit {
            case .filed(let refiled)?:
                guard let item = row.item, marks[item]?.withheld == false, try database.trash.isTrashed(item) == false else { return false }
                let shelves = database.categories, homes = try shelves.homes(of: item)
                let out = try refiled.out.map { try shelves.now($0.place) }, into = try refiled.into.map { try shelves.now($0.place) }
                func has(_ shelf: Int64?) -> Bool? { shelf.map { homes[$0] != nil } }
                return out.allSatisfy { has($0) == true } && into.allSatisfy { has($0) == false } && (!out.isEmpty || homes.isEmpty)
            case .prompted(let one)?:
                guard let now = try promptNow(one.id), !now.isWithheld, now.trashed == nil else { return false }
                return switch one.did {
                case .titled(let from, _): now.title == from
                case .moved(let from, let to): try now.shelf.id == from.id && hasPromptShelf(to.id)
                default: true
                }
            case .known(let known)?:
                guard let spot = known.spot, !gate.claims.contains(spot), !gate.hidden.contains(known.topic) else { return false }
                if pages[known.topic] == nil { pages[known.topic] = try? knowledge.topic(known.topic) }
                return pages[known.topic]?.claims.contains { $0.id == spot && $0.isListed(as: known) } ?? false
            default: return true
            }
        }
    }
}

extension Knowledge.Claim {
    /// 还是列的时候那句，他也没有自己改过
    func isListed(as known: KnownEdit) -> Bool {
        !editedFields.contains("text") && (short ?? text) == (known.did == .worded ? known.from : known.said)
    }
}
