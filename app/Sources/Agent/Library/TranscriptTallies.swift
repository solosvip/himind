import Foundation

// 设置「统计」的「AI 处理」（统计页第 03 张）：视频文字、校对稿、视频文字的译文都存在各条收藏文件夹的隐藏文件里（Transcripts），核心库里不记，
// 只好一个个读——只读有视频的那几条（ProcessingTallies.videoFolders）。统计页开着时一分钟要一回：记着每个文件夹上回读出来的，
// 三个文件的修改时间都没变就照用，只重读改过的；这回不在名单里的（删了、放进废纸篓了）忘掉。只在资料库这个 actor 里用。
final class TranscriptTallies {
    struct Counts: Equatable {
        /// 转好视频文字的视频几个
        var transcribed = 0
        /// 合起来多少秒（每个视频照最后一段的结束算）
        var seconds = 0.0
        /// 有校对稿的视频几个
        var proofread = 0
        /// 视频文字翻过的文件夹
        var translated: Set<String> = []
    }

    /// 一个文件夹上回读出来的：三个文件的修改时间（没有那个文件是 nil），每个视频多长、有没有校对稿、翻没翻过
    private struct Read {
        let stamp: [Date?]
        let videos: [String: (seconds: Double, proofread: Bool, translated: Bool)]
    }

    private var cache: [String: Read] = [:]
    private static let files = [Transcripts.file, Transcripts.tidiedFile, Transcripts.translationsFile]

    /// videos：文件夹（相对 root）→ 这条里还在的视频地址；文件里记着、这条里已经没有的视频不算（和详情里一样）
    func count(root: URL, videos: [String: Set<String>]) -> Counts {
        var counts = Counts()
        var kept: [String: Read] = [:]
        for (folder, urls) in videos {
            let at = root.appending(path: folder)
            let stamp = Self.files.map { Self.modified(at.appending(path: $0)) }
            guard stamp[0] != nil else { continue }
            let read = cache[folder].flatMap { $0.stamp == stamp ? $0 : nil } ?? Self.read(at, stamp)
            kept[folder] = read
            for (video, one) in read.videos where urls.contains(video) {
                counts.transcribed += 1
                counts.seconds += one.seconds
                if one.proofread { counts.proofread += 1 }
                if one.translated { counts.translated.insert(folder) }
            }
        }
        cache = kept
        return counts
    }

    private static func read(_ folder: URL, _ stamp: [Date?]) -> Read {
        let transcripts = Transcripts.read(in: folder)
        var all = transcripts.byVideo.mapValues { segments in
            (seconds: segments.map(\.end).max() ?? 0, proofread: false, translated: false)
        }
        for video in transcripts.tidied.keys { all[video]?.proofread = true }
        for video in transcripts.translations.keys { all[video]?.translated = true }
        return Read(stamp: stamp, videos: all)
    }

    private static func modified(_ file: URL) -> Date? {
        try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    }
}
