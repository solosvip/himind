import CryptoKit
import Foundation
import Shared

// AI 自动放分类在资料库这边的几步（快速决策和技能第 12 张，规格「什么时候问」「怎么记」；问模型、定放不放在 AutoFiler）：
// 什么时候排上、给它看哪些文字、问哪几道、答完放进去。
// - 排上：选好模型以后新存的；它们重新抓取了、补全了、视频转出文字了再问一次。没给「快速决策」选模型、一个分类都没有时不排；
//   已经有分类的、在废纸篓里的不问。
// - 为什么收（第 14 张）和分类一回问完：原因表上每个一道，用户亲手放进分类的也问，用户动过原因的不问；没同意过发原因的（Library+Reasons）一道都不问。
// - 发出去的照选模型时用户同意的那句（web 的 settings/lib/decision.ts 的 agreement）：标题、正文、文字稿、图片中的文字和分类的名字、说明、原因的名字，多一样都不行——
//   作者、来源不发，以前的收藏不发。要多发一样，先改那句、让用户重新同意。评论不算这条的内容，图片、视频画面不发；新存的先把图里的字认完再问（图片文字第 01 张，Library+Pictures）。一个字都没有的先放着，有了再问。
// - 有没有能直接复制的提示词也一起问（提示词第 05 张，PromptSpotting）：已经放好分类、又不填原因的也为它问一回。
// - 内容和上回问的时候一样、几个分类都问过了，不再问（重新抓取常常什么都没变）。
extension Library {
    /// 要问的一条
    struct FilingWork: Sendable {
        struct Question: Sendable, Equatable {
            var category: Int64
            var parent: Int64?
            var text: String
        }
        /// 一个原因一道
        struct Why: Sendable, Equatable {
            var reason: Int64
            var text: String
        }
        let job: FilingRecords.Job
        let material: String
        let questions: [Question]
        var whys: [Why] = []
        /// 问不问有没有提示词
        var spots = false

        /// 一回里要问的，先分类、再原因，最后是有没有提示词；回答照这个先后切（settleFiling）
        var asking: [String] { questions.map(\.text) + whys.map(\.text) + (spots ? [PromptSpotting.question] : []) }

        /// 给它看的文字的指纹
        var fingerprint: String { SHA256.hash(data: Data(material.utf8)).map { String(format: "%02x", $0) }.joined() }
    }

    /// 整队在等、停住了（AutoFiler）：到几点再问。why 是要写给用户看的，一会儿就好的不写
    struct FilingHold: Sendable, Equatable {
        var until: Date
        var why: String?
    }

    /// 判断记录，带着现在问不问原因、问不问有没有提示词
    private func filingRecords() throws -> FilingRecords {
        var filing = database.categories.filing
        filing.places = try automatic(.filing)
        filing.reasons = try storedAIModels().fillsReasons
        filing.prompts = try promptsSince()
        return filing
    }

    /// 设置里给「快速决策」选了模型
    func usesQuickDecide() throws -> Bool { try storedAIModels().uses[AIModelAPI.Feature.quickDecide.rawValue] != nil }

    /// changed 是 false：刚新存的；true：以前存的内容变了（只有选好模型以后存的才再问）。排不上只记日志，不挡着存收藏
    func queueFiling(_ ids: [Int64], changed: Bool = false) {
        do {
            let filing = try filingRecords()
            guard try usesQuickDecide() else { return }
            // 它用的那一套里一个分类都没有、原因也不填、也不用问有没有提示词：没什么可问的
            let sets = Set(try database.categories.all().map(\.source))
            let asked = try filing.reasons ? ids : ids.filter { try filing.places && sets.contains(database.categories.set(of: $0)) || filing.unspotted($0) }
            guard !asked.isEmpty else { return }
            if try (changed ? filing.again(asked, at: now()) : filing.enqueue(asked, at: now())) > 0 { filingBell.ring() }
        } catch {
            AgentLog.write("自动放分类：第 \(ids.map(String.init).joined(separator: "、")) 条没排上：\(error)")
        }
    }

    /// 设置里「快速决策」选的模型变了（换了一个、改了地址和密钥、不用了）：不用了就都不问了，不然以前没问通的从头再试
    func filingModelChanged() {
        do {
            let filing = database.categories.filing
            let using = try usesQuickDecide()
            // 停着的、在等的马上接上；正在尚未归类里找一遍的也是
            filingHold = nil
            findingBell.ring()
            changes.record(using ? try filing.retry(at: now()) : try filing.clear(), content: false)
            // 开着的提示词那一页写着会不会自己认
            changes.recordPrompts([])
            if using { filingBell.ring() }
        } catch {
            AgentLog.write("自动放分类：换模型以后没重新排好：\(error)")
        }
    }

