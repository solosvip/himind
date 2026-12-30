import Foundation
import Shared

// 存进来的外文后台自己翻好（待定第 274 张、提示词第 19 张），资料库这边的几步；问模型在 AutoTranslator：
// - 记下谁有外文没翻（TranslateJobs）：新存的、重新抓取又多出来的排上。关着、没选模型时存的和以前存的只记着，设置里写有几条，用户点了才补（要花钱）。
// - 一条收藏先翻正文那一回，再照评论区的先后一组组翻评论。怎么切、存到哪、详情怎么换上中文，和点「翻译」同一条路（Library+Translate）。
// - 用户定的上限（2026-12-30）：评论合起来超过 commentLetters 个字母，后面的不翻；GitHub 的说明书超过 readmeLetters 个字母的不翻，以前存的 GitHub 项目不补。
extension Library {
    static let commentLetters = 20_000, readmeLetters = 40_000
    /// 评论一组最多几条
    private static let group = 40

    private static let offKey = "translates_new_off", sinceKey = "translates_since", scannedKey = "translates_scanned", stoppedKey = "translates_stopped"

    /// 每回打开资料库都叫，头一回记下从哪一刻起存的才自己翻
    static func beginTranslatingNew(_ database: CoreDatabase, at time: Date) throws {
        guard try database.setting(sinceKey) == nil else { return }
        try database.setSetting(sinceKey, CoreDatabase.timestamp(time))
    }

    /// 开着、选了翻译用的模型
    func translatesNew() throws -> Bool { try database.setting(Self.offKey) != "1" && hasTranslateModel() }
    private func hasTranslateModel() throws -> Bool { try storedAIModels().uses[AIModelAPI.Feature.translate.rawValue] != nil }

    /// 整队停住了是为什么
    func translatingStopped() throws -> String? { try database.setting(Self.stoppedKey).flatMap { $0.isEmpty ? nil : $0 } }
    func setTranslatingStopped(_ why: String?) throws { try database.setSetting(Self.stoppedKey, why ?? "") }

    // MARK: - 排上

    /// 刚收下的、重新抓取过的收藏。排不上只记日志，不挡着存收藏
    func queueTranslation(_ item: Int64) {
        do {
            let target = TranslateJobs.Target.item(item), jobs = database.translateJobs
            // 以前存的没有这一行：本来就没有外文，或者是不补的 GitHub 项目
            guard try jobs.status(of: target) != nil || savedSince(item) else { return }
            if try jobs.note(target, letters: foreignLetters(item), queued: translatesNew(), at: now()) { translateBell.ring() }
        } catch { AgentLog.write("自动翻译：第 \(item) 条没排上：\(error)") }
    }

    private func translatesSince() throws -> Date? { try database.setting(Self.sinceKey).flatMap(CoreDatabase.date(from:)) }
    private func savedSince(_ item: Int64) throws -> Bool {
        guard let since = try translatesSince(), let saved = try database.detailItem(item)?.savedAt else { return false }
        return saved >= since
    }

    /// 刚整理出来的提示词：外文的、作者自己没给中文的
    func queuePromptTranslations(_ ids: [Int64]) {
        do {
            var rang = false
            for one in try database.prompts.list(only: ids) {
                let left = Self.foreignLetters(one)
                if try database.translateJobs.note(.prompt(one.id), letters: left, queued: translatesNew(), at: now()) { rang = true }
            }
            if rang { translateBell.ring() }
        } catch { AgentLog.write("自动翻译：刚整理出来的提示词没排上：\(error)") }
    }

    private static func foreignLetters(_ prompt: PromptAPI.Prompt) -> Int { prompt.foreign == true && prompt.chinese == nil ? prompt.text.count : 0 }

    /// 这条收藏还有多少个字母要自动翻；没有外文、都翻过了、不能翻的来源是 0
    private func foreignLetters(_ id: Int64) throws -> Int {
        guard let requests = try autoRequests(id) else { return 0 }
        // 一条评论下面引用的、作者自己的评论会在两回里都有
        var seen: Set<String> = []
        return try requests.flatMap(translationPieces).filter { seen.insert($0.id).inserted }.reduce(0) { $0 + $1.text.count }
    }

    /// 这条收藏自动翻要翻的几回：正文，接着评论一组组的。不能翻的是 nil
    func autoRequests(_ id: Int64) throws -> [TranslateAPI.Request]? {
        let main = TranslateAPI.Request(id: id, part: TranslateAPI.Request.main), whole: [Translator.Piece]
        do {
            let item = try translatable(id)
            whole = try units(item, part: main.part).flatMap(\.pieces)
            if item.source == .github, whole.reduce(0, { $0 + $1.text.count }) > Self.readmeLetters { return nil }
        } catch is Rejection { return nil }
        return try [main] + commentGroups(id).map { .init(id: id, part: TranslateAPI.Request.comments($0)) }
    }

    /// 外文评论照评论区的先后，几条一组；合起来超过上限的，后面的不要
    private func commentGroups(_ id: Int64) throws -> [[String]] {
        func everyone(_ list: [ItemDetail.Comment]) -> [ItemDetail.Post] { list.flatMap { [$0.post] + everyone($0.replies) } }
        var groups: [[String]] = [], whole = 0, size = 0
        for post in everyone(try detail(id)?.comments ?? []) where post.translatable == true || post.quote.contains(where: { $0.translatable == true }) {
            let letters = post.text.count + post.quote.reduce(0) { $0 + $1.text.count }
            whole += letters
            guard whole <= Self.commentLetters else { break }
            if groups.isEmpty || size + letters > Translator.batchChars || groups[groups.count - 1].count >= Self.group {
                groups.append([])
                size = 0
            }
            groups[groups.count - 1].append(post.id)
            size += letters
        }
        return groups
    }

