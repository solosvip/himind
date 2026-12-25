import Foundation
import Shared
import Testing
@testable import Agent

// 马上下的队伍分两条道（哔哩哔哩这条线第 06 张）：视频和别的各下各的。
// 防：存了一个几百 MB 的视频，后面存的收藏图片全等着它；两个视频说是一起下，其实第二个等着第一个下完才开始。
@Suite struct DownloadLanesTests {
    typealias L = ListFixtures

    @Test("几个视频还在下的时候，后面存的收藏图片照样马上下好；视频一次两个，下完一个接着下第三个")
    func picturesPass() async throws {
        let server = try FakeImageServer.start()
        defer { server.stop() }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let clips = (1...3).map { "/vid/1280x720/\($0).mp4" }
        for (n, clip) in clips.enumerated() {
            server.hold(clip)
            let video = L.video(poster: server.url("/photo/64x36.jpg"), variants: [(server.url(clip), 2_176_000)])
            _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "\(n + 1)00", [L.tweet("\(n + 1)00", media: [video])]))
        }
        try await PhoneInboxTests.waitUntil { clips.filter { server.requests($0) == 1 }.count == Downloads.parallelVideos }
        let photo = "/photo/320x200.jpg"
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "900", [L.tweet("900", media: [L.photo(server.url(photo), width: 320, height: 200)])]))
        try await PhoneInboxTests.waitUntil {
            try agent.rows("SELECT state FROM files WHERE url = '\(server.url(photo))'") == [[.text("done")]]
        }
        let started = clips.filter { server.requests($0) > 0 }
        #expect(started.count == Downloads.parallelVideos, "视频一次最多两个")
        // 先下完一个：第三个马上接上，不等另一个
        server.release(started[0])
        try await PhoneInboxTests.waitUntil { clips.allSatisfy { server.requests($0) == 1 } }
        #expect(server.isHeld(started[1]))
        for clip in clips { server.release(clip) }
        await agent.downloaded()
        #expect(try agent.rows("SELECT COUNT(*) FROM files WHERE kind = 'video' AND state = 'done'") == [[.integer(3)]])
    }
}
