import Foundation
import Shared
import Testing
@testable import Agent

// 设置「统计」的「媒体」（统计页第 02 张）：照下载记录数各种媒体几个（StatsTests 编的那个资料库上再记几个文件、头像），
// 和「已用空间」里媒体各占多少（照文件放在哪认）。
@Suite struct StatsMediaTests {
    @Test("图片、动图、视频、头像各下好几个、还没下几个（只记了地址的和排着下的）、没下成几个；废纸篓里那条的不算；本月下载的视频从 1 号零点数")
    func counts() async throws {
        let library = try StatsTests.library()
        let database = try Self.database(await library.root)
        let files: [(item: Int64, name: String, kind: String, state: String, updated: String)] = [
            (1, "1.webp", "image", "done", "2026-12-02 09:00:00"),
            (1, "2.webp", "image", "remote", "2026-12-02 09:00:00"),
            (1, "3.mp4", "clip", "done", "2026-12-02 09:00:00"),
            (1, "4.mp4", "video", "done", "2026-12-01 00:00:00"),       // 本月第一刻存好的
            (1, "5.mp4", "video", "failed", "2026-12-02 09:00:00"),
            (4, "1.mp4", "video", "done", "2026-11-30 23:59:59"),       // 上个月最后一秒存好的：不算本月
            (4, "2.webp", "image", "pending", "2026-11-30 00:00:00"),
            (4, "3.webp", "image", "slow", "2026-11-30 00:00:00"),
            (4, "4.webp", "image", "failed", "2026-11-30 00:00:00"),
            (3, "1.webp", "image", "remote", "2026-12-01 00:00:00"),    // 公众号的图只记了地址
            (3, "2.webp", "image", "remote", "2026-12-01 00:00:00"),
            (8, "1.webp", "image", "done", "2026-12-02 08:00:00"),      // 废纸篓里那条的：都不算
            (8, "2.mp4", "video", "done", "2026-12-02 08:00:00"),
        ]
        for file in files {
            try database.execute("""
                INSERT INTO files (item_id, name, url, kind, listed, state, updated_at) VALUES (?, ?, ?, ?, 1, ?, ?)
                """, [.integer(file.item), .text(file.name), .text("https://example.invalid/\(file.item)/\(file.name)"), .text(file.kind),
                      .text(file.state), .text(CoreDatabase.timestamp(StatsTests.at(file.updated)))])
        }
        for (author, state) in [("alice", "done"), ("bob", "remote"), ("carol", "pending"), ("wx1", "failed")] {
            try database.execute("INSERT INTO avatars (source, author_id, url, state, updated_at) VALUES ('x', ?, 'https://example.invalid/a', ?, ?)",
                                 [.text(author), .text(state), .text(CoreDatabase.timestamp(StatsTests.at("2026-12-01 00:00:00")))])
        }
        let media = try await library.stats().media
        #expect(media.kinds == [
            StatsAPI.MediaCounts(name: "image", stored: 1, remote: 5, failed: 1),
            StatsAPI.MediaCounts(name: "clip", stored: 1, remote: 0, failed: 0),
            StatsAPI.MediaCounts(name: "video", stored: 2, remote: 0, failed: 1),
            StatsAPI.MediaCounts(name: "avatar", stored: 1, remote: 2, failed: 1),
        ])
        #expect(media.videosThisMonth == 1)
    }

    @Test("一个媒体都没有：四种都列、都是 0（防：少一行，或者表里的顺序跟着数据库变）") func empty() async throws {
        let library = try Library(root: try StatsTests.root(), now: { StatsTests.at("2026-12-02 10:00:00") }, timeZone: StatsTests.zone)
        let media = try await library.stats().media
        #expect(media.kinds.map(\.name) == SettingsAPI.storageMedia)
        #expect(media.kinds.allSatisfy { $0.stored == 0 && $0.remote == 0 && $0.failed == 0 } && media.videosThisMonth == 0)
    }

    @Test("已用空间里媒体各占多少：图片/ 里的图片和动图分开、视频/ 里的视频、.头像/ 里的头像，和 du 数的一样；内容.md 这些只算进收藏、不算媒体")
    func storage() async throws {
        let root = try StatsTests.root()
        let library = try Library(root: root, now: { StatsTests.at("2026-12-02 10:00:00") }, timeZone: StatsTests.zone)
        let items = root.appending(path: Library.Area.items.rawValue)
        let one = items.appending(path: "X/2026-12/编的一条"), two = items.appending(path: "X/2026-11/编的另一条")
        let files: [(URL, Int)] = [
            (one.appending(path: "图片/1.webp"), 30_000), (two.appending(path: "图片/1.webp"), 12_000),
            (one.appending(path: "图片/2.mp4"), 50_000), (one.appending(path: "视频/1.mp4"), 200_000),
            (items.appending(path: "X/.头像/alice.webp"), 5_000), (one.appending(path: "内容.md"), 8_000),
        ]
        for (file, size) in files {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(count: size).write(to: file)
        }
        let du = { (urls: [URL]) in try urls.reduce(Int64(0)) { $0 + (try SettingsRoutesTests().du($1)) } }
        let storage = await library.storage()
        #expect(storage.media.map(\.name) == SettingsAPI.storageMedia)
        let media = Dictionary(uniqueKeysWithValues: storage.media.map { ($0.name, $0.bytes) })
        #expect(media["image"] == (try du([files[0].0, files[1].0])))
        #expect(media["clip"] == (try du([files[2].0])))
        #expect(media["video"] == (try du([files[3].0])))
        #expect(media["avatar"] == (try du([files[4].0])))
        #expect(storage.parts.first { $0.name == "items" }?.bytes == (try du([items])))
    }

    @Test("记着的已用空间连媒体一起记，后台重开还在；升级前记的没有媒体，读出来媒体是空的、别的照旧（防：重开后统计页的占用空间一直写「—」，或读不懂旧的、连已用空间也没了）")
    func saved() async throws {
        let root = try StatsTests.root()
        let open = { try Library(root: root, now: { StatsTests.at("2026-12-02 10:00:00") }, timeZone: StatsTests.zone) }
        let media = SettingsAPI.storageMedia.enumerated().map { SettingsAPI.Storage.Part(name: $1, bytes: Int64($0 + 1) * 1000) }
        let parts = [SettingsAPI.Storage.Part(name: "items", bytes: 9000)]
        try await open().saveStorage(SettingsAPI.Storage(parts: parts, media: media, measuredAt: StatsTests.at("2026-12-02 09:00:00")))
        let again = try open()
        #expect(await again.savedStorage()?.media == media)
        // 升级前记的：同一条记录去掉 media
        let database = try Self.database(root), key = SQLite.Value.text("storage_measured")
        let text = try #require(try database.rows("SELECT value FROM settings WHERE key = ?", [key]).first?[0].text)
        var fields = try #require(try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
        #expect(fields["media"] != nil)
        fields["media"] = nil
        let older = String(decoding: try JSONSerialization.data(withJSONObject: fields), as: UTF8.self)
        try database.execute("UPDATE settings SET value = ? WHERE key = ?", [.text(older), key])
        let old = await (try open()).savedStorage()
        #expect(old?.media == [] && old?.parts == parts && old?.measuredAt == StatsTests.at("2026-12-02 09:00:00"))
    }

    static func database(_ root: URL) throws -> SQLite {
        try SQLite(path: root.appending(path: Library.Area.database.rawValue).appending(path: CoreDatabase.fileName).path)
    }
}
