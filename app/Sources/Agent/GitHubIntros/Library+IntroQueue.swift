import Foundation
import Shared

// AI 写 GitHub 项目的介绍，资料库这边的几步（GitHub这条线第 08 张；问模型在 IntroWriter）：
// - 排上：选好模型以后新收的，重新抓取时还没有介绍的。以前存的、点过星一大批存进来的不自己写，用户点了补写才排（要花钱）。
// - 发出去的是项目公开主页上的字，加上 GitHub 那一套分类的名字和说明；用户写的原因、别的收藏都不发。
// - 写好：存成介绍（saveIntro），还尚未归类的放进它挑的分类，记成 AI 放的；写的那会儿用户放过、移出去过的不动。
// 分类在这一回里一起问了，自动归类不再拿这些项目问一遍（Library+Filing）。
extension Library {
    private static let introsStoppedKey = "github_intros_stopped"

    /// 设置里给「GitHub 项目介绍」选了模型
    func writesIntros() throws -> Bool { try storedAIModels().uses[AIModelAPI.Feature.projectIntro.rawValue] != nil }

    /// 整队停住了是为什么
    func introsStopped() throws -> String? { try database.setting(Self.introsStoppedKey).flatMap { $0.isEmpty ? nil : $0 } }
    func setIntrosStopped(_ why: String?) throws { try database.setSetting(Self.introsStoppedKey, why ?? "") }

    /// 刚收下的、重新抓取过的。排不上只记日志，不挡着存收藏
    func queueIntro(_ item: Int64, source: Source) {
        guard source == .github else { return }
        do {
            guard try writesIntros(), try automatic(.intros), try projectIntro(item: item) == nil else { return }
            try database.intros.add(item, .new)
            introBell.ring()
        } catch {
            AgentLog.write("项目介绍：第 \(item) 条没排上：\(error)")
        }
    }

    /// 换了模型：没写成的从头来；不用了就都不写了。停住的由 IntroWriter 接上（splitBell）
    func introModelChanged() throws {
        if try writesIntros() { changes.record(try database.intros.retry(), content: false) } else { try database.intros.clear() }
    }

    /// 用户点了要写这一个
    func askIntro(_ item: Int64) throws {
        guard try database.detailItem(item)?.source == Source.github.id else { throw Rejection(status: 404, message: "找不到这个项目，可能已被删除") }
        try needsIntroModel()
        try database.intros.add(item, .asked)
        changes.record([item], content: false)
    }

    /// 还没有介绍的都排上
    func fillIntros() throws {
        try needsIntroModel()
        let missing = try introless()
        try database.together { for item in missing { try database.intros.add(item, .fill) } }
        changes.record(missing, content: false)
    }

    func stopFillingIntros() throws { try database.intros.stopFilling() }
    func retryIntros() throws { changes.record(try database.intros.retry(), content: false) }

    func needsIntroModel() throws {
        guard try writesIntros() else { throw Rejection(status: 428, message: "未选择模型，请在设置的「AI 功能」中为「GitHub 项目介绍」选择") }
    }

    func introState() throws -> ProjectIntroAPI.State {
        let counts = try database.intros.counts()
        return .init(missing: try introless().count, waiting: counts.waiting, filling: counts.filling, failed: counts.failed, stopped: try introsStopped())
    }

    /// 点开的这一个写到哪了；有介绍、没在重新写的是 nil。整队停住时排着的也写停住的原因
    func introState(of item: Int64, written: Bool) throws -> SavedArticle.Project.IntroState? {
        guard let problem = try database.intros.state(of: item) else {
            return written ? nil : .init(phase: try writesIntros() ? .idle : .unset)
        }
        let why = try problem.isEmpty ? introsStopped() : problem
        return why.map { .init(phase: .failed, problem: $0) } ?? .init(phase: .waiting)
    }