    /// 到时候了的下一条；没字可看的先放着、内容没变的从队伍里拿掉，接着看下一条；原始数据读不出来的记成没问通。besides 这几条先放一边
    func nextFiling(retry delays: [TimeInterval], besides: [Int64] = []) throws -> FilingWork? {
        let filing = try filingRecords()
        while let job = try filing.next(at: now(), besides: besides) {
            do {
                guard let material = try filingMaterial(job.item) else {
                    try filing.park(job.item)
                    continue
                }
                let work = FilingWork(job: job, material: material, questions: try filing.places && filing.open(job.item) ? try filingQuestions(job.item) : [],
                                      whys: filing.reasons ? try filingWhys(job.item) : [], spots: try filing.unspotted(job.item))
                if try work.asking.isEmpty || filing.judged(job.item, material: work.fingerprint, categories: work.questions.map(\.category),
                                                            reasons: work.whys.map(\.reason), prompt: work.spots) {
                    try filing.finish(job.item)
                    continue
                }
                return work
            } catch {
                AgentLog.write("自动放分类：第 \(job.item) 条的内容读不出来：\(error)")
                try failFiling(job, "读不出这条收藏的内容", retry: delays)
            }
        }
        return nil
    }

    /// 它用的那一套里每个分类一道，写了说明的带上说明；用户从里面移出去过的不问
    private func filingQuestions(_ item: Int64) throws -> [FilingWork.Question] {
        let refused = try database.categories.filing.refused(item)
        let set = try database.categories.set(of: item)
        // 选了写 GitHub 项目介绍的模型：写的那一回里一起挑分类（Library+IntroQueue），这里不再问一遍
        if set == Source.github.id, try writesIntros(), try automatic(.intros) { return [] }
        return try filingQuestions { $0.source == set && !refused.contains($0.id) }
    }

    /// 这几个分类各一道（新建分类以后找一遍也问这一道，Library+Finding）
    func filingQuestions(_ asks: (CategoryAPI.Category) -> Bool) throws -> [FilingWork.Question] {
        let all = try database.categories.all()
        let places = Self.filingPlaces(all)
        return all.filter(asks).compactMap { one in
            guard let place = places[one.id] else { return nil }
            let note = place.note.map { "分类说明：" + $0 } ?? ""
            return .init(category: one.id, parent: one.parent, text: "这条收藏的内容适合放进\(place.place)这个分类吗？\(note)")
        }
    }

