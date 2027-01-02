import Foundation
import Shared

// 认图里的字在资料库这一头（图片文字第 01 张）：哪条排上、下一张认哪个、认好了写进这一条。问「这张图写了什么」在 PictureWorker。
// - 新存的排上，把图全认完再归类、找提示词（FilingRecords 里跳过在等的），最多等 pictureHold；到时候还没认完，先照有的字归，认完再判一回。
// - 以前存的不自动认，用户点了才认；重新抓取了的，原来只有链接的、认过的才接着认新的那几张。
// - 图不在这台电脑上的，照原地址临时下一份，认完就删。
extension Library {
    /// 一条收藏里的图，和现在的样子
    private struct Gallery {
        let source: Source
        let folder: URL
        let contents: Contents
        /// 正文里的，照先后
        let body: [ReadablePicture]
        /// 评论里的
        let comments: [ReadablePicture]

        var all: [ReadablePicture] { body + comments }
    }

    private func gallery(_ id: Int64) throws -> Gallery? {
        guard let item = try database.detailItem(id), !item.needsCompletion, let source = source(item.source) else { return nil }
        let folder = root.appending(path: item.folder, directoryHint: .isDirectory)
        guard let raw = try existingRawData(in: folder) else { return nil }
        let contents = try source.adapter.contents(raw, saved: item.savedAt, timeZone: timeZone, annotations: .none), body = source.pictures(contents, raw)
        var seen = Set(body.map(\.url))
        let comments = contents.files.filter { $0.kind == .image && $0.comment && seen.insert($0.url).inserted }
        return Gallery(source: source, folder: folder, contents: contents, body: body,
                       comments: comments.map { .init(path: $0.kind.folder + "/" + $0.name, url: $0.url) })
    }

    // MARK: - 给窗口看的

    func pictures(of id: Int64) throws -> PictureAPI.Pictures {
        guard try database.detailItem(id) != nil else { throw Rejection(status: 404, message: "找不到这条收藏，可能已被删除") }
        guard let found = try gallery(id) else { return .init(id: id, pictures: []) }
        let said = KnowledgeText.seen(in: found.folder), job = try database.pictureJobs.job(id), lookup = try detailLookup(item: id)
        // 用户点的、刚存下自己在认的都写「正在识别」；没认成、过一会儿整条再来的不写，用户等不及可以自己点
        let reading = Set(job.map { $0.progress.asked + ($0.every && $0.holds != nil ? found.body.map(\.url).filter { said[$0] == nil } : []) } ?? [])
        func shown(_ one: ReadablePicture, _ n: Int) -> PictureAPI.Picture {
            let file = lookup.files[one.name]
            var picture = PictureAPI.Picture(file: one.name, n: n, src: found.source == .image ? ListImage.local(item: id).string : file?.src ?? one.url)
            if reading.contains(one.url) {
                picture.state = .reading
            } else if let why = job?.progress.missed[one.url] {
                (picture.state, picture.problem) = (.failed, why)
            } else if let text = said[one.url] { (picture.state, picture.text) = (.done, text) }
            return picture
        }
        let body = found.body.enumerated().map { shown($1, $0 + 1) }
        // 评论里的图平时不列，单独认过的才列
        let comments = found.comments.enumerated().map { shown($1, body.count + $0 + 1) }.filter { $0.state != nil }
        // 原网站已经没有了、又没认过的，没有可认的
        return .init(id: id, pictures: (body + comments).filter { $0.state != nil || lookup.files[$0.file]?.state != .gone })
    }

    /// 用户点的：排到最前面，认过的再认一遍
    func readPictures(_ reading: PictureAPI.Reading) throws -> PictureAPI.Queued {
        guard let found = try gallery(reading.id) else { throw Rejection(status: 404, message: "找不到这条收藏，可能已被删除") }
        let asked = found.all.filter { reading.files.contains($0.name) }.map(\.url)
        guard !asked.isEmpty else { throw Rejection(status: 404, message: "找不到这几张图") }
        if let why = try pictureRefusal(reading.id) { throw Rejection(status: 409, message: why) }
        var job = try database.pictureJobs.job(reading.id) ?? .init(item: reading.id, every: false)
        job.progress.asked += asked.filter { !job.progress.asked.contains($0) }
        for url in asked { job.progress.missed[url] = nil }
        job.due = now()
        try savePictures(job)
        return .init(queued: asked.count)
    }