    // MARK: - 以前存的

    /// 以前存的看一遍，有外文没翻的记下（不排，等用户点）；一回看几条，看完一遍以后不再看。回还有没有没看的
    func scanForeign(_ most: Int = 5) throws -> Bool {
        let below = try database.setting(Self.scannedKey).flatMap(Int64.init) ?? .max
        guard below > 0, let since = try translatesSince() else { return false }
        let items = try database.translateJobs.unseen(below: below, before: since, not: Source.github.id, limit: most)
        for item in items {
            do { _ = try database.translateJobs.note(.item(item), letters: foreignLetters(item), queued: false, at: now()) } catch {
                AgentLog.write("自动翻译：第 \(item) 条读不出来，不算：\(error)")
            }
        }
        if items.isEmpty {
            for one in try database.prompts.list() {
                _ = try database.translateJobs.note(.prompt(one.id), letters: Self.foreignLetters(one), queued: false, at: now())
            }
        }
        try database.setSetting(Self.scannedKey, String(items.last ?? 0))
        return !items.isEmpty
    }

    // MARK: - 设置里的几下

    func translatingState() throws -> TranslateAPI.Auto {
        let counts = try database.translateJobs.counts()
        return .init(on: try database.setting(Self.offKey) != "1", items: counts.items, prompts: counts.prompts, letters: counts.letters,
                     waiting: counts.waiting, filling: counts.filling, failed: counts.failed, stopped: try translatingStopped())
    }

    /// 关掉：排着的都放回去，翻好的留着
    func setTranslatesNew(_ on: Bool) throws {
        try database.setSetting(Self.offKey, on ? "" : "1")
        if !on { try database.translateJobs.rest(all: true) }
    }

    func fillTranslations() throws {
        guard try hasTranslateModel() else { throw Rejection(status: TranslateAPI.noModelStatus, message: TranslateAPI.noModel) }
        try database.translateJobs.fill(at: now())
    }

    func stopFillingTranslations() throws { try database.translateJobs.rest(all: false) }
    func retryTranslations() throws { changes.record(try database.translateJobs.retry(), content: false) }

    /// 换了翻译用的模型：没翻成的从头来；不用了，排着的都放回去。停住的由 AutoTranslator 接上（splitBell）
    func translateModelChanged() throws {
        if try hasTranslateModel() { try retryTranslations() } else { try database.translateJobs.rest(all: true) }
    }

    // MARK: - 翻一条

    /// 轮到哪一条收藏了；nil 是这一条翻完了、停下了
    func turnTranslating(to item: Int64?) {
        let moved = [autoTranslating, item].compactMap { $0 }
        autoTranslating = item
        changes.record(moved, content: false)
    }

    /// 到时候了的下一个；关着、没选模型、停住了是 nil。补翻以前的不看开关。skipped 是先跳过的那几行
    func nextTranslation(besides skipped: [Int64]) throws -> TranslateJobs.Job? {
        guard try hasTranslateModel(), try translatingStopped() == nil else { return nil }
        return try database.translateJobs.next(at: now(), besides: skipped)
    }

    /// 这一条还排着
    func translationQueued(_ target: TranslateJobs.Target) throws -> Bool { try database.translateJobs.status(of: target)?.state == .queued }

    /// 还有多久该再看一眼；没有在等的是 nil
    func translationWait() throws -> TimeInterval? {
        guard try hasTranslateModel(), try translatingStopped() == nil, let again = try database.translateJobs.nextAt() else { return nil }
        return max(0, again.timeIntervalSince(now()))
    }

    func finishTranslation(_ job: TranslateJobs.Job) throws {
        var left = 0
        if case .item(let item) = job.target { left = try foreignLetters(item) }
        try database.translateJobs.finish(job, left: left)
        if case .item(let item) = job.target { changes.record([item], content: false) }
    }

    func missTranslation(_ job: TranslateJobs.Job, _ why: String, again: Date?) throws {
        try database.translateJobs.fail(job, why, again: again)
        if again == nil, case .item(let item) = job.target { changes.record([item], content: false) }
    }

    /// 用户自己点了翻译、翻成了：停住的队伍也接上
    func translatedByHand(_ target: TranslateJobs.Target) {
        do {
            if let now = try database.translateJobs.status(of: target), now.state == .idle || now.state == .failed {
                var left = 0
                if case .item(let item) = target { left = try foreignLetters(item) }
                try database.translateJobs.translated(target, left: left, queued: translatesNew())
            }
            if try translatingStopped() != nil { try setTranslatingStopped(nil) }
            translateBell.ring()
        } catch { AgentLog.write("自动翻译：用户翻好的一条没记上：\(error)") }
    }

    /// 详情里写的：排着等、轮到了，还是没翻成
    func autoTranslation(of item: Int64) throws -> ItemDetail.AutoTranslation? {
        guard let now = try database.translateJobs.status(of: .item(item)) else { return nil }
        switch now.state {
        case .idle, .done: return nil
        case .failed: return .init(phase: .failed, problem: now.problem)
        case .queued: return try translatingStopped().map { .init(phase: .failed, problem: $0) } ?? .init(phase: item == autoTranslating ? .running : .waiting)
        }
    }
}
