import Foundation
import Shared

// 把已有的 GitHub 项目重新整理一遍，资料库这边的几步（GitHub这条线第 16 张；一个个问模型在 Reworker，名单在 ReworkRecords）：
// - 样本整理好只记在名单里，收藏一个字不动；用户说替换（rest）才换上，往后的整理好一个换一个。看完说放弃，名单一删就算完。
// - 换上时用户自己改过的几样照现在的留着（ProjectIntro.keeping）；表里没有的标签、建议的新标签也是到换上时才算。
// - 分类、封面、归档不动。
extension Library {
    /// 核心库 settings 里记手上这一趟的那一格；没有是空的
    private static let reworkKey = "github_rework"

    /// 手上这一趟
    struct ReworkRun: Codable, Sendable, Equatable {
        /// 换了一趟就换一个：上一趟问到一半的回来了，不记到这一趟上
        var id = UUID()
        let mode: ProjectReworkAPI.Mode
        /// 样本看过了，换上它们、整理剩下的
        var rest = false
        var paused = false
        /// 不是用户暂停的，是出了毛病：为什么
        var problem: String?
    }

    /// 整理好的一个。只重挑标签的没有 intro
    struct Reworked: Codable, Sendable, Equatable {
        var intro: ProjectIntro?
        var tags: [String]
        var suggested: [String]

        /// 换上以后的样子。table 是现在的标签表：整理的那会儿改了名、删掉了的不用
        func over(_ now: ProjectIntro, table: Set<String>) -> ProjectIntro {
            var next = intro ?? now
            next.tags = tags.filter(table.contains)
            return next.keeping(now)
        }
    }

    struct ReworkJob: Sendable {
        let item: Int64
        let run: ReworkRun
        let material: IntroPrompt.Material
        let intro: ProjectIntro
    }

    func reworkRun() throws -> ReworkRun? {
        try database.setting(Self.reworkKey).flatMap { try? JSONDecoder().decode(ReworkRun.self, from: Data($0.utf8)) }
    }

    private func keep(_ run: ReworkRun?) throws {
        try database.setSetting(Self.reworkKey, try run.map { String(decoding: try JSONEncoder().encode($0), as: UTF8.self) } ?? "")
    }

    // MARK: - 用户点的

    func startRework(_ mode: ProjectReworkAPI.Mode) throws {
        try needsIntroModel()
        if let run = try reworkRun(), try reworkState(run).phase != .done { throw Rejection(status: 409, message: "正在重新整理，请先结束") }
        let items = Self.spread(try reworkable(mode))
        guard !items.isEmpty else { throw Rejection(status: 409, message: "没有可重新整理的项目") }
        try database.together {
            try database.reworks.start(items, samples: ProjectReworkAPI.firstSamples)
            try keep(ReworkRun(mode: mode))
        }
    }

    /// 暂停着的接着来；样本看完了的换上、整理剩下的
    func proceedRework() throws {
        guard var run = try reworkRun() else { return }
        switch try reworkState(run).phase {
        case .paused: (run.paused, run.problem) = (false, nil)
        case .sampled: (run.rest, run.paused, run.problem) = (true, false, nil)
        case .sampling, .running, .done: return
        }
        try needsIntroModel()
        try keep(run)
    }

    /// problem：不是用户点的，是出了毛病
    func pauseRework(_ problem: String? = nil) throws {
        guard var run = try reworkRun(), !run.paused else { return }
        (run.paused, run.problem) = (true, problem)
        try keep(run)
    }

    func finishRework() throws {
        try database.together {
            try database.reworks.clear()
            try keep(nil)
        }
    }

    /// 没整理成的再来；item 是 nil 就是都再来
    func retryRework(_ item: Int64?) throws {
        let failed = try database.reworks.all().filter { $0.state == .failed && (item == nil || $0.item == item) }
        guard !failed.isEmpty else { return }
        try needsIntroModel()
        try database.together { for row in failed { try database.reworks.set(row.item, .waiting) } }
    }

    // MARK: - 到哪了

    func reworkState() throws -> ProjectReworkAPI.State {
        let run = try reworkRun().map(reworkState)
        // 数一遍要读每个项目的介绍，整理着的时候隔几秒问一回，不数
        if let run, run.phase != .done { return .init(plans: [], run: run) }
        return .init(plans: try ProjectReworkAPI.Mode.allCases.map { .init(mode: $0, count: try reworkable($0).count) }, run: run)
    }

    private func reworkState(_ run: ReworkRun) throws -> ProjectReworkAPI.Run {
        let all = try database.reworks.all(), target = run.rest ? all : all.filter(\.sample)
        let left = target.count { $0.state == .waiting || (run.rest && $0.state == .ready) }
        // 样本都没整理成、后面也没有了，就没什么可看的
        let sampled = !run.rest && (all.contains { $0.state == .ready } || all.count > target.count)
        let phase: ProjectReworkAPI.Run.Phase = left == 0 ? (sampled ? .sampled : .done) : run.paused ? .paused : run.rest ? .running : .sampling
        let failed = try all.filter { $0.state == .failed }.map {
            ProjectReworkAPI.Failed(id: $0.item, name: try reworkName($0.item), problem: $0.problem ?? "")
        }
        return .init(mode: run.mode, phase: phase, total: all.count, target: target.count, done: target.count - left,
                     problem: phase == .paused ? run.problem : nil, failed: failed)
    }