    /// 现在为什么认不了；能认是 nil
    private func pictureRefusal(_ id: Int64) throws -> String? {
        switch try storedAIModels().uses[AIModelAPI.Feature.readPictures.rawValue] {
        case AIModelAPI.unused: return "请先在设置的「AI 功能」中为「识别图片文字」选择模型"
        case nil, AIModelAPI.macPictures, AIModelAPI.localPictures: return nil
        default: return try database.marks.states([id])[id]?.withheld == true ? "这条收藏标了「不给其他 AI 看」，图片不能发给所选模型识别" : nil
        }
    }

    // MARK: - 排上

    /// 存下、补全了一条：里面有没认过的图就排上。要在排归类以前叫。排不上只记日志，不挡着存收藏
    func queuePictures(_ id: Int64) {
        guard let pictureHold else { return }
        do {
            guard try automatic(.pictures), try pictureRefusal(id) == nil, let found = try gallery(id) else { return }
            let said = KnowledgeText.seen(in: found.folder)
            guard found.body.contains(where: { said[$0.url] == nil }) else { return }
            var job = try database.pictureJobs.job(id) ?? .init(item: id, every: true)
            (job.every, job.holds, job.due) = (true, now().addingTimeInterval(pictureHold), now())
            (job.progress.skipped, job.progress.tries) = ([], 0)
            try savePictures(job)
        } catch { AgentLog.write("认图：第 \(id) 条没排上：\(error)") }
    }

    /// 重新抓取的：原来只有链接的、认过图的、正排着的才接着认；别的是以前存的，等用户点
    func queuePictures(refreshed id: Int64, wasLink: Bool) {
        let known = (try? database.detailItem(id)).flatMap { $0 }.map { KnowledgeText.seen(in: root.appending(path: $0.folder)) } ?? [:]
        if wasLink || !known.isEmpty || (try? database.pictureJobs.job(id)) ?? nil != nil { queuePictures(id) }
    }

    private func savePictures(_ job: PictureJobs.Job) throws {
        try database.pictureJobs.save(job, at: now())
        changes.record([job.item], content: false)
        pictureBell.ring()
    }

    // MARK: - 一张一张认

    struct PictureWork: Sendable {
        enum At: Sendable {
            case file(URL)
            /// 不在这台电脑上，照这个地址下
            case web(String)
        }
        let item: Int64
        let url: String
        let at: At
    }

    /// 下一张；没有到时候的是 nil。look 是还在下的那几张隔多久再看一眼
    func nextPicture(look: TimeInterval) throws -> PictureWork? {
        for var job in try database.pictureJobs.waiting(at: now()) {
            guard let found = try gallery(job.item) else {
                try endPictures(job)
                continue
            }
            if let why = try pictureRefusal(job.item) {
                for url in job.progress.asked { job.progress.missed[url] = why }
                (job.progress.asked, job.every) = ([], false)
                try endPictures(job)
                continue
            }
            let said = KnowledgeText.seen(in: found.folder), aside = Set(job.progress.skipped).union(job.progress.missed.keys)
            let files = try detailLookup(item: job.item).files
            let own = !job.every ? [] : found.body.filter { files[$0.name]?.state != .gone }.map(\.url)
                .filter { said[$0] == nil && !aside.contains($0) && !job.progress.asked.contains($0) }
            let places = Dictionary(found.all.map { ($0.url, $0) }, uniquingKeysWith: { a, _ in a })
            // 点的时候有、重新抓取以后没有了的，不认了
            job.progress.asked.removeAll { places[$0] == nil }
            var downloading = false
            for url in job.progress.asked + own {
                guard let one = places[url] else { continue }
                let local = found.folder.appending(path: one.path), file = files[one.name]
                if FileManager.default.fileExists(atPath: local.path) { return PictureWork(item: job.item, url: url, at: .file(local)) }
                // 自己认的先等下载那一队把它下好，不一张图下两遍；等到头了、用户点的，另外下一份
                if file?.state == .pending, !job.progress.asked.contains(url), let holds = job.holds, holds > now() {
                    downloading = true
                    continue
                }
                return PictureWork(item: job.item, url: url, at: .web(file?.url ?? url))
            }
            guard downloading else {
                try endPictures(job)
                continue
            }
            job.due = now().addingTimeInterval(look)
            try database.pictureJobs.save(job, at: now())
        }
        return nil
    }

