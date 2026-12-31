import Foundation
import Shared

// 转文字的那件活（视频转文字第 01 张，规格 .scratch/视频转文字/spec.md）：照核心库里的队伍一次转一个（TranscribeRecords），后台重开接着转。
// 一个视频：声音从哪来（本机存好的那份，或者从原网站临时拿最小的一档）→ 取出声音切成几段（AudioChunks）→ 一段一段交给引擎（SpeechEngine）
// → 时间戳加上这一段的起点 → 存进收藏（Library.saveTranscript）。转到几成照转完的时长算，每转完一段记一下、推送「这条变了」。
// 临时拿的视频和切出来的声音都在临时文件夹里，转完、没转成都删掉，资料库里只留文字。
// 没转成的记下原因（网连不上、服务回错、原视频拿不到、视频没有声音），点「重试」重新排；服务没设好就不开始，排着的等设好了再转。
// 本机模型转一个视频算一件活（SpeechEngine.session）：内存不够两个本地模型一起跑时排着，状态里写在等谁（内存统筹 MemoryGate，本地模型统一管理第 03 张）；
// 点了「转写」、多选转文字时，现在开始要等的，回话里写在等谁（网页弹提示条）。
// 整理（第 05 张）是队伍里同一行的下一步：转好了、开着整理的接着交给「校对」分到的模型（TranscriptTidier），一样一次做一个。
// 没分模型、模型回错的记下原因，原文照留着；用什么转没设好时，排着整理的照样整理（不用语音识别）。
// 翻译（待定第 29 张，开着「外文的转完翻成中文」）是再下一步：外文的整理好（关着整理的转好）接着交给「外文翻译」分到的模型（Translator），
// 和卡片里点「翻译」同一套取段、拼回（Library.transcriptTranslationPieces）；没分模型、模型回错的一样记下原因，原文、整理稿照留着。
// 接口断了、余额不足、去原网站拿声音没连上的，过一会儿自己再来，不用他点「重试」（TranscribeWaits，待定第 300 张）。
actor Transcriber {
    private let library: Library
    private let settings: SpeechSettings
    private let fetcher: MediaFetcher
    private let tidier: TranscriptTidier
    private let translator: Translator
    private let models: AIModelBook
    /// 没有字幕的 YouTube 视频临时下声音（YouTube这条线第 08 张）
    private let youtube: YouTubeAudio
    /// 声音每几秒切一段交出去（检查调短）
    private let chunk: Double
    /// 电脑上放不了的视频格式借 ffmpeg 取声音（这台 Mac 上装了才有）
    private let converter: VideoConverter
    private var job: Task<Void, Never>?
    /// 在转的时候又排进来了（或者设置改了）：转完手上的再看一遍队伍，不会漏掉刚排进来的
    private var again = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private var waits: TranscribeWaits
    /// 刚问过一句不相干的、接口答得了的这一个
    private var proved: TranscribeRecords.Job?
    /// 歇着的到时候了再醒
    private var alarm: Task<Void, Never>?

    init(library: Library, settings: SpeechSettings, fetcher: MediaFetcher, tidier: TranscriptTidier, translator: Translator, models: AIModelBook,
         youtube: YouTubeAudio, chunk: Double = 600, converter: VideoConverter = .live, pace: TranscribeWaits.Pace = .init()) {
        self.library = library
        self.settings = settings
        self.fetcher = fetcher
        self.tidier = tidier
        self.translator = translator
        self.models = models
        self.youtube = youtube
        self.chunk = chunk
        self.converter = converter
        waits = TranscribeWaits(pace)
    }

    /// 后台启动：上回在转的改回排着，接着转
    func resume() async {
        try? await library.resumeTranscriptions()
        kick()
    }

    /// 详情里点了「转写」：排进去、开始转（已经在转别的就排着），回这个视频现在的样子
    func start(_ request: TranscribeAPI.Request) async throws -> ItemDetail.Transcript {
        guard let engine = try await settings.engine() else { throw Rejection(status: TranscribeAPI.noEngineStatus, message: await settings.missing()) }
        // 声音要临时下的（没有字幕的 YouTube 视频、没下到本机的哔哩哔哩视频）：工具没下好、用户还没答应先下，回 412 让网页问一句（YouTube这条线第 08 张）
        switch try await library.speechToFetch(request) {
        case .youtube where request.tools != true:
            guard await youtube.tools.ready else { throw Rejection(status: YouTubeToolsAPI.needStatus, message: YouTubeToolsAPI.need) }
        case .bili(let part, _):
            try await fetcher.bili?.allow([part.address], agreed: request.tools == true, need: YouTubeToolsAPI.needToTranscribeBili)
        default: break
        }
        var state = try await library.enqueueTranscription(request)
        carryOn()
        if state.state == .queued || state.state == .running, state.waitingFor == nil { state.waitingFor = await engine.wouldWait }
        return state
    }

    /// 几条一起转（列表多选「更多 → 转写」，第 04 张）：排上，回排上几个、跳过几个。里面有没下到本机的哔哩哔哩视频、工具又没下过的，
    /// 和单个一样先问一句，tools 是用户答应了
    func startMany(_ ids: [Int64], tools: Bool) async throws -> TranscribeAPI.Queued {
        guard let engine = try await settings.engine() else { throw Rejection(status: TranscribeAPI.noEngineStatus, message: await settings.missing()) }
        try await fetcher.bili?.allow(library.biliSpeechToFetch(ids), agreed: tools, need: YouTubeToolsAPI.needToTranscribeBili)
        var queued = try await library.enqueueTranscriptions(ids, youtube: await youtube.tools.ready)
        carryOn()
        if queued.queued > 0 { queued.waitingFor = await engine.wouldWait }
        return queued
    }

    /// 详情里点「校对」「重试」（第 05 张）：没给「校对」分模型回 428；排上、开始整理，回这个视频现在的样子
    func startTidy(_ request: TranscribeAPI.Request) async throws -> ItemDetail.Transcript {
        guard try await models.asker(for: .tidyTranscript) != nil else { throw Rejection(status: TranscribeAPI.noModelStatus, message: TranscribeAPI.noModel) }
        let state = try await library.enqueueTidy(request)
        carryOn()
        return state
    }

    /// 视频下好了排上了（资料库按了门铃）、歇着的到时候了：接着转（没设好的时候排着的就等着）
    func wake() {
        kick()
    }

    /// 用户改了设置、又点了一个：歇着的马上再试，排着的照现在的设置接着转
    func carryOn() {
        waits.reset()
        kick()
    }

    /// 后台停了：手上那个不转了，下回开后台接着转
    func stop() async {
        alarm?.cancel()
        job?.cancel()
        await job?.value
    }

    /// 等队伍转空（检查用）
    func idle() async {
        guard job != nil else { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    private func kick() {
        alarm?.cancel()
        guard job == nil else {
            again = true
            return
        }
        job = Task { await run() }
    }

    private func run() async {
        repeat {
            again = false
            while !Task.isCancelled {
                for job in waits.due(library.now()) { try? await library.retryTranscription(job) }
                let engine = (try? await settings.engine()) ?? nil
                guard let next = try? await library.takeTranscription(speech: engine != nil, waits) else { break }
                if next.step == .tidy {
                    await tidy(next)
                } else if next.step == .translate {
                    await translate(next)
                } else if let engine {
                    await transcribe(next, with: engine)
                }
            }
        } while again && !Task.isCancelled
        job = nil
        if !Task.isCancelled, let next = waits.next(library.now()) { arm(next.timeIntervalSince(library.now())) }
        for waiter in waiters { waiter.resume() }
        waiters = []
    }

    private func arm(_ seconds: TimeInterval) {
        alarm = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(seconds, 0.05)))
            guard !Task.isCancelled else { return }
            await self?.wake()
        }
    }

    private func tidy(_ job: TranscribeRecords.Job) async {
        await askModel(job, doing: "整理") {
            let (segments, post) = try await library.transcriptToTidy(job)
            guard let asker = try await models.asker(for: .tidyTranscript) else { throw Rejection(status: TranscribeAPI.noModelStatus, message: TranscribeAPI.noModel) }
            try await tryFirst(job, asker)
            switch await tidier.tidy(segments, post: post, with: asker) {
            case .success(let text): try await library.saveTidied(job, text, by: asker.name)
            case .failure(let failure): throw failure
            }
        }
    }

    private func translate(_ job: TranscribeRecords.Job) async {
        await askModel(job, doing: "翻译") {
            let pieces = try await library.transcriptTranslationPieces(job)
            let asker = try await models.asker(for: .translate)
            guard !pieces.isEmpty else { return try await library.saveTranscriptTranslation(job, [:], by: asker?.name) }
            guard let asker else { throw Rejection(status: TranslateAPI.noModelStatus, message: TranslateAPI.noModel) }
            try await tryFirst(job, asker)
            switch await translator.translate(pieces, of: job.item, part: job.video, in: library, with: asker) {
            case .success(let texts): try await library.saveTranscriptTranslation(job, texts, by: asker.name)
            case .failure(let failure):
                await library.leaveTranscriptTranslation(item: job.item, video: job.video)
                throw failure
            }
        }
    }

    /// 这一个连着两回接口都不收：先问一句不相干的。接口还是不通，就不把它再送过去；通的，这一回还不行就是它自己的事（proved）
    private func tryFirst(_ job: TranscribeRecords.Job, _ asker: any AIAsker) async throws {
        proved = nil
        guard waits.doubts(job) else { return }
        if let failure = await asker.hello() { throw failure }
        proved = job
    }

    /// 接口没答成：放回去过一会儿再来，还是记成没成
    private func unanswered(_ job: TranscribeRecords.Job, _ failure: AIClient.Failure, _ shown: String) async {
        let now = library.now()
        if let why = failure.waits, failure.reach != .unsure {
            waits.busy(job.step, failure, now)
            try? await library.putBackTranscription(job, why)
        } else if failure.temporary == nil, failure.reach == .everything, waits.refused(job, own: proved == job, now) {
            try? await library.failTranscription(job, shown + "（稍后自动重试）")
        } else {
            try? await library.failTranscription(job, shown)
        }
    }

    /// 整理、翻译：视频或文字不在了（404）不再排着；后台停了下回接着做；别的没成记下原因
    private func askModel(_ job: TranscribeRecords.Job, doing: String, _ work: () async throws -> Void) async {
        do {
            try await work()
            waits.passed(job)
        } catch is CancellationError {
            return
        } catch let rejection as Rejection where rejection.status == 404 {
            try? await library.dropTranscription(job)
        } catch let failure as AIClient.Failure {
            if Task.isCancelled { return }
            AgentLog.write("\(doing)第 \(job.item) 条的 \(job.video) 的文字没成：\(failure.message)")
            await unanswered(job, failure, failure.plain)
        } catch {
            if Task.isCancelled { return }
            let reason = (error as? Rejection)?.message ?? (error as? CustomStringConvertible)?.description ?? error.localizedDescription
            AgentLog.write("\(doing)第 \(job.item) 条的 \(job.video) 的文字没成：\(error)")
            try? await library.failTranscription(job, reason)
        }
    }

    private func transcribe(_ job: TranscribeRecords.Job, with engine: any SpeechEngine) async {
        let scratch = Scratch.path("转写")
        defer { try? FileManager.default.removeItem(at: scratch) }
        do {
            // 本机模型版本单改过：先补装库（取视频、切段之前，补不成不白做），补装时视频下面写「在更新库」（本地模型统一管理第 02 张）；没装成照没转成说
            let updating = await engine.needsUpdate
            if updating { try? await library.transcriptionUpdating(job, true) }
            try await engine.updateIfNeeded()
            if updating { try? await library.transcriptionUpdating(job, false) }
            try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
            let video: URL
            switch try await library.speechSource(job) {
            case .local(let file):
                video = file
            case .remote(let address):
                video = scratch.appending(path: "视频.mp4")
                do {
                    // 公众号的视频要说是哪一条收藏的，去它的文章页现取（视频转文字第 07 张）
                    try await fetcher.fetch(address, kind: .video, quality: 0, to: video, item: job.item)
                } catch let failure as MediaFetcher.Failure where failure.kind == .gone {
                    throw Rejection(status: 410, message: Library.videoGone)
                }
            case .youtube(let page):
                // 工具没下好时先下：这一行写在等「下载视频下载工具」，进度照下到几成写；下好了清掉
                let library = self.library
                video = try await youtube.fetch(page, into: scratch) { done in
                    try? await library.transcriptionWaiting(job, YouTubeToolsAPI.downloading)
                    try? await library.transcriptionProgress(job, done)
                }
                try? await library.transcriptionWaiting(job, nil)
                try? await library.transcriptionProgress(job, 0)
            case .bili(let part, let seconds):
                guard let bili = fetcher.bili else { throw Rejection(status: 502, message: BiliVideoFile.noTool) }
                let library = self.library
                do {
                    video = try await bili.sound(part, seconds: seconds, into: scratch) { done in
                        try? await library.transcriptionWaiting(job, YouTubeToolsAPI.downloading)
                        try? await library.transcriptionProgress(job, done)
                    }
                } catch let failure as MediaFetcher.Failure where failure.kind == .gone {
                    throw Rejection(status: 410, message: Library.videoGone)
                }
                try? await library.transcriptionWaiting(job, nil)
                try? await library.transcriptionProgress(job, 0)
            }
            let chunks = try await converter.chunks(video, every: chunk, into: scratch)
            let library = self.library
            let segments = try await engine.session(waiting: { try? await library.transcriptionWaiting(job, $0) }) {
                let total = chunks.reduce(0) { $0 + $1.duration }
                var segments: [ItemDetail.TranscriptSegment] = []
                var done = 0.0
                var language: String?  // 本机模型在这个视频里听出来的语言，后面几段照用
                for chunk in chunks {
                    try Task.checkCancellation()
                    segments += try await engine.transcribe(chunk.file, language: &language).map {
                        ItemDetail.TranscriptSegment(start: $0.start + chunk.offset, end: $0.end + chunk.offset, text: $0.text)
                    }
                    done += chunk.duration
                    try? await library.transcriptionProgress(job, total > 0 ? done / total : 1)
                }
                return segments
            }
            try await library.saveTranscript(job, segments, by: engine.label)
            waits.passed(job)
        } catch is CancellationError {
            return  // 后台停了：在转的下回开后台接着转
        } catch let rejection as Rejection where rejection.status == 404 {
            try? await library.dropTranscription(job)  // 收藏、视频已经不在了
        } catch {
            let reason = (error as? Rejection)?.message ?? (error as? CustomStringConvertible)?.description ?? error.localizedDescription
            if Task.isCancelled { return }
            AgentLog.write("转文字第 \(job.item) 条的 \(job.video) 没转成：\(error)")
            if let failure = (error as? OnlineSpeech.Failure)?.cause {
                await unanswered(job, failure, reason)
            } else if (error as? MediaFetcher.Failure)?.kind == .retryLater, waits.lost(job, library.now()) {
                try? await library.putBackTranscription(job, reason + "，稍后自动重试")
            } else {
                try? await library.failTranscription(job, reason)
            }
        }
    }
}