    /// 整理好、还没换上的，新旧两份
    func reworkSamples() throws -> ProjectReworkAPI.Samples {
        let table = Set(try usageTags().map(\.name))
        return .init(samples: try database.reworks.all().filter { $0.state == .ready }.compactMap { row in
            guard let fresh = Self.reworked(row), let intro = try projectIntro(item: row.item) else { return nil }
            return .init(id: row.item, name: try reworkName(row.item), intro: intro, fresh: fresh.over(intro, table: table))
        })
    }

    private func reworkName(_ item: Int64) throws -> String { try database.detailItem(item).flatMap { GitHubLink($0.url)?.name } ?? "" }

    /// 能整理的：已经有介绍的。标签是用户自己定的，只重挑标签时没有可挑的
    private func reworkable(_ mode: ProjectReworkAPI.Mode) throws -> [ReworkRecords.Candidate] {
        try database.reworks.candidates().filter { one in
            guard let intro = GitHubIntro.read(in: root.appending(path: one.folder, directoryHint: .isDirectory)) else { return false }
            return mode == .all || intro.edited?.contains(.tags) != true
        }
    }

    /// 各分类轮着取一个：排在前面当样本的尽量每个分类都看得到
    private static func spread(_ all: [ReworkRecords.Candidate]) -> [Int64] {
        var rounds: [Int64?: Int] = [:]
        return all.enumerated().map { index, one in
            let round = rounds[one.category, default: 0]
            rounds[one.category] = round + 1
            return (round, index, one.item)
        }.sorted { ($0.0, $0.1) < ($1.0, $1.1) }.map(\.2)
    }

    // MARK: - 整理一个

    /// 手上能做的下一步：该换上的先换上（当场换好，接着找下一个），再是要问模型的。停着、没有了是 nil
    func nextRework() throws -> ReworkJob? {
        while let run = try reworkRun(), !run.paused {
            if run.rest, let ready = try database.reworks.first(.ready, samples: false) {
                try putRework(ready.item, Self.reworked(ready))
                continue
            }
            guard let row = try database.reworks.first(.waiting, samples: !run.rest) else { return nil }
            do {
                // 排上以后介绍没了、标签改成自己定的了：不用整理了
                guard let intro = try projectIntro(item: row.item), run.mode == .all || intro.edited?.contains(.tags) != true else {
                    try database.reworks.drop(row.item)
                    continue
                }
                if let material = try introMaterial(row.item, filing: false) { return ReworkJob(item: row.item, run: run, material: material, intro: intro) }
                try database.reworks.set(row.item, .failed, problem: "项目没有简介和说明书，无法生成")
            } catch {
                AgentLog.write("重新整理：第 \(row.item) 条的内容读不出来：\(error)")
                try database.reworks.set(row.item, .failed, problem: "读不出这个项目的内容")
            }
        }
        return nil
    }

    /// 整理好了。样本先记着，等用户看；看过以后的当场换上
    func keepRework(_ said: Reworked, for job: ReworkJob) throws {
        guard let run = try stillWants(job) else { return }
        if run.rest { return try putRework(job.item, said) }
        try database.reworks.set(job.item, .ready, answer: String(decoding: try JSONEncoder().encode(said), as: UTF8.self))
    }

    func missRework(_ job: ReworkJob, _ why: String) throws {
        if try stillWants(job) != nil { try database.reworks.set(job.item, .failed, problem: why) }
    }

    /// 问的那会儿这一趟收起来了、换了一趟：回来的不要了
    private func stillWants(_ job: ReworkJob) throws -> ReworkRun? {
        guard let run = try reworkRun(), run.id == job.run.id, try database.reworks.one(job.item)?.state == .waiting else { return nil }
        return run
    }

    private func putRework(_ item: Int64, _ fresh: Reworked?) throws {
        guard let fresh, let now = try projectIntro(item: item) else { return try database.reworks.set(item, .failed, problem: "读不出这个项目的内容") }
        let next = fresh.over(now, table: Set(try usageTags().map(\.name)))
        // 以前的一大批，按意思搜的排到夜里算
        if next != now, try !saveIntro(next, item: item, later: true) { return try database.reworks.set(item, .failed, problem: "找不到这个项目的原始数据") }
        if now.edited?.contains(.tags) != true { try noteProposals(fresh.suggested, item: item) }
        try database.reworks.set(item, .put)
    }

    private static func reworked(_ row: ReworkRecords.Row) -> Reworked? {
        row.answer.flatMap { try? JSONDecoder().decode(Reworked.self, from: Data($0.utf8)) }
    }

    /// 标签表改名、合并、删除时，还没换上的跟着换（Library+Tags 的 retag）
    func retagReworks(_ swapped: ([String]) -> [String]) throws {
        for row in try database.reworks.all() where row.state == .ready {
            guard var fresh = Self.reworked(row), swapped(fresh.tags) != fresh.tags else { continue }
            fresh.tags = swapped(fresh.tags)
            try database.reworks.set(row.item, .ready, answer: String(decoding: try JSONEncoder().encode(fresh), as: UTF8.self))
        }
    }
}
