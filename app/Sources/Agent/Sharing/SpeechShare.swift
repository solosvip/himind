import Foundation
import Shared

// 本地语音识别共享出去（docs/adr/0018，本地模型共享第 04 张）：语音识别一类，模型名照下的那个模型（Qwen3-ASR-1.7B-8bit）。
// 转法和 himind 自己转视频一样（Transcriber）：先照 AudioChunks 切成 10 分钟一段，每段交给本机的语音识别（LocalSpeech，再切 30 秒一小段），
// 没说语言时先听出头一段有人说话的语言、后面照用；每一小段都排进这个模型的队，排在 himind 自己的活后面（ModelService.Who.outside）。
// 一个文件算一件活（ModelService.session，和 himind 自己转一个视频一样）：内存紧、别的程序同时要算向量时，向量等这个文件整个转完，
// 不在每 30 秒一小段之间把语音识别换下去、装上向量模型再换回来（待定第 112 张，2026-12-05 用户定：语音要流畅，向量优先级低）。
struct SpeechShare: SharedTranscriber {
    let setup: SpeechSetup
    let id: String
    var kind: ModelSharingAPI.Kind { .transcription }

    init(setup: SpeechSetup, sources: ModelDownloads) {
        self.setup = setup
        id = sources.modelFolder
    }

    func availability() async -> SharedAvailability {
        guard let model = try? await setup.model() else { return .notDownloaded }
        switch model.state {
        case .ready: return model.on ? .ready : .off
        case .none: return .notDownloaded
        case .downloading, .paused, .failed: return .downloading
        }
    }

    func card() async -> SharedCard {
        let folder = setup.modelFolder
        return SharedCard(version: ModelFingerprint.version(of: folder, revision: SpeechSources.revision), created: ModelFingerprint.created(folder),
                          loaded: await setup.loaded, memory: SpeechSetup.memory)
    }

    /// 没转成时再看一眼：是用户在 himind 里关掉、删掉了（转到一半关掉的，后面几段不转了），照「用不了」说，不当成出错
    func transcribe(_ audio: URL, language: String?) async throws -> SharedTranscript {
        guard let engine = await setup.engine() else { throw SharedUnavailable(availability: await availability()) }
        let folder = Scratch.path("外来转写")
        defer { try? FileManager.default.removeItem(at: folder) }
        do {
            try await engine.updateIfNeeded()
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let chunks: [AudioChunks.Chunk]
            do {
                chunks = try await AudioChunks.split(audio, into: folder, what: "音频文件")
            } catch let failure as AudioChunks.Failure {
                throw SharedBadAudio(reason: failure.description)
            }
            let (segments, heard) = try await engine.session(waiting: { _ in }) { [language] in
                var language = language
                var segments: [ItemDetail.TranscriptSegment] = []
                for chunk in chunks {
                    try Task.checkCancellation()
                    segments += try await engine.transcribe(chunk.file, language: &language, who: .outside).map {
                        ItemDetail.TranscriptSegment(start: $0.start + chunk.offset, end: $0.end + chunk.offset, text: $0.text)
                    }
                }
                return (segments, language)
            }
            return SharedTranscript(segments: segments, language: heard, duration: chunks.reduce(0) { $0 + $1.duration })
        } catch let error where !(error is SharedBadAudio) && !(error is CancellationError) {
            let now = await availability()
            if now != .ready { throw SharedUnavailable(availability: now) }
            throw error
        }
    }
}
