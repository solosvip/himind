import Foundation
import Shared

// 提示词在资料库这一头（提示词第 01 张，docs/adr/0027）：给模型看的原文、排队的账、圈好了存下来。图和视频拷进自己的文件夹在 Library+PromptFiles，
// 一条条去问在 PromptGatherer。发给模型的是这条收藏的正文、图里的字、视频里说的话和作者的名字，图不发。
extension Library {
    private static let stoppedKey = "prompts_stopped"

    /// 设置里给「整理提示词」选了模型
    func gathersPrompts() throws -> Bool { try storedAIModels().gathersPrompts }

    /// 整队停住了是为什么
    func promptsStopped() throws -> String? { try database.setting(Self.stoppedKey).flatMap { $0.isEmpty ? nil : $0 } }
    func setPromptsStopped(_ why: String?) throws {
        guard try promptsStopped() != why else { return }
        try database.setSetting(Self.stoppedKey, why ?? "")
        changes.recordPrompts([])
    }

    /// 换了模型：没成的从头来；不用了就都不整理了。停住的由 PromptGatherer 接上（splitBell）
    func promptModelChanged() throws { promptsMoved(try gathersPrompts() ? database.promptJobs.retry() : database.promptJobs.clear()) }

    private func needPromptModel() throws {
        guard try gathersPrompts() else { throw Rejection(status: 428, message: "未选择模型，请在设置的「AI 功能」中为「整理提示词」选择") }
    }

    /// 没整理成的都从头再来，回哪几条收藏
    func retryPrompts() throws -> [Int64] {
        try needPromptModel()
        let items = try database.promptJobs.retry()
        promptsMoved(items)
        return items
    }

    /// 用户点了整理这一条。back：在收藏上点的，从它里面整理出来、移到废纸篓的也拿回来
    func askPrompts(_ item: Int64, back: Bool = false) throws {
        // GitHub 的项目不整理：一个合集几百条，会把那一页淹掉
        guard let found = try database.detailItem(item), found.source != Source.github.id else {
            throw Rejection(status: 404, message: "找不到这条收藏，可能已被删除")
        }
        guard !found.needsCompletion else { throw Rejection(status: 409, message: "这条收藏目前只有链接，还没有内容") }
        try needPromptModel()
        let restored = back ? try database.prompts.mark(database.prompts.ids(of: [item]), .trashed, false, at: now()).keys.sorted() : []
        try database.promptJobs.add(item, .asked, at: now())
        promptsMoved([item], made: restored)
    }

    /// 这条收藏整理到哪了；没整理过是 nil。整队停住时排着的也写停住的原因
    func promptGathering(of item: Int64) throws -> PromptAPI.Gathering? {
        guard let one = try database.promptJobs.status(of: item) else { return nil }
        switch one.state {
        case .done: return .init(phase: .done, made: one.made, missed: one.missed, none: one.none)
        case .failed: return .init(phase: .failed, problem: one.problem)
        case .queued:
            if let stopped = try promptsStopped() { return .init(phase: .failed, problem: stopped) }
            let downloading = try one.mediaUntil.map { $0 > now() } == true && database.downloads.downloading(item: item)
            // 上一回没成、过一会儿自己再来的：原因后面写明还会再来
            return .init(phase: downloading ? .downloading : .waiting, problem: one.problem.map { $0 + "，稍后自动重试" })
        }
    }

    func waitingPrompts() throws -> [PromptJobs.Job] { try database.promptJobs.waiting(at: now()) }
    /// 还有多久该再看一眼；没有在等的是 nil
    func promptWait() throws -> TimeInterval? { try database.promptJobs.nextAt().map { max(0, $0.timeIntervalSince(now())) } }
    func promptChoices() throws -> [PromptAsk.Category] { try database.prompts.choices() }
    func keepPromptProgress(_ item: Int64, _ progress: PromptRun.Progress) throws { try database.promptJobs.keep(item, progress) }
    /// 这几条收藏走到下一步了：跟开着的窗口说一声。made 是因此多出来、改了、没有了的提示词
    func promptsMoved(_ items: [Int64], made: [Int64] = []) {
        changes.record(items, content: false)
        changes.recordPrompts(made)
    }

    /// 给窗口的那一份；写了 ids 只给那几条提示词
    func promptList(_ ids: [Int64]?) throws -> PromptAPI.Reply {
        let coming = try database.promptJobs.unfinished().compactMap { item in
            try promptGathering(of: item).map { PromptAPI.Coming(item: item, phase: $0.phase, problem: $0.problem) }
        }
        return .init(categories: try database.prompts.categories(), prompts: try database.prompts.list(only: ids), coming: coming,
                     stopped: try promptsStopped(), unset: try gathersPrompts() ? nil : true, manual: try usesQuickDecide() ? nil : true,
                     off: try automatic(.prompts) ? nil : true)
    }

    // MARK: - 给模型看的

