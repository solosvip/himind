import Foundation
import Shared

// 一条收藏里转好的视频文字（视频转文字第 01 张）：存在收藏文件夹里隐藏的 .视频文字.json，视频的地址 → 带时间戳的分段。
// 按地址记、不按 视频/ 里的文件名：文件名是照 内容.md 里出现的先后编的号，重新抓取、删评论会挪（下载记录也是按地址对上号再改名）；
// 地址是自动下的那一档的（Contents.File.url，和下载记录同一个）。
// 只记转好的；排着、在转、没转成的记在核心库（TranscribeRecords）。重新抓取、删评论、翻译重写 内容.md 时照它写「视频文字」一节、算进要搜的字，
// 所以转好的不丢。用的时候只认这条里还在的视频（对话里删掉了的那个留着它的文字也不碍事，不写、不搜）。
// 文件跟着收藏文件夹走（改名、挪资料库都一起），不存路径。
// 整理稿（第 05 张）另存一个隐藏文件 .视频文字整理稿.json（视频的地址 → 整理好的文字），.视频文字.json 的样子不变：
// 退回上一版也照样读得出原文（只是不认整理稿）。转第二回时这个视频的整理稿作废（整理的是上一回的原文）。
// 转好、整理好时用的哪个模型（待定第 29 张，详情卡片底下写着）再另存一个隐藏文件 .视频文字模型.json（视频的地址 → 谁转的、谁整理的），
// 前两个文件的样子都不变；以前转好的没记，就不写。转第二回时这个视频记的整个换掉（整理的那个也作废）。
// 译文（待定第 29 张，详情卡片里点「翻译」）也另存一个隐藏文件 .视频文字译文.json（视频的地址 → 时间线每段的译文、整理稿的译文），
// 谁翻的记在 .视频文字模型.json；内容.md 里原文后面多一段「译文」，要搜的字带上译文（照推文翻译的存法）。
// 转第二回时这个视频的译文作废；重新整理以后整理稿的译文作废（时间线的照旧），再点「翻译」只补翻整理稿。
struct Transcripts: Sendable, Equatable {
    static let file = ".视频文字.json"
    static let tidiedFile = ".视频文字整理稿.json"
    static let modelsFile = ".视频文字模型.json"
    static let translationsFile = ".视频文字译文.json"
    static let none = Transcripts()

    var byVideo: [String: [ItemDetail.TranscriptSegment]] = [:]
    var tidied: [String: String] = [:]
    var models: [String: ItemDetail.Transcript.Models] = [:]
    var translations: [String: ItemDetail.Transcript.Translation] = [:]
    /// 正在翻、翻到一半停下的（.译文草稿.json，读详情时填上；不跟着写）
    var drafts: TranslationDrafts = .none

    subscript(video: String) -> [ItemDetail.TranscriptSegment]? { byVideo[video] }

    var isEmpty: Bool { byVideo.isEmpty }

    /// 这个视频的文字是平台字幕（谁转的写着「字幕」）：不另转写，再存一次照新的换；unknown 是没记谁转的算不算（以前存的 YouTube 都是字幕）
    func captioned(_ video: String, unknown: Bool = false) -> Bool {
        byVideo[video] != nil && (models[video]?.transcribed?.contains("字幕") ?? unknown)
    }

    /// 文件夹里存着的；没有这个文件是空的。读不懂（手改坏了）当没转过（整理稿、模型、译文读不懂当没有），不拦着打开、收件
    static func read(in folder: URL) -> Transcripts {
        guard let data = try? Data(contentsOf: folder.appending(path: file)),
              let byVideo = try? JSONDecoder().decode([String: [ItemDetail.TranscriptSegment]].self, from: data) else { return .none }
        func side<T: Decodable>(_ name: String) -> [String: T] {
            let all = (try? Data(contentsOf: folder.appending(path: name))).flatMap { try? JSONDecoder().decode([String: T].self, from: $0) } ?? [:]
            return all.filter { byVideo[$0.key] != nil }
        }
        // 以前把外文当译文存下的（Untranslated）当没翻过，再点「翻译」就重翻
        let saved: [String: ItemDetail.Transcript.Translation] = side(translationsFile)
        let translations = saved.filter { !Untranslated.isForeignSaved($0.value.segments + [$0.value.tidied ?? ""]) }
        return Transcripts(byVideo: byVideo, tidied: side(tidiedFile), models: side(modelsFile), translations: translations)
    }

    /// 整份写回（先写临时文件再换上，写到一半断电也不会只剩半份）；没有整理稿、没记模型、没有译文时不留那几个文件
    func write(to folder: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(byVideo).write(to: folder.appending(path: Self.file), options: .atomic)
        func side<T: Encodable>(_ name: String, _ value: [String: T]) throws {
            let at = folder.appending(path: name)
            if value.isEmpty {
                if FileManager.default.fileExists(atPath: at.path) { try FileManager.default.removeItem(at: at) }
            } else {
                try encoder.encode(value).write(to: at, options: .atomic)
            }
        }
        try side(Self.tidiedFile, tidied)
        try side(Self.modelsFile, models)
        try side(Self.translationsFile, translations)
    }

