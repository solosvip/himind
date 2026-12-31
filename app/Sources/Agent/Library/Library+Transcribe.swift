import Foundation
import Shared

// 视频转文字（视频转文字第 01 张，规格 .scratch/视频转文字/spec.md）在资料库这边的几样：
// - 设置：用什么转、网上服务的接口地址和模型名记在核心库的设置里（跟着资料库备份走）；密钥不在这里，在钥匙串（Transcribe/SpeechSettings）。
// - 队伍：排着、在转、没转成的记在核心库（TranscribeRecords），转的那件活在 Transcribe/Transcriber。
// - 哪条能转、里面有哪些视频：各来源的适配器照原始数据列出来（SourceAdapter.speechVideos，视频转文字第 07 张：X、抖音、小红书、公众号）。
// - 声音从哪来：存好了的视频用本机那份；没下的从原网站临时拿最小的一档（转完就删）；原网站已经拿不到的说「原视频已不可访问」。
// - 存：转好的写进收藏文件夹的 .视频文字.json，重写 内容.md（末尾「视频文字」一节），要搜的字跟着变，推送「这条变了」。
// - 什么时候转（第 04 张）：选了「下载完视频马上转」，这条自己的视频（第一条、推文串里的，评论里的不自动转：网上的服务按次收费）
//   下好（Library+Downloads 的 store）就排上、按门铃（transcriptionBell），电脑上拖进来的收好了也一样（Library+LocalFiles）；列表多选「更多 → 转写」把几条里的视频（评论里的也算）一起排上。
//   两样都跳过转好了的。
// - 整理（第 05 张）：开着「自动校对」的，转好以后同一行改成排着整理（TranscribeRecords.next）；整理稿存进 .视频文字整理稿.json，
//   重写 内容.md（整理稿在前、原文在后）。以前转好的在详情里点「校对」排上（enqueueTidy）。
// - 翻译（待定第 29 张）：开着「外文的转完翻成中文」的，外文的整理好（关着整理的转好）以后同一行改成排着翻（afterTranscript）；
//   详情卡片里点「翻译」不排队、直接翻（TranslateRoutes），翻好了顺手清掉排着翻、没翻成的那一行。
extension Library {
    private static let transcribeKey = "transcribe"

    struct StoredTranscribe: Codable, Sendable, Equatable {
        var engine: TranscribeAPI.Engine?
        var url = ""
        var model = ""
        /// 什么时候转（第 04 张）；v0.4.124 存的没有这一项，读出来是 nil，当「我自己点了才转」
        var when: TranscribeAPI.When?
        /// 转完用 AI 模型整理（第 05 张）；以前存的没有这一项，当不整理
        var tidy: Bool?
        /// 外文的转完翻成中文（待定第 29 张）；以前存的没有这一项，当不翻
        var translate: Bool?

        /// 设好了没有：选了网上的、填了地址和模型名（地址像不像地址存的时候查过，SpeechSettings.save），或者选了本机模型
        /// （第 03 张；本机模型下好、开着没有不在这里，SpeechSettings 问 SpeechSetup：没下好时下好的视频照样排上，等它下好再转）
        var ready: Bool { engine == .local || (engine == .online && !url.isEmpty && !model.isEmpty) }
    }

    func storedTranscribe() throws -> StoredTranscribe {
        guard let text = try database.setting(Self.transcribeKey) else { return StoredTranscribe() }
        return (try? JSONDecoder().decode(StoredTranscribe.self, from: Data(text.utf8))) ?? StoredTranscribe()
    }