    struct PromptSource: Sendable {
        let item: Int64
        let text: PromptText
        /// 给模型看的开头：来源、谁写的
        let head: String
        let origin: PromptRecords.Origin
        let folder: URL
    }

    /// also：另外认出来、没有记下的图里的字（试跑）
    func promptSource(_ id: Int64, also words: [String: String] = [:]) throws -> PromptSource {
        let kept = try original(id), head = KnowledgeHead(kept.contents, title: "", saves: nil)
        // 公众号正文里不写视频在哪，拖进来的图、视频就是那个文件自己
        var unwritten: [PromptText.Unwritten] = kept.contents.files.filter { $0.kind == .video && !$0.live }
            .map { (.video, .init(url: $0.url, path: $0.kind.folder + "/" + $0.name)) }
        if let own = try ownFile(kept) { unwritten.append(own) }
        let text = PromptText(kept.contents, source: kept.source, unwritten: unwritten,
                              transcripts: .read(in: kept.folder), seen: KnowledgeText.seen(in: kept.folder).merging(words) { $1 })
        let lines = [("来源", head.source), ("作者", head.author)].filter { !$0.1.isEmpty }.map { $0.0 + "：" + $0.1 }
        return .init(item: id, text: text, head: lines.joined(separator: "\n"),
                     origin: try database.prompts.origin(of: id, author: kept.contents.preview?.authorName), folder: kept.folder)
    }

    /// 标了「不给其他 AI 看」
    func withheld(_ item: Int64) throws -> Bool { try database.marks.states([item])[item]?.withheld ?? false }

    /// 电脑上拖进来的一张图、一段视频；别的是 nil
    func ownFile(_ kept: Original) throws -> PromptText.Unwritten? {
        guard kept.source == .image || kept.source == .video else { return nil }
        let record = try LocalFileRecord(kept.raw)
        return (kept.source == .image ? .image : .video, .init(url: record.address, path: record.file))
    }

    // MARK: - 一条走到哪了

    /// 要先去下的一个文件
    struct PromptWant: Sendable, Equatable {
        let name: String
        let video: Bool
    }

    enum PromptReady: Sendable {
        /// 还没叫它去下过：这几个不在电脑上（一个都不缺也走这一步）
        case fetch([PromptWant])
        /// 图还在下。视频不等：先整理，下好了再补进来
        case downloading
        case ready(PromptSource)
    }

    func promptReady(_ job: PromptJobs.Job) throws -> PromptReady {
        guard let until = job.mediaUntil else {
            let states = Dictionary(try database.downloads.files(of: job.item).map { ($0.name, $0.state) }, uniquingKeysWith: { a, _ in a })
            var wanted: [PromptWant] = []
            for medium in try promptSource(job.item).text.media {
                for (file, video) in [(medium.file, medium.kind == .video), (medium.cover, false)] {
                    guard let name = file?.path?.split(separator: "/").last.map(String.init), let state = states[name],
                          [.remote, .slow, .failed].contains(state), !wanted.contains(where: { $0.name == name }) else { continue }
                    wanted.append(.init(name: name, video: video))
                }
            }
            return .fetch(wanted)
        }
        if until > now(), try database.downloads.downloading(item: job.item) { return .downloading }
        return .ready(try promptSource(job.item))
    }

    /// 叫这几个去下（和用户点单独下载一样，不看「下载媒体」的开关），图最多等到 until
    func fetchForPrompts(_ item: Int64, _ names: [String], until: Date) throws {
        let queued = try countingBackfill { try names.flatMap { try database.singles.queue(.init(ids: [item], file: $0), slowly: false, at: now()) } }
        if !queued.isEmpty { relinkContents(item: item) }
        try database.promptJobs.awaitMedia(item, until: until)
        promptsMoved([item])
    }

    /// 要认字的图：在这台电脑上、还没认过的
    func picturesToRead(_ source: PromptSource) -> [PromptText.Medium.File] {
        let seen = KnowledgeText.seen(in: source.folder)
        return source.text.media.filter { $0.kind == .image }.compactMap(\.file).filter { file in
            seen[file.url] == nil && file.path.map { FileManager.default.fileExists(atPath: source.folder.appending(path: $0).path) } == true
        }
    }

    // MARK: - 存