    /// 这一个视频转好的盖上去，记下谁转的（转第二回以新的为准，上一回的整理稿、译文和记的谁整理的、谁翻的作废）
    func setting(_ video: String, _ segments: [ItemDetail.TranscriptSegment], by model: String) -> Transcripts {
        var next = self
        next.byVideo[video] = segments
        next.tidied[video] = nil
        next.translations[video] = nil
        next.models[video] = .init(transcribed: model)
        return next
    }

    /// 这一个视频的整理稿盖上去，记下谁整理的（整理稿的译文翻的是上一份，作废）
    func settingTidied(_ video: String, _ text: String, by model: String) -> Transcripts {
        var next = self
        next.tidied[video] = text
        next.translations[video]?.tidied = nil
        next.models[video, default: .init()].tidied = model
        return next
    }

    /// 这一个视频的译文盖上去，记下谁翻的
    func settingTranslation(_ video: String, _ translation: ItemDetail.Transcript.Translation, by model: String) -> Transcripts {
        var next = self
        next.translations[video] = translation
        next.models[video, default: .init()].translated = model
        return next
    }

    /// 这个视频存着的都填进 state：原文、整理稿、谁转的谁整理的谁翻的、译文、是不是外文（详情、点「校对」「翻译」回的都照它）
    func filling(_ state: ItemDetail.Transcript, video: String) -> ItemDetail.Transcript {
        var state = state
        let segments = byVideo[video] ?? []
        state.segments = segments
        state.tidied = tidied[video]
        guard byVideo[video] != nil else { return state }
        state.models = models[video]
        state.translation = translations[video]
        state.foreign = TranscriptTranslation.foreign(segments) ? true : nil
        guard !drafts.isEmpty else { return state }
        let pieces = TranscriptTranslation.pieces(segments, tidied: state.tidied, done: state.translation)
        state.draftProgress = drafts.progress(pieces, running: video)
        let known = drafts.filling(pieces)
        if !known.isEmpty {
            let shown = known.merging(pieces.map { ($0.id, $0.text) }) { mine, _ in mine }
            state.draft = TranscriptTranslation.assemble(segments, tidied: state.tidied, done: state.translation, from: shown)
        }
        return state
    }

    /// 内容.md 末尾的「视频文字」一节：videos 是这条里的视频（地址），照出现的顺序；转好了的才写，不止一个视频时标第几个（Transcripts.numbers），
    /// titles 给了名字的写名字（哔哩哔哩的第几集）。
    /// 整理过的整理稿在前，下面一个小标题「原文」再写带时间戳的；翻过的最后一个小标题「译文」：整理稿翻过的写整理稿的译文，不然写带时间戳的译文
    func markdown(videos: [String], titles: [String: String] = [:]) -> [String] {
        let numbers = Self.numbers(videos)
        let done = videos.compactMap { video in byVideo[video].map { (video, numbers[video], $0) } }
        guard !done.isEmpty else { return [] }
        var lines = ["## 视频文字"]
        for (video, number, segments) in done {
            lines += number.map { ["", "### " + (titles[video] ?? "第 \($0) 个视频"), ""] } ?? [""]
            let stamped = segments.map { "[\(Self.stamp($0.start))] \($0.text)" }
            if let tidied = tidied[video] {
                lines += tidied.components(separatedBy: "\n")
                lines += ["", number == nil ? "### 原文" : "#### 原文", ""] + stamped
            } else {
                lines += stamped
            }
            guard let translation = translations[video] else { continue }
            lines += ["", number == nil ? "### 译文" : "#### 译文", ""]
            lines += translation.tidied?.components(separatedBy: "\n") ?? zip(segments, translation.segments).map { "[\(Self.stamp($0.start))] \($1)" }
        }
        return lines
    }

    /// 第几个视频（地址 → 从 1 数）：只有一个视频时不标（空的），详情和 内容.md 都照它
    static func numbers(_ videos: [String]) -> [String: Int] {
        guard videos.count > 1 else { return [:] }
        var numbers: [String: Int] = [:]
        for (index, video) in videos.enumerated() where numbers[video] == nil { numbers[video] = index + 1 }
        return numbers
    }

    /// 要搜的字：这条里还在的视频转出的话（整理稿、译文也算）
    func searchText(videos: [String]) -> [String] {
        videos.flatMap { video in
            let translated = translations[video].map { $0.segments.filter { !$0.isEmpty } + ($0.tidied.map { [$0] } ?? []) } ?? []
            return (byVideo[video]?.map(\.text) ?? []) + (tidied[video].map { [$0] } ?? []) + translated
        }
    }

    /// 按意思搜的正文里每个视频的文字一块：整理过的用整理稿，没整理的用带时间戳的原文连起来（各来源共用，视频转文字第 07 张）
    func passages(videos: [String]) -> [String] {
        videos.compactMap { video in tidied[video] ?? byVideo[video].map { $0.map(\.text).joined(separator: "\n") } }
    }

    /// 时间戳：不到一小时写 01:05，一小时以上写 1:01:05
    static func stamp(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        let (hours, minutes, rest) = (total / 3600, total % 3600 / 60, total % 60)
        return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, rest) : String(format: "%02d:%02d", minutes, rest)
    }
}