    /// 每个分类在题目里怎么写：「父」下面的「子」，说明的换行收成空格（会写字的模型看的是一行一道题；找一遍一次问一批也用，FindBatch）
    static func filingPlaces(_ all: [CategoryAPI.Category]) -> [Int64: FindBatch.Place] {
        let names = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0.name) })
        return Dictionary(uniqueKeysWithValues: all.map { one in
            let place = one.parent.flatMap { names[$0] }.map { "「\($0)」下面的「\(one.name)」" } ?? "「\(one.name)」"
            return (one.id, FindBatch.Place(place: place, note: one.note.map { $0.split(whereSeparator: \.isNewline).joined(separator: " ") }))
        })
    }

    /// 每个原因一道；用户动过原因的不问
    private func filingWhys(_ item: Int64) throws -> [FilingWork.Why] {
        guard try !database.reasons.touched(item) else { return [] }
        return try database.reasons.all().map { .init(reason: $0.id, text: "一个人收藏这条内容，原因会是「\($0.name)」吗？") }
    }

    func filingMaterial(_ id: Int64) throws -> String? {
        guard let item = try database.detailItem(id), !item.needsCompletion, let source = self.source(item.source) else { return nil }
        let folder = root.appending(path: item.folder, directoryHint: .isDirectory)
        guard let raw = try existingRawData(in: folder) else { return nil }
        let contents = try source.contents(raw, saved: item.savedAt, timeZone: timeZone, annotations: Annotations.read(in: folder))
        let passages = contents.passages.filter { !$0.comment && $0.media == nil }
        var text = passages.filter { $0.picture == nil }.map(\.text)
        // 图里的字是后来加的一样：没再同意过的不发（Library+Reasons 的 wordsToAgree）
        if try storedAIModels().wordsToAgree == nil, case let words = passages.filter({ $0.picture != nil }).map(\.text), !words.isEmpty {
            text += ["图片中的文字："] + words
        }
        guard !text.isEmpty else { return nil }
        return Self.headAndTail(text.joined(separator: "\n"), most: Self.filingLength)
    }

    /// 一条最多给它看多少字：说什么的多半开头就看得出来，太长了慢、也贵
    private static let filingLength = 4000

    /// 太长的留开头三分之二、结尾三分之一
    static func headAndTail(_ text: String, most: Int) -> String {
        guard text.count > most else { return text }
        let head = most * 2 / 3
        return text.prefix(head) + "\n……\n" + text.suffix(most - head)
    }

    /// 答完了（answers 照 FilingWork.asking 的先后）：记下判断，放进有把握的几个分类、记上有把握的几个原因，有提示词的排进整理那一队；
    /// 问的那会儿用户动过它就不改（FilingRecords.settle）
    func settleFiling(_ work: FilingWork, by model: String, answers: [Double?]) throws {
        let asked = work.questions.count, chances = Array(answers.prefix(asked)), rest = answers.dropFirst(asked)
        let why = Array(rest.prefix(work.whys.count))
        // 问的那会儿「整理提示词」刚好不用了：当没问过，不排
        let prompt = try work.spots && gathersPrompts() ? rest.dropFirst(work.whys.count).first.map(FilingRecords.Spotted.init) : nil
        let found = try database.categories.filing.settle(
            work.job.item, by: model, material: work.fingerprint,
            chances: zip(work.questions, chances).map { .init(id: $0.category, chance: $1) }, into: AutoFiler.chosen(work.questions, chances),
            why: zip(work.whys, why).map { .init(id: $0.reason, chance: $1) }, because: AutoFiler.because(work.whys, why), prompt: prompt, at: now())
        // 放了、没放都告诉窗口：没放的，「可能是」哪几个也变了
        changes.record([work.job.item], content: false)
        guard found else { return }
        changes.recordPrompts([])
        promptBell.ring()
    }

    /// 没问通：过一会儿再试；delays 用完了不再自己试，侧栏底部说一句、能点重试
    func failFiling(_ job: FilingRecords.Job, _ problem: String, retry delays: [TimeInterval]) throws {
        let due = job.attempts < delays.count ? now().addingTimeInterval(delays[job.attempts]) : nil
        try database.categories.filing.fail(job, problem, due: due)
        if due == nil { changes.record([job.item], content: false) }
    }

    /// 不是它的事：这一条让到后面，别的先问
    func yieldFiling(_ job: FilingRecords.Job, for seconds: TimeInterval) throws {
        try database.categories.filing.postpone(job.item, until: now().addingTimeInterval(seconds))
    }

    /// 整队歇着、不歇了：要写给用户看的那句变了才跟窗口说
    func holdFiling(_ hold: FilingHold?, _ item: Int64) {
        let told = filingHold?.why != nil || hold?.why != nil
        filingHold = hold
        if told { changes.record([item], content: false) }
    }

    /// 最早的一条还有多久到时候；没有排着的是 nil
    func filingWait() throws -> TimeInterval? {
        try database.categories.filing.nextDue().map { max(0, $0.timeIntervalSince(now())) }
    }

    /// 一直没问通的那几条，整队停着的写为什么、还剩几条（侧栏底部）
    func stuckFilings() throws -> FilingAPI.Stuck {
        let filing = try filingRecords(), stuck = try filing.places ? filing.stuck() : []
        var shown = FilingAPI.Stuck(items: try database.pages.lookup(stuck.map(\.item)), problem: stuck.first?.problem)
        if let hold = filingHold, let why = hold.why, case let left = try filing.left(), left > 0 {
            (shown.stopped, shown.waiting) = (why, left)
            shown.until = hold.until > now() ? hold.until : nil
        }
        return shown
    }

    /// 「可能是」那颗上的「不是」：这一条以后不再提这个分类，能撤销。已经在里面的不归这里管（移出走 file）
    func refuseFiling(_ refusal: FilingAPI.Refusal) throws -> Undoable<MarkAPI.Marked> {
        guard try database.categories.filing.deny(refusal.id, in: refusal.category, at: now()) else {
            return Undoable(MarkAPI.Marked(changed: []), undo: nil)
        }
        changes.record([refusal.id], content: false)
        return Undoable(MarkAPI.Marked(changed: [refusal.id]), undo: undoLog.record(.denied(category: refusal.category, item: refusal.id)))
    }

    func retryFilings() throws -> FilingAPI.Retried {
        filingHold = nil
        let retried = try database.categories.filing.retry(at: now())
        changes.record(retried, content: false)
        filingBell.ring()
        return FilingAPI.Retried(retried: retried)
    }
}
