import Foundation
import Shared

// 平台自带的视频文字（YouTube 的字幕，YouTube这条线第 03 张）在资料库这边：存、重新抓取时写进 .视频文字.json（和转写出来的放在一起），
// 内容.md、两种搜索、整理稿、翻译都照视频转文字那一套走（Library+Transcribe）。字幕没变的不动（整理稿、译文照留）；变了的换掉，整理稿、译文作废重来。
// 这种来源不另转写（Source.captions）：没有可下的视频，没字幕的就是没有视频文字。
extension Library {
    /// 写 内容.md 之前：这次交来的字幕写进 .视频文字.json（Library.write 里调，内容.md 照着写「视频文字」一节）
    func storeCaptions(_ source: Source, _ rawData: JSONValue, in folder: URL) throws {
        let captions = source.adapter.captions(in: rawData)
        guard !captions.isEmpty else { return }
        let before = Transcripts.read(in: folder)
        var after = before
        for one in captions where before[one.video] != one.segments || before.models[one.video]?.transcribed != one.model {
            after = after.setting(one.video, one.segments, by: one.model)
        }
        if after != before { try after.write(to: folder) }
    }

    /// 收下、重新抓取以后：开着「自动校对」的，还没整理的字幕排上整理；关着整理、开着「外文的转完翻成中文」的，没翻过的外文排上翻。排了就按门铃
    func queueCaptions(item: Int64, source: Source) throws {
        guard source.captions, let found = try transcribableOrNone(item) else { return }
        let stored = try storedTranscribe()
        let transcripts = Transcripts.read(in: found.folder)
        var queued = false
        for video in source.adapter.captions(in: found.raw).map(\.video) {
            guard let segments = transcripts[video], !segments.isEmpty else { continue }
            let step: TranscribeRecords.Step
            if stored.tidy == true {
                guard transcripts.tidied[video] == nil else { continue }
                step = .tidy
            } else if stored.translate == true, TranscriptTranslation.foreign(segments), transcripts.translations[video] == nil {
                step = .translate
            } else {
                continue
            }
            try database.transcriptions.enqueue(TranscribeRecords.Job(item: item, video: video, step: step))
            queued = true
        }
        guard queued else { return }
        changes.record([item])
        transcriptionBell.ring()
    }
}
