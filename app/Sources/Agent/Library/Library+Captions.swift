import Foundation
import Shared

// 平台自带的视频文字（YouTube 的字幕，YouTube这条线第 03 张；哔哩哔哩的，哔哩哔哩这条线第 08 张）在资料库这边：存、重新抓取时写进 .视频文字.json
// （和转写出来的放在一起），内容.md、两种搜索、整理稿、翻译都照视频转文字那一套走（Library+Transcribe）。
// 字幕没变的不动（整理稿、译文照留）；变了的换掉，整理稿、译文作废重来。有字幕的视频不另转写，照一个视频一个视频认（Transcripts.captioned）：
// 哔哩哔哩同一个来源里有的有、有的没有。
extension Library {
    /// 写 内容.md 之前：这次交来的字幕写进 .视频文字.json（Library.write 里调，内容.md 照着写「视频文字」一节）
    func storeCaptions(_ source: Source, _ rawData: JSONValue, in folder: URL) throws {
        let captions = source.adapter.captions(in: rawData)
        guard !captions.isEmpty else { return }
        let before = Transcripts.read(in: folder)
        var after = before
        for one in captions where before[one.video] != one.segments || before.models[one.video]?.transcribed != one.model {
            // 本机转好的不拿字幕盖掉：可能已经校对过。YouTube 照旧换成字幕（YouTube这条线第 08 张）；什么都没听出来的也换
            let own = before[one.video]?.isEmpty == false && !before.captioned(one.video)
            if own, !source.playsOnline { continue }
            after = after.setting(one.video, one.segments, by: one.model)
        }
        if after != before { try after.write(to: folder) }
    }

    /// 收下、重新抓取以后：带来了字幕的视频，还排着转、没转成的那一行不要了（正在转的转完不存，saveTranscript）；
    /// 开着「自动校对」的，还没整理的字幕排上整理；关着整理、开着「外文的转完翻成中文」的，没翻过的外文排上翻。排了就按门铃
    func queueCaptions(item: Int64) throws {
        guard let saved = try database.detailItem(item) else { return }
        let transcripts = Transcripts.read(in: root.appending(path: saved.folder, directoryHint: .isDirectory))
        guard !transcripts.isEmpty, let found = try transcribableOrNone(item) else { return }
        let stored = try storedTranscribe()
        var queued = false
        for video in found.source.adapter.captions(in: found.raw).map(\.video) {
            guard let segments = transcripts[video], !segments.isEmpty, transcripts.captioned(video, unknown: found.source.playsOnline) else { continue }
            try database.transcriptions.dropWaitingSpeech(item: item, video: video)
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