    /// 还没有介绍、也没排上的
    private func introless() throws -> [Int64] {
        try database.intros.others().filter { one in
            !FileManager.default.fileExists(atPath: root.appending(path: one.folder).appending(path: GitHubIntro.file).path)
        }.map(\.item)
    }

    // MARK: - 写一个

    struct IntroWork: Sendable {
        let job: IntroRecords.Job
        let material: IntroPrompt.Material
    }

    /// 到时候了的下一个；原始数据不在了、没有简介也没有说明书的记成没写成，接着看下一个
    func nextIntro(besides skipped: [Int64] = []) throws -> IntroWork? {
        while let job = try database.intros.next(at: now(), besides: skipped) {
            do {
                if let material = try introMaterial(job.item, filing: true) { return IntroWork(job: job, material: material) }
                try missIntro(job, "项目没有简介和说明书，无法生成", again: nil)
            } catch {
                AgentLog.write("项目介绍：第 \(job.item) 条的内容读不出来：\(error)")
                try missIntro(job, "读不出这个项目的内容", again: nil)
            }
        }
        return nil
    }

    /// 还有多久该再看一眼；没有在等的是 nil
    func introWait() throws -> TimeInterval? {
        if let again = try database.intros.nextAt() { return max(0, again.timeIntervalSince(now())) }
        return nil
    }

    /// filing：还尚未归类的连放哪一起问
    func introMaterial(_ item: Int64, filing: Bool) throws -> IntroPrompt.Material? {
        guard let folder = try database.folder(of: item),
              let raw = try existingRawData(in: root.appending(path: folder, directoryHint: .isDirectory)) else {
            throw Rejection(status: 404, message: "原始数据不在了")
        }
        let project = try GitHubProject(raw["raw"])
        let readme = try GitHubReadme(project.readme, of: project.link) { $0 }.lines.joined(separator: "\n")
        guard !project.description.isEmpty || !readme.isEmpty else { return nil }
        return .init(name: project.link.fullName, description: project.description, topics: project.topics, language: project.language,
                     license: project.license, website: project.website, readme: readme, categories: filing ? try introCategories(item) : [],
                     tags: try usageTags().map { .init(name: $0.name, note: $0.note) })
    }

    /// 还尚未归类的才问放哪；用户从里面移出去过的不给它挑
    private func introCategories(_ item: Int64) throws -> [IntroPrompt.Category] {
        guard try database.categories.filing.open(item) else { return [] }
        let refused = try database.categories.filing.refused(item)
        let all = try database.categories.all().filter { $0.source == Source.github.id }
        let names = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0.name) })
        return all.filter { !refused.contains($0.id) }.map { one in
            .init(id: one.id, path: (one.parent.flatMap { names[$0] }.map { $0 + " / " } ?? "") + one.name, note: one.note)
        }
    }

    /// 写好了：存上、放进分类、划掉。写的那会儿这一条没了的什么都不动。
    /// 已经有一份的不换：用户叫重写的存成草稿等他看，别的（写的那会儿从 HiGitHub 导进来了）留着原来那份
    func keepIntro(_ said: IntroAnswer, for job: IntroRecords.Job, by model: String) throws {
        var answer = said
        // 写的那会儿从表里改了名、删掉了的标签不用
        let table = Set(try usageTags().map(\.name))
        answer.intro.tags.removeAll { !table.contains($0) }
        if let current = try projectIntro(item: job.item), !current.onlyMine {
            if job.rank == IntroRecords.Rank.asked.rawValue { try keepDraft(answer.intro, item: job.item) }
        } else if try saveIntro(answer.intro, item: job.item), let category = answer.category {
            try database.categories.filing.put(job.item, in: category, by: model, at: now())
            changes.record([job.item], content: false)
        }
        try noteProposals(answer.suggested, category: answer.newCategory, item: job.item)
        try database.intros.remove(job.item)
    }

    func missIntro(_ job: IntroRecords.Job, _ why: String, again: Date?) throws {
        try database.intros.fail(job, why, again: again)
        if again == nil { changes.record([job.item], content: false) }
    }
}
