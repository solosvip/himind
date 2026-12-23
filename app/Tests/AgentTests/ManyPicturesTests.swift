import Foundation
import Testing
@testable import Agent

/// 一条推文 4 张以上的图（界面整理第 02 张）：列表里左右滑着看全，后台不能只给前 4 张。
@Suite struct ManyPicturesTests {
    @Test("一条带 13 张图的：列表里 13 张都给，先后照原文")
    func all() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [FakeTweets.tweet("100", media: .photos(13))]))
        await agent.downloaded()
        let media = try #require(try await agent.get("/v1/items?source=x&limit=10").body["items"].array?.first?["media"].array)
        #expect(media.count == 13, "防：第 5 张起没给窗口，滑到第 4 张就到底了")
        let names = try agent.rows("SELECT name FROM preview_media ORDER BY position").compactMap(\.first?.text)
        #expect(names == (1...13).map { "\($0).webp" }, "防：先后乱了，滑着看和原文对不上")
        #expect(try agent.rows("SELECT COUNT(*) FROM files WHERE listed = 1") == [[.integer(13)]], "防：后面几张没做小图，滑过去是空的")
    }

    @Test("以前只记了 4 张的：开后台补齐；补过一回以后不再过")
    func old() async throws {
        let agent = try await TestAgent.start()
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [FakeTweets.tweet("100", media: .photos(7))]))
        await agent.downloaded()
        let library = agent.library
        agent.stop(keepLibrary: true)
        let path = library.appending(path: "数据库/核心库.sqlite").path
        let forget = "DELETE FROM preview_media WHERE position >= 4"
        try SQLite(path: path).script("\(forget); DELETE FROM settings WHERE key = '\(Library.fourPicturesKey)';")

        let second = try await TestAgent.start(library: library)
        #expect(try second.rows("SELECT COUNT(*) FROM preview_media") == [[.integer(7)]], "防：老收藏滑到第 4 张就到底了")
        second.stop(keepLibrary: true)

        try SQLite(path: path).script("\(forget);")
        let third = try await TestAgent.start(library: library)
        defer { third.stop() }
        #expect(try third.rows("SELECT COUNT(*) FROM preview_media") == [[.integer(4)]], "防：每回开后台都重算一遍")
    }
}
