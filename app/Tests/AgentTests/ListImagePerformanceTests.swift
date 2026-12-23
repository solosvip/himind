import Foundation
import Testing
@testable import Agent

@Suite struct ListImagePerformanceTests {
    @Test("真后台同时交出四十张缩略图，每张只传 WebP") func forty() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        for number in 1...40 {
            let id = String(100 + number)
            let tweet = ListFixtures.tweet(id, media: [ListFixtures.photo(images.url("/photo/100x100.jpg"), width: 100, height: 100)])
            _ = try await agent.post("/v1/collect", FakeTweets.collect(root: id, [tweet]))
        }
        await agent.downloaded()
        let items = try #require(try await agent.get("/v1/items?limit=40").body["items"].array)
        let urls = try items.map { item -> URL in
            let value = try #require(item["media"].array?.first?["thumb"].string)
            var parts = try #require(URLComponents(string: value))
            parts.scheme = "http"
            parts.host = "127.0.0.1"
            parts.port = Int(agent.agent.port)
            parts.path = "/v1/files" + parts.path
            return try #require(parts.url)
        }
        let config = URLSessionConfiguration.ephemeral
        config.httpMaximumConnectionsPerHost = 64
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        let start = ContinuousClock.now
        let completed = try await withThrowingTaskGroup(of: Bool.self, returning: Int.self) { group in
            for url in urls {
                group.addTask {
                    let (data, response) = try await session.data(from: url)
                    return (response as? HTTPURLResponse)?.statusCode == 200 && response.mimeType == "image/webp" && data.prefix(4) == Data("RIFF".utf8)
                }
            }
            var count = 0
            for try await correct in group { if correct { count += 1 } }
            return count
        }
        let time = start.duration(to: .now).components
        let milliseconds = Double(time.seconds) * 1000 + Double(time.attoseconds) / 1e15
        print("真后台并发取 40 张缩略图：\(milliseconds) ms")
        #expect(completed == 40)
    }
}