    func setStoredTranscribe(_ stored: StoredTranscribe) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try database.setSetting(Self.transcribeKey, String(decoding: try encoder.encode(stored), as: UTF8.self))
    }

    /// 原网站已经拿不到的视频：没转成时说的原因（下载记录记着拿不到了、X 没给能下的档、临时拿的时候原网站说没有了）
    static let videoGone = "原视频已不可访问"
    static let originalGone = "资料库中的原文件已丢失"

    /// 排进去，回这个视频现在的样子（已经排着、在转的照旧）。窗口说的是 视频/ 里的文件名，排的时候换成视频的地址
    func enqueueTranscription(_ request: TranscribeAPI.Request) throws -> ItemDetail.Transcript {
        if let part = try unfiledBiliPart(item: request.id, file: request.file) { try file(part, item: request.id) }
        let found = try videoToTranscribe(request.id) { $0.name == request.file }
        // 有字幕的（YouTube、哔哩哔哩，Library+Captions）视频文字就是字幕，不另转；没有字幕的照转
        if Self.captioned(found) {
            throw Rejection(status: 409, message: "此视频的文字稿来自平台字幕，无法另行转写")
        }
        let job = TranscribeRecords.Job(item: request.id, video: found.file.url)
        try database.transcriptions.enqueue(job)
        changes.record([request.id])
        return try database.transcriptions.states(of: request.id)[job.video] ?? ItemDetail.Transcript(state: .queued)
    }

    /// 几条一起转（列表多选「更多 → 转写」）：这几条里还没转好的视频都排上（已经排着、在转的照旧），转好了的跳过；
    /// 没有这一条了、这个来源没有视频、只存了链接、原始数据没了的当没有视频
    /// youtube：视频下载工具下好了（没下好的不在这里替用户下：没有字幕的 YouTube 视频当没有视频；YouTube这条线第 08 张）。
    /// 哔哩哔哩的在排之前就问过了（biliSpeechToFetch）
    func enqueueTranscriptions(_ ids: [Int64], youtube: Bool) throws -> TranscribeAPI.Queued {
        var queued = 0, skipped = 0, touched: [Int64] = []
        for id in ids {
            guard let found = try transcribableOrNone(id), !found.source.playsOnline || youtube else { continue }
            // 同一个视频出现几回（引用、转发）只算一个；有字幕的（视频文字是字幕）照转好了的跳过
            var seen = Set<String>()
            // 适配器没列的（Instagram 说没有声音的，Instagram这条线第 07 张）转不了，不排
            let speaking = Set(found.videos.map(\.url))
            for file in Self.videoFiles(found)
            where file.kind == .video && speaking.contains(file.url) && seen.insert(file.url).inserted {
                if try queueUnlessDone(item: id, video: file.url, in: found.folder) { queued += 1 } else { skipped += 1 }
            }
            if !seen.isEmpty { touched.append(id) }
        }
        changes.record(touched)
        return TranscribeAPI.Queued(queued: queued, skipped: skipped)
    }

    /// 一个视频下好了（新存的、补下载的、另下一档的；电脑上拖进来收好了的）：选了马上转、服务设好了、是这条自己的（不是评论里的）、还没转过的排上，按门铃
    func transcribeAfterDownload(item: Int64, video: String) throws {
        let stored = try storedTranscribe()
        guard stored.when == .downloaded, stored.ready, let found = try transcribableOrNone(item) else { return }
        guard found.videos.contains(where: { $0.own && $0.url == video }) else { return }
        guard try queueUnlessDone(item: item, video: video, in: found.folder) else { return }
        changes.record([item])
        transcriptionBell.ring()
    }

    /// 还没转好的排上（已经排着、在转的照旧），回排没排；转好了的不排、回 false
    private func queueUnlessDone(item: Int64, video: String, in folder: URL) throws -> Bool {
        guard Transcripts.read(in: folder)[video] == nil else { return false }
        try database.transcriptions.enqueue(TranscribeRecords.Job(item: item, video: video))
        return true
    }

    /// 下一个要做的：speech 是 false 时不拿转文字的（用什么转还没设好），正歇着的不拿
    func takeTranscription(speech: Bool = true, _ waits: TranscribeWaits = .init()) throws -> TranscribeRecords.Job? {
        try database.transcriptions.take(without: waits.steps(now()).union(speech ? [] : [.speech]), besides: waits.jobs(now()), last: waits.doubted)
    }

    /// 一时不通：放回去排着
    func putBackTranscription(_ job: TranscribeRecords.Job, _ reason: String) throws {
        try database.transcriptions.putBack(job, reason)
        changes.record([job.item])
    }

    /// 记成没成的，到点了自己再来
    func retryTranscription(_ job: TranscribeRecords.Job) throws {
        if try database.transcriptions.again(job) { changes.record([job.item]) }
    }

    func resumeTranscriptions() throws {
        try database.transcriptions.resume()
    }

    func transcriptionProgress(_ job: TranscribeRecords.Job, _ value: Double) throws {
        try database.transcriptions.progress(job, value)
        changes.record([job.item])
    }

    /// 本机模型因为内存不够排着等谁做完（内存统筹）；轮到了是 nil
    func transcriptionWaiting(_ job: TranscribeRecords.Job, _ who: String?) throws {
        try database.transcriptions.waiting(job, who)
        changes.record([job.item])
    }

    func transcriptionUpdating(_ job: TranscribeRecords.Job, _ now: Bool) throws {
        try database.transcriptions.updating(job, now)
        changes.record([job.item])
    }

    func failTranscription(_ job: TranscribeRecords.Job, _ reason: String) throws {
        try database.transcriptions.fail(job, reason)
        changes.record([job.item])
    }

    /// 收藏、视频已经不在了：不再排着
    func dropTranscription(_ job: TranscribeRecords.Job) throws {
        try database.transcriptions.finish(job)
        changes.record([job.item])
    }

    /// 转这个视频要的声音从哪来
    enum SpeechSource: Equatable, Sendable {
        /// 存好在 视频/ 里的那份
        case local(URL)
        /// 没下：原网站最小的一档的地址（只为转文字临时拿一份）
        case remote(String)
        /// 没有字幕的 YouTube 视频：视频页的地址，用视频下载工具临时下声音（YouTubeAudio，YouTube这条线第 08 张）
        case youtube(String)
        /// 没下到本机的哔哩哔哩视频：临时下这一集的声音（BiliVideoFile.sound，哔哩哔哩这条线第 08 张）；seconds 是页面上写的多长
        case bili(BiliPart, seconds: Int?)
    }

    /// 点「转写」的这个视频要临时下声音，是哪一种（speechSource 的 youtube、bili）；有字幕的（不另转）、在本机的、别的来源的是 nil
    func speechToFetch(_ request: TranscribeAPI.Request) throws -> SpeechSource? {
        if let part = try unfiledBiliPart(item: request.id, file: request.file) { return .bili(part, seconds: biliSeconds(item: request.id, part: part)) }
        let found = try videoToTranscribe(request.id) { $0.name == request.file }
        guard !Self.captioned(found), try fetchesSpeech(found.item, found.file, item: request.id) else { return nil }
        return try speechSource(TranscribeRecords.Job(item: request.id, video: found.file.url))
    }

    /// 几条一起转：这几条里还没转过、声音要临时下的哔哩哔哩视频（那几集的地址）；工具没下过的先问用户一句
    func biliSpeechToFetch(_ ids: [Int64]) throws -> [String] {
        try ids.flatMap { id -> [String] in
            guard let found = try transcribableOrNone(id), found.source == .bili else { return [] }
            let have = Transcripts.read(in: found.folder)
            return try Self.videoFiles(found).filter { try $0.kind == .video && have[$0.url] == nil && fetchesSpeech(found, $0, item: id) }.map(\.url)
        }
    }

    /// 转这个视频要临时下声音：YouTube 的都是；哔哩哔哩的看下没下到本机（原视频已经没有了的不下，转的时候说明白）
    private func fetchesSpeech(_ found: Transcribable, _ file: Contents.File, item: Int64) throws -> Bool {
        if found.source.playsOnline { return true }
        guard found.source == .bili, try storedVideo(found, file, item: item) == nil else { return false }
        return try videoRecord(file, item: item)?.state != .gone
    }

    /// 视频文字是平台字幕（以前的 YouTube 视频文字没记谁转的，都是字幕）
    private static func captioned(_ found: VideoToTranscribe) -> Bool {
        Transcripts.read(in: found.item.folder).captioned(found.video.url, unknown: found.item.source.playsOnline)
    }

    /// 这个视频存好在 视频/ 里的那份；没下、文件丢了是 nil
    private func storedVideo(_ found: Transcribable, _ file: Contents.File, item: Int64) throws -> URL? {
        guard try videoRecord(file, item: item)?.state == .done else { return nil }
        let local = found.folder.appending(path: Contents.File.Kind.video.folder, directoryHint: .isDirectory).appending(path: file.name)
        return FileManager.default.fileExists(atPath: local.path) ? local : nil
    }

    private func videoRecord(_ file: Contents.File, item: Int64) throws -> DownloadRecords.ItemFile? {
        try database.downloads.files(of: item).first { $0.name == file.name && $0.kind == .video }
    }

    /// 照视频的地址找它现在叫什么（排着的时候重新抓取、删评论挪了编号也找得到）
    func speechSource(_ job: TranscribeRecords.Job) throws -> SpeechSource {
        let found = try videoToTranscribe(job.item) { $0.url == job.video }
        if found.item.source.playsOnline { return .youtube(found.video.url) }
        if found.item.source.local {
            let original = found.item.folder.appending(path: found.file.name)
            guard FileManager.default.fileExists(atPath: original.path) else { throw Rejection(status: 409, message: Self.originalGone) }
            return .local(original)
        }
        if let local = try storedVideo(found.item, found.file, item: job.item) { return .local(local) }
        if try videoRecord(found.file, item: job.item)?.state == .gone { throw Rejection(status: 410, message: Self.videoGone) }
        if let part = BiliPart(found.video.url) { return .bili(part, seconds: biliSeconds(item: job.item, part: part)) }
        return .remote(found.video.smallest ?? found.video.url)
    }

    /// 转好了：存进 .视频文字.json（按视频的地址，model 是谁转的）、重写 内容.md 和要搜的字；开着整理的改成排着整理，
    /// 关着整理、开着翻译的外文改成排着翻，不然不再排着。转的时候重新保存带来了平台字幕的，留字幕，这一回转的不要
    func saveTranscript(_ job: TranscribeRecords.Job, _ segments: [ItemDetail.TranscriptSegment], by model: String) throws {
        if try Self.captioned(videoToTranscribe(job.item) { $0.url == job.video }) {
            try dropTranscription(job)
            return try queueCaptions(item: job.item)
        }
        try rewriteTranscripts(item: job.item, video: job.video) { $0.setting(job.video, segments, by: model) }
        // 说了话才有新的可看
        if !segments.isEmpty { queueFiling([job.item], changed: true) }
        // 没听出话的不整理
        if try storedTranscribe().tidy == true, !segments.isEmpty { try database.transcriptions.next(job, .tidy) } else { try afterTranscript(job, segments) }
        changes.record([job.item])
    }

    /// 转好（开着整理的整理好）以后：开着「外文的转完翻成中文」、是外文的排着翻，不然不再排着
    private func afterTranscript(_ job: TranscribeRecords.Job, _ segments: [ItemDetail.TranscriptSegment]) throws {
        if try storedTranscribe().translate == true, TranscriptTranslation.foreign(segments) {
            try database.transcriptions.next(job, .translate)
        } else {
            try database.transcriptions.finish(job)
        }
    }

    /// 详情里点「校对」「重试」（第 05 张）：转好了的视频排上整理（已经排着、在做的照旧），回这个视频现在的样子；还没转好 409
    func enqueueTidy(_ request: TranscribeAPI.Request) throws -> ItemDetail.Transcript {
        let found = try videoToTranscribe(request.id) { $0.name == request.file }
        let transcripts = Transcripts.read(in: found.item.folder)
        guard let segments = transcripts[found.file.url] else { throw Rejection(status: 409, message: "此视频尚无文字稿，无法校对") }
        guard !segments.isEmpty else { throw Rejection(status: 409, message: "未识别出说话内容，无法校对") }
        try database.transcriptions.enqueue(TranscribeRecords.Job(item: request.id, video: found.file.url, step: .tidy))
        changes.record([request.id])
        let state = try database.transcriptions.states(of: request.id)[found.file.url] ?? ItemDetail.Transcript(state: .done, progress: 1)
        return transcripts.filling(state, video: found.file.url)
    }

    /// 要整理的原文，和视频在的那条推文（作品、笔记、文章；给模型认人名和专有名词，第 06 张）：视频不在了、还没转好（转好的文字被删了）回 404
    func transcriptToTidy(_ job: TranscribeRecords.Job) throws -> (segments: [ItemDetail.TranscriptSegment], post: TranscriptTidier.Post) {
        let found = try videoToTranscribe(job.item) { $0.url == job.video }
        guard let segments = Transcripts.read(in: found.item.folder)[job.video] else { throw Rejection(status: 404, message: "此视频的文字稿已不存在") }
        return (segments, found.video.post)
    }

    /// 整理好了：存进 .视频文字整理稿.json（model 是谁整理的）、重写 内容.md 和要搜的字；开着翻译的外文改成排着翻（只补翻整理稿），不然不再排着
    func saveTidied(_ job: TranscribeRecords.Job, _ text: String, by model: String) throws {
        var segments: [ItemDetail.TranscriptSegment] = []
        try rewriteTranscripts(item: job.item, video: job.video) {
            segments = $0[job.video] ?? []
            return $0.settingTidied(job.video, text, by: model)
        }
        try afterTranscript(job, segments)
        changes.record([job.item])
    }

    /// 队伍里排着翻的（开着「外文的转完翻成中文」）：还要交给模型的几段，翻过的不再交；视频不在了、文字不在了 404
    func transcriptTranslationPieces(_ job: TranscribeRecords.Job) throws -> [Translator.Piece] {
        try piecesLeft(job.video, transcriptsToTranslate(job))
    }

    /// 翻过的、草稿里有的不再交
    private func piecesLeft(_ video: String, _ transcripts: Transcripts) -> [Translator.Piece] {
        TranscriptTranslation.pieces(transcripts[video] ?? [], tidied: transcripts.tidied[video], done: transcripts.translations[video])
            .filter { transcripts.drafts[$0.text] == nil }
    }

    /// 队伍里排着翻的翻好了：存进 .视频文字译文.json、重写 内容.md 和要搜的字，不再排着。翻的时候文字变了（重转、重新整理过）409，记成没翻成
    func saveTranscriptTranslation(_ job: TranscribeRecords.Job, _ texts: [String: String], by model: String?) throws {
        _ = try commitTranscriptTranslation(item: job.item, video: job.video, texts, by: model) { try transcriptsToTranslate(job) }
        try database.transcriptions.finish(job)
        changes.record([job.item])
    }

    /// 收齐了存进正式的，草稿收掉；回存了没有（本来都翻过了不改）。对不上、少了几段的 409，翻好的留在草稿里
    private func commitTranscriptTranslation(item: Int64, video: String, _ texts: [String: String], by model: String?,
                                             _ read: () throws -> Transcripts) throws -> Bool {
        var used: [String] = []
        defer { endTranslating(item, part: video, saved: used) }
        let transcripts = try read()
        let (segments, tidied, done) = (transcripts[video] ?? [], transcripts.tidied[video], transcripts.translations[video])
        let pieces = TranscriptTranslation.pieces(segments, tidied: tidied, done: done)
        guard !pieces.isEmpty else { return false }
        let known = transcripts.drafts.filling(pieces, known: texts)
        guard let model, let translation = TranscriptTranslation.assemble(segments, tidied: tidied, done: done, from: known) else {
            throw Rejection(status: 409, message: "文字稿在翻译期间已更改，请重新翻译")
        }
        try rewriteTranscripts(item: item, video: video) { $0.settingTranslation(video, translation, by: model) }
        used = pieces.map(\.text)
        return true
    }

    /// 文字稿没翻完就停下了：翻好的留在草稿里，再翻只翻剩下的
    func leaveTranscriptTranslation(item: Int64, video: String) {
        endTranslating(item, part: video)
        changes.record([item], content: false)
    }

    /// 卡片里点「翻译」的是哪个视频（地址）
    func transcriptVideo(_ request: TranscribeAPI.Request) throws -> String { try transcriptToTranslate(request).video }

    private func transcriptsToTranslate(_ job: TranscribeRecords.Job) throws -> Transcripts {
        let found = try videoToTranscribe(job.item) { $0.url == job.video }
        var transcripts = Transcripts.read(in: found.item.folder)
        guard transcripts[job.video] != nil else { throw Rejection(status: 404, message: "此视频的文字稿已不存在") }
        transcripts.drafts = translationDrafts(job.item, in: found.item.folder)
        return transcripts
    }

    /// 详情卡片里点「翻译」（待定第 29 张）：这个视频还要交给模型翻的几段，翻过的不再交（都翻过了是空的）；还没转好、没听出话 409
    func transcriptTranslationPieces(_ request: TranscribeAPI.Request) throws -> [Translator.Piece] {
        let (video, transcripts) = try transcriptToTranslate(request)
        return piecesLeft(video, transcripts)
    }

    /// 翻好了：存进 .视频文字译文.json（model 是谁翻的）、重写 内容.md 和要搜的字，回这个视频现在的样子。
    /// 照这时存着的重新拼一遍：中间重转、重新整理过的对不上，不存半份、回 409；本来都翻过了（texts 是空的）不改
    func saveTranscriptTranslation(_ request: TranscribeAPI.Request, _ texts: [String: String], by model: String?) throws -> ItemDetail.Transcript {
        let video = try transcriptToTranslate(request).video
        let saved = try commitTranscriptTranslation(item: request.id, video: video, texts, by: model) { try transcriptToTranslate(request).transcripts }
        if saved { changes.record([request.id]) }
        // 开着「外文的转完翻成中文」时排着翻、没翻成的：卡片里翻好了，那一行不用了
        try database.transcriptions.finishTranslating(item: request.id, video: video)
        let state = try database.transcriptions.states(of: request.id)[video] ?? ItemDetail.Transcript(state: .done, progress: 1)
        return try transcriptToTranslate(request).transcripts.filling(state, video: video)
    }

    /// 要翻的那个视频（地址）和这条收藏存着的视频文字：还没转好、没听出话 409
    private func transcriptToTranslate(_ request: TranscribeAPI.Request) throws -> (video: String, transcripts: Transcripts) {
        let found = try videoToTranscribe(request.id) { $0.name == request.file }
        var transcripts = Transcripts.read(in: found.item.folder)
        guard let segments = transcripts[found.file.url] else { throw Rejection(status: 409, message: "此视频尚无文字稿，无法翻译") }
        transcripts.drafts = translationDrafts(request.id, in: found.item.folder)
        guard TranscriptTranslation.hasSpeech(segments) else { throw Rejection(status: 409, message: "未识别出说话内容，无法翻译") }
        return (found.file.url, transcripts)
    }

    /// 改这条收藏里这个视频（地址）的文字，照着重写 内容.md 和要搜的字
    private func rewriteTranscripts(item: Int64, video: String, _ change: (Transcripts) -> Transcripts) throws {
        let found = try videoToTranscribe(item) { $0.url == video }
        let folder = found.item.folder
        try change(Transcripts.read(in: folder)).write(to: folder)
        let source = found.item.source
        let contents = try write(source, found.item.raw, saved: found.item.savedAt, to: folder, item: item, rule: .init(download: try downloadsMedia(source)))
        try database.annotated(item: item, contents: contents, at: now())
        queueSemantic([item])
    }

    private struct VideoToTranscribe {
        /// 它在的那条收藏
        let item: Transcribable
        /// 它在 内容.md 里的那一项（现在的文件名、地址）
        let file: Contents.File
        /// 来源的适配器说的这个视频：临时拿哪一档、交给整理的模型看哪段字（视频在引用的推文里就是被引用那条）
        let video: SpeechVideo
    }

    struct Transcribable {
        let source: Source
        let folder: URL
        let savedAt: Date
        let raw: JSONValue
        /// 内容.md 里的各项（现在的文件名、地址），照出现的先后
        let files: [Contents.File]
        /// 来源的适配器列出的能转文字的视频（SourceAdapter.speechVideos）
        let videos: [SpeechVideo]
    }

    /// 几条一起转、下好了马上转用：这条转不了（不在了、只存了链接、这个来源没有视频、原始数据没了）当没有视频、回 nil；核心库出错照样往外报
    func transcribableOrNone(_ id: Int64) throws -> Transcribable? {
        do { return try transcribable(id) } catch is Rejection { return nil }
    }

    /// 核对这条收藏能不能转文字（照 .原始数据.json 现算，和详情、另下一档一样）：收藏不在、只存了链接、这个来源没有视频、原始数据没了，各说清楚
    private func transcribable(_ id: Int64) throws -> Transcribable {
        guard let item = try database.detailItem(id) else { throw Rejection(status: 404, message: "此收藏不存在，可能已被删除") }
        guard !item.needsCompletion else { throw Rejection(status: 409, message: "此收藏仅保存了链接，尚未获取内容，无法转写") }
        // YouTube 不下视频，视频文字也照这一套整理、翻译
        guard let source = source(item.source), source.videos || source.playsOnline || source.local else { throw Rejection(status: 400, message: "此来源暂不支持转写") }
        let folder = root.appending(path: item.folder, directoryHint: .isDirectory)
        guard let raw = try existingRawData(in: folder), let contents = try? source.adapter.contents(raw, saved: item.savedAt, timeZone: timeZone) else {
            throw Rejection(status: 409, message: "此收藏的原始数据已不在文件夹中，无法转写")
        }
        let videos = source.adapter.speechVideos(in: raw)
        return Transcribable(source: source, folder: folder, savedAt: item.savedAt, raw: raw, files: contents.files, videos: videos)
    }

    /// 这条收藏里的视频文件。YouTube 的视频和电脑上的文件不算要下载的文件，照适配器列的视频认：
    /// 窗口说的「文件名」是适配器给的名字（SpeechVideo.name）
    /// 实况图会动的那一段（小红书这条线第 07 张）不算要转的视频
    private static func videoFiles(_ found: Transcribable) -> [Contents.File] {
        guard found.source.playsOnline || found.source.local else { return found.files.filter { !$0.live } }
        return found.videos.map { Contents.File(name: $0.name ?? $0.url, url: $0.url, kind: .video) }
    }

    /// 找到这条收藏里要转的那个视频：这条转不了（transcribable 说的）、没有这个视频，各说清楚
    private func videoToTranscribe(_ id: Int64, where matches: (Contents.File) -> Bool) throws -> VideoToTranscribe {
        let found = try transcribable(id)
        guard let file = Self.videoFiles(found).first(where: { $0.kind == .video && matches($0) }),
              let video = found.videos.first(where: { $0.url == file.url })
        else { throw Rejection(status: 404, message: "此收藏中已没有此视频") }
        return VideoToTranscribe(item: found, file: file, video: video)
    }
}
