import Foundation
import Shared
import Testing
@testable import Agent

// 设置「统计」的「AI 处理」（统计页第 03 张）：在 StatsTests 编的那个资料库上记几个视频、写几份视频文字、排几个转文字的，
// 核对转好的、多长、排着的、没转成的、校对稿、翻过的、语义索引都数得对，废纸篓里那条（第 8 条）的都不算。
@Suite struct StatsAITests {
    static let a = "https://video.invalid/a.mp4", b = "https://video.invalid/b.mp4", c = "https://video.invalid/c.mp4"
    static let gone = "https://video.invalid/gone.mp4", trashed = "https://video.invalid/trashed.mp4"

    /// 一段一段：每段 (开始, 结束)
    static func segments(_ ends: [Double]) -> [ItemDetail.TranscriptSegment] {
        ends.map { ItemDetail.TranscriptSegment(start: max(0, $0 - 5), end: $0, text: "说了一句") }
    }

    /// 编好的：第 1 条两个视频（a 转好、有校对稿，b 没听出话、视频文字翻过），第 4 条一个视频 c（翻过），文件里还记着一个已经不在这条里的 gone；
    /// 第 8 条在废纸篓里，视频转好、排着转的、正文翻过都不算。正文翻过的：第 2、4、8 条。
    static func library() async throws -> (Library, SQLite, URL) {
        let library = try StatsTests.library()
        let root = await library.root
        let database = try StatsMediaTests.database(root)
        for (item, url) in [(1, a), (1, b), (4, c), (8, trashed)] {
            try database.execute("INSERT INTO files (item_id, name, url, kind, listed, state, updated_at) VALUES (?, ?, ?, 'video', 1, 'done', ?)",
                                 [.integer(Int64(item)), .text(URL(string: url)!.lastPathComponent), .text(url), .text("2026-12-01T00:00:00.000Z")])
        }
        func write(_ item: Int, _ transcripts: Transcripts) throws {
            let folder = root.appending(path: "收藏/编的/\(item)")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try transcripts.write(to: folder)
        }
        let translated = ItemDetail.Transcript.Translation(segments: ["译文"])
        try write(1, Transcripts(byVideo: [a: segments([30, 65.5]), b: []], tidied: [a: "校对好的"], translations: [b: translated]))
        try write(4, Transcripts(byVideo: [c: segments([120]), gone: segments([999])], translations: [c: translated]))
        try write(8, Transcripts(byVideo: [trashed: segments([500])], tidied: [trashed: "校对好的"]))
        let queue: [(Int, String, String, String)] = [
            (4, "https://video.invalid/q1.mp4", "queued", "speech"), (4, "https://video.invalid/q2.mp4", "running", "speech"),
            (1, "https://video.invalid/f1.mp4", "failed", "speech"),
            (1, a, "failed", "tidy"),                                         // 校对没成：已经转好了，不算没转成
            (8, "https://video.invalid/q3.mp4", "queued", "speech"),          // 废纸篓里的
        ]
        for (item, video, state, step) in queue {
            try database.execute("INSERT INTO transcriptions (item, video, state, step) VALUES (?, ?, ?, ?)",
                                 [.integer(Int64(item)), .text(video), .text(state), .text(step)])
        }
        try database.execute("UPDATE items SET lead_translated = '译好的' WHERE id IN (2, 4, 8)")
        return (library, database, root)
    }

    @Test("转好几个、多长、排着几个、没转成几个、有校对稿几个、翻过几条：这条里已经没有的视频、废纸篓里的、校对没成的都不算；正文和视频文字都翻过的只算一条")
    func counts() async throws {
        let (library, _, _) = try await Self.library()
        let ai = try await library.stats().ai
        // 转好的：a、b、c；多长：65.5 + 0（没听出话）+ 120，四舍五入
        #expect(ai == StatsAPI.AI(transcribed: 3, seconds: 186, waiting: 2, failed: 1, proofread: 1, translated: 3, semantic: nil))
    }

    @Test("语义搜索开着才写建好几条、还差几条：废纸篓里的不算建好；还差的是没在废纸篓里的一共几条减去建好的（防：没开也写「0 条」，或者算上废纸篓）")
    func semantic() async throws {
        let (library, _, root) = try await Self.library()
        #expect(try await library.stats().ai.semantic == nil)
        try await library.setStoredModel(.semantic, Library.StoredModel(on: true))
        let index = try SQLite(path: root.appending(path: "数据库/\(SemanticIndex.folderName)/\(SemanticIndex.fileName)").path)
        try index.execute("INSERT INTO done (item_id) VALUES (1), (2), (8)")
        // 没在废纸篓里的一共 7 条（StatsTests），建好 1、2 两条
        #expect(try await library.stats().ai.semantic == StatsAPI.Semantic(indexed: 2, remaining: 5))
    }

    @Test("视频文字改了、删了，下回数的跟着变（防：记着上回读的，没看文件改没改就照用）")
    func changed() async throws {
        let (library, _, root) = try await Self.library()
        #expect(try await library.stats().ai.transcribed == 3)
        let one = root.appending(path: "收藏/编的/1")
        var transcripts = Transcripts.read(in: one)
        transcripts.tidied[Self.b] = "也校对好了"
        try transcripts.write(to: one)
        var ai = try await library.stats().ai
        #expect(ai.transcribed == 3 && ai.proofread == 2)
        try FileManager.default.removeItem(at: root.appending(path: "收藏/编的/4/\(Transcripts.file)"))
        ai = try await library.stats().ai
        #expect(ai.transcribed == 2 && ai.seconds == 66 && ai.translated == 3, "第 4 条正文还翻过，照样算一条")
    }
}