    func pictureWait() throws -> TimeInterval? { try database.pictureJobs.nextDue().map { max(0, $0.timeIntervalSince(now())) } }

    /// 认好了一张。认的那会儿收藏没了的不记
    func keepPicture(_ work: PictureWork, _ words: String) throws {
        guard let item = try database.detailItem(work.item), var job = try database.pictureJobs.job(work.item) else { return }
        try keepPictureText(work.url, words, in: root.appending(path: item.folder, directoryHint: .isDirectory))
        job.progress.asked.removeAll { $0 == work.url }
        job.progress.read += 1
        try database.pictureJobs.save(job, at: now())
        changes.record([work.item], content: false)
    }

    /// 没认成：用户点的写上为什么；自己认的先放一边，整条认完一遍再说。rest：不是这一张图的事（模型用不了、太忙），这一趟先停在这里
    func missPicture(_ work: PictureWork, _ why: String, rest: Bool, retry delays: [TimeInterval]) throws {
        guard var job = try database.pictureJobs.job(work.item) else { return }
        if job.progress.asked.contains(work.url) {
            for url in rest ? job.progress.asked : [work.url] { job.progress.missed[url] = why }
            job.progress.asked.removeAll { rest || $0 == work.url }
        } else { job.progress.skipped.append(work.url) }
        try database.pictureJobs.save(job, at: now())
        if rest { try endPictures(job, retry: delays) }
        changes.record([work.item], content: false)
    }

    /// 这一条能认的都认过一遍了：有新认出来的写进 内容.md，搜索、归类照新的来；自己认的里有没成的，过一会儿整条再来
    private func endPictures(_ job: PictureJobs.Job, retry delays: [TimeInterval] = PictureWorker.Pace.retries) throws {
        var job = job
        let read = job.progress.read, held = job.holds != nil
        (job.holds, job.due, job.progress.read) = (nil, nil, 0)
        let again = job.every && (!job.progress.skipped.isEmpty || !job.progress.asked.isEmpty) && job.progress.tries < delays.count
        if again {
            job.due = now().addingTimeInterval(delays[job.progress.tries])
            job.progress.tries += 1
            job.progress.skipped = []
        } else { job.every = false }
        if again || !job.progress.missed.isEmpty { try database.pictureJobs.save(job, at: now()) } else { try database.pictureJobs.remove(job.item) }
        if read > 0 { try picturesRead(job.item) }
        if held { filingBell.ring() }
        changes.record([job.item], content: read > 0)
    }

    /// 认出了新的字：重写 内容.md、要搜的字，排上算向量、再归一回类（整理提示词、拆解那两件活自己认图，认完也叫它）
    func picturesRead(_ id: Int64) throws {
        guard let item = try database.detailItem(id), !item.needsCompletion, let source = source(item.source) else { return }
        let folder = root.appending(path: item.folder, directoryHint: .isDirectory)
        guard let raw = try existingRawData(in: folder) else { return }
        let contents = try write(source, raw, saved: item.savedAt, to: folder, item: id, rule: .init(download: try downloadsMedia(source)))
        try database.annotated(item: id, contents: contents, at: now())
        queueSemantic([id])
        queueFiling([id], changed: true)
    }
}