    /// 圈好了，连同这一条做完了一次记下。原来就有的（字一样、只多圈少圈几个字）留着编号和星，用户改过的不盖，在废纸篓里的还在里面、不算这回整理出来的；
    /// 没再圈出来的拿掉，用户标过星、改过、移到废纸篓的留着。
    /// 图和视频另外拷（fillPrompts），拷好了再跟窗口说（promptsMoved）。回多出来、改了、没有了的是哪几条
    func keepPrompts(_ done: PromptRun.Progress, from source: PromptSource, by model: String) throws -> [Int64] {
        // 问的那会儿收藏彻底删掉了：不存
        guard try database.detailItem(source.item) != nil else { throw Rejection(status: 404, message: "找不到这条收藏，可能已被删除") }
        let entries = try done.found.enumerated().map { index, one in try entry(one, source, position: index) }
        var left = try database.prompts.rows(of: source.item), known: [Int: PromptRecords.Row] = [:]
        for matches in [{ PromptFinding.key($0) == PromptFinding.key($1) }, PromptFinding.near] as [(String, String) -> Bool] {
            for (index, one) in entries.enumerated() where known[index] == nil {
                if let at = left.firstIndex(where: { matches($0.text, one.finding.text) }) { known[index] = left.remove(at: at) }
            }
        }
        // 这一回的都算同一刻整理出来的：跨了一秒，名单里就排不成原文的先后了
        let gone = left.filter { !$0.mine && !$0.trashed }, binned = known.values.count(where: \.trashed), time = now()
        var replaced: [Int64: [PromptRecords.Medium]] = [:]
        try database.together {
            let ids = try entries.enumerated().map { index, one in
                if let row = known[index] {
                    replaced[row.id] = try database.prompts.update(row, one, by: model)
                    return row.id
                }
                let origin = source.origin.quoting(one.finding.quoted), folder = try newPromptFolder(one.finding.title, origin.published)
                return try database.prompts.add(one, item: source.item, origin: origin, folder: folder, by: model, at: time)
            }
            for (id, steps) in zip(ids, PromptFinding.steps(done.found)) { try database.prompts.setSteps(steps.map { ids[$0] }, of: id) }
            for row in gone { try database.prompts.remove(row.id) }
            try database.prompts.bundle(source.item, author: source.origin.author)
            try database.promptJobs.finish(source.item, made: entries.count - binned, missed: done.missed, none: done.none)
        }
        gone.forEach(removePromptFiles)
        for (id, had) in replaced { dropPromptFiles(had, of: id) }
        let kept = try database.prompts.ids(of: [source.item])
        queuePromptTranslations(kept)
        return kept + gone.map(\.id)
    }

    /// 〔图 1〕的号换成文件，模型名照以前用过的写法
    private func entry(_ finding: PromptFinding, _ source: PromptSource, position: Int) throws -> PromptRecords.Entry {
        var one = finding, media: [PromptRecords.Medium] = []
        if let name = one.model { one.model = try database.prompts.models().first { PromptFinding.key($0) == PromptFinding.key(name) } ?? name }
        func add(_ file: PromptText.Medium.File?, _ role: PromptAPI.Medium.Role) {
            if let file, !media.contains(where: { $0.url == file.url }) { media.append(.init(role: role, url: file.url)) }
        }
        for medium in source.text.media {
            switch medium.kind {
            case .image where one.images.contains(medium.n): add(medium.file, .image)
            case .video where one.videos.contains(medium.n):
                // 不存进资料库的（YouTube）只有封面
                if medium.file?.path != nil { add(medium.file, .video) }
                add(medium.cover, .cover)
            default: break
            }
        }
        for medium in source.text.media where medium.kind == .image && one.inputs.contains(medium.n) { add(medium.file, .reference) }
        return .init(finding: one, media: media, position: position)
    }

    func missPrompts(_ job: PromptJobs.Job, _ why: String, again: Date?, clean: Bool) throws {
        try database.promptJobs.fail(job, why, again: again, clean: clean)
        promptsMoved([job.item])
    }

    /// 两条收藏并成一条以后：字一样的只留一条，不在废纸篓里的优先，再是用户动过的
    func dropSamePrompts(of item: Int64) throws {
        var kept: [PromptRecords.Row] = [], doubled: [PromptRecords.Row] = []
        let rows = try database.prompts.rows(of: item)
        for row in rows.filter({ !$0.trashed }) + rows.filter(\.trashed) {
            guard let at = kept.firstIndex(where: { PromptFinding.key($0.text) == PromptFinding.key(row.text) }) else {
                kept.append(row)
                continue
            }
            if row.mine, !kept[at].mine, row.trashed == kept[at].trashed { (kept[at], doubled) = (row, doubled + [kept[at]]) } else { doubled.append(row) }
        }
        for row in doubled {
            try database.prompts.remove(row.id)
            removePromptFiles(row)
        }
        changes.recordPrompts((kept + doubled).map(\.id))
    }
}

extension PromptRecords.Origin {
    /// 圈在引用的那条里：写那一条是谁发的（「名字（@账号）」），网址还是收藏这一条的
    func quoting(_ who: String?) -> Self {
        guard let who, !who.isEmpty else { return self }
        var origin = self
        if let parts = who.wholeMatch(of: /(.*)（@(\w+)）/) {
            (origin.author, origin.handle) = (String(parts.output.1), String(parts.output.2))
        } else {
            (origin.author, origin.handle) = (who, nil)
        }
        return origin
    }
}
