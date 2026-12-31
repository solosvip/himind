import Foundation
import Shared

// 设置「统计」的「AI 处理」（StatsAPI.AI，统计页第 03 张），都不算废纸篓里的：转文字的队伍、翻过的照核心库数（ProcessingTallies）；
// 转好的视频文字、校对稿、视频文字的译文要读有视频的那几条的隐藏文件（TranscriptTallies，记着上回读的）；
// 语义搜索开着时照语义索引里算过的数，还差几条是没在废纸篓里的总条数减去建好的。
extension Library {
    /// kept：没在废纸篓里的一共几条（还差几条照它算）
    func aiStats(kept: Int) throws -> StatsAPI.AI {
        let queue = try database.processing.transcriptions()
        let files = transcriptTallies.count(root: root, videos: try database.processing.videoFolders())
        var semantic: StatsAPI.Semantic?
        let source = try vectorSource()
        if source != .none {
            let indexed = try semanticIndex.indexed(except: try database.processing.trashed())
            // 送给接口的，标了「不给 AI 看」的不算，不是还差的
            let secret = source == .local ? 0 : try database.semanticCandidateCount() - database.semanticCandidateCount(open: true)
            semantic = StatsAPI.Semantic(indexed: indexed, remaining: max(0, kept - secret - indexed))
        }
        return StatsAPI.AI(transcribed: files.transcribed, seconds: Int(files.seconds.rounded()), waiting: queue.waiting, failed: queue.failed,
                           proofread: files.proofread, translated: try database.processing.translated(also: files.translated), semantic: semantic)
    }
}
