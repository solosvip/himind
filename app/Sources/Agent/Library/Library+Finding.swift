import Foundation
import Shared

// 新建分类以后在「尚未归类」里找一遍，资料库这边的几步（快速决策和技能第 15 张；记在 FindRecords，问模型在 CategoryFinder）。
// - 新建分类、改了分类说明时，给「快速决策」选了模型才记一行等用户点；没选的点了也找不了，不记。
// - 发出去的和自动放分类一样（标题、正文、文字稿和分类的名字、说明），只是这回发的是以前的收藏：选模型时同意的那句说的是自动发的
//   「不发送以前的收藏」，这里不自动发，那一行写清发给谁、发多少条，用户点了「查找」才发（2026-12-14 用户定）。
// - 问出来的不放进去，记成判断：够有把握的列在那一行等用户点，拿不准的在详情里写「可能是」。
// - 一次问一批（FindBatch，快速决策和技能第 18 张）；每问完一批都告诉窗口这几条变了：那一行的进度、详情里的「可能是」都跟着变。
extension Library {
    /// 要问的一条：它的文字、这几个分类各一道
    struct FindWork: Sendable {
        let item: Int64
        let categories: [Int64]
        /// 没字可看的是 nil：跳过，不发
        let material: String?
        let questions: [FilingWork.Question]

        var fingerprint: String { FilingWork(job: .init(item: item, attempts: 0), material: material ?? "", questions: []).fingerprint }
    }

    private var finding: FindRecords { database.categories.finding }

    /// 新建了一个分类：选了快速决策的模型才记一行，等用户在「尚未归类」顶上点「查找」。记不上只写日志，不挡着建分类
    func offerFind(_ category: CategoryAPI.Category) {
        do {
            guard Self.findsByText(category), try usesQuickDecide() else { return }
            try finding.offer(category.id, at: now())
        } catch {
            AgentLog.write("新建分类以后找一遍：第 \(category.id) 个分类没记上：\(error)")
        }
    }

    /// 图片没有字，图片那一套里找不出东西来
    private static func findsByText(_ category: CategoryAPI.Category) -> Bool { category.source != Source.image.id }

    /// 改了分类说明：再问用户要不要照新说明在尚未归类里找一遍（规格「什么时候问」）。记不上只写日志，不挡着存说明
    func reofferFind(_ category: CategoryAPI.Category) {
        do {
            guard Self.findsByText(category), try usesQuickDecide() else { return }
            try finding.reoffer(category.id, at: now())
        } catch {
            AgentLog.write("改了分类说明以后找一遍：第 \(category.id) 个分类没记上：\(error)")
        }
    }

    func finds() throws -> FindAPI.Finds {
        var finds: [FindAPI.Find] = []
        for row in try finding.rows() {
            let found = try database.pages.lookup(try finding.found(row.category))
            guard let state = FindAPI.State(rawValue: row.state.rawValue) else { continue }
            switch state {
            case .offered:
                let total = try finding.candidates(row.category)
                if total > 0 { finds.append(.init(category: row.category, state: state, asked: 0, total: total)) }
            case .done:
                if !found.isEmpty { finds.append(.init(category: row.category, state: state, asked: row.asked, total: row.total, found: found)) }
            case .finding, .stopped:
                let waiting = state == .finding ? findWaiting : nil
                finds.append(.init(category: row.category, state: state, asked: row.asked, total: row.total, found: found, problem: row.problem,
                                   waiting: waiting))
            }
        }
        return FindAPI.Finds(finds: finds)
    }

    func startFind(_ start: FindAPI.Start) throws -> FindAPI.Finds {
        guard try usesQuickDecide() else { throw Rejection(status: 409, message: "请先在设置的「AI 功能」中给「自动归类」选择模型") }
        if try !finding.start(start.categories, again: start.again ?? false, at: now()).isEmpty { findingBell.ring() }
        return try finds()
    }

    func stopFind(_ pick: FindAPI.Pick) throws -> FindAPI.Finds {
        try finding.stop(pick.categories)
        return try finds()
    }

    func closeFind(_ pick: FindAPI.Pick) throws -> FindAPI.Finds {
        try finding.close(pick.categories)
        return try finds()
    }

    /// 还有没有在找的（找完了的顺手标成找完）
    func findsLeft() throws -> Bool { try finding.next() != nil }

    /// 下一批要问的（FindBatch）：most 是所选模型一次最多问几道，items 是一批最多几条；都找完了、没有在找的回 nil
    func nextFindBatch(questions most: Int, items: Int = FindBatch.items) throws -> FindBatch? {
        guard try finding.next() != nil else { return nil }
        var works: [FindWork] = []
        for next in try finding.upcoming(items) {
            let asks = Set(next.categories)
            let work = FindWork(item: next.item, categories: next.categories, material: try filingMaterial(next.item),
                                questions: try filingQuestions { asks.contains($0.id) })
            guard FindBatch.fits(works, next: work, questions: most) else { break }
            works.append(work)
        }
        guard !works.isEmpty else { return nil }
        let places = Self.filingPlaces(try database.categories.all())
        return FindBatch(works, places: places)
    }

    /// 问完一批（answers 照 FindBatch.answers 分好，没字可看的是空的）：每条记下判断，照编号往后挪；窗口那边一回说完这几条变了
    func settleFinds(_ batch: FindBatch, by model: String, answers: [[Double?]]) throws {
        // 记下了、还没往后挪时停了后台：下回再问这几条一遍，不碍事
        for (work, answers) in zip(batch.works, answers) {
            if work.asks, !answers.isEmpty {
                try finding.note(work.item, by: model, material: work.fingerprint,
                                 answers: zip(work.questions, answers).map { .init(id: $0.category, chance: $1) }, at: now())
            }
            try finding.advance(work.categories, past: work.item)
        }
        _ = try finding.next()  // 最后一批问完马上算找完了，窗口这回再要就看得到
        changes.record(batch.works.map(\.item), content: false)
    }

    /// 没问通：这一批涉及的分类都停下，那一行写为什么，用户点「继续」再从这一批的第一条接着问
    func failFinds(_ batch: FindBatch, _ problem: String) throws {
        try finding.stop(Array(Set(batch.works.flatMap(\.categories))), problem: problem)
        changes.record(batch.works.prefix(1).map(\.item), content: false)
    }

    /// 接口暂时不通，等 seconds 秒再问（nil 是等完了、接着问）：在找的那几行写上等到几点，窗口照它写「稍后自动继续」
    func waitFinding(_ seconds: Double?, _ why: FindAPI.Waiting.Why, _ problem: String? = nil) {
        findWaiting = seconds.map { .init(until: now().addingTimeInterval($0), why: why, problem: problem) }
        if let next = (try? finding.next()) ?? nil { changes.record([next.item], content: false) }
    }

    /// 没选模型：在找的都停下
    func failFinding(_ problem: String) throws {
        guard let next = try finding.next() else { return }
        try finding.stop(try finding.rows().filter { $0.state == .finding }.map(\.category), problem: problem)
        changes.record([next.item], content: false)
    }
}
