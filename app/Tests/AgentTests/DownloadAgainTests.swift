import Foundation
import Shared
import Testing
@testable import Agent

/// 没连上、那边忙的图片隔一会儿自己再下（待定第 300 张）；后台日志写成文件，密钥打码。
@Suite struct DownloadAgainTests {
    typealias L = ListFixtures

    @Test("那边出错的图片隔一会儿自己再下，不用他点「重试」；一直不行的试满几回就停") func again() async throws {
        let images = try FakeImageServer.start(), agent = try await TestAgent.start()
        defer { agent.stop(); images.stop() }
        await agent.agent.downloads.tune(delays: [0.05, 0.05, 0.05])
        images.failNext("/photo/320x200.jpg", times: 2)
        images.failNext("/photo/300x300.jpg", times: 100)
        let shots = [L.photo(images.url("/photo/320x200.jpg"), width: 320, height: 200), L.photo(images.url("/photo/300x300.jpg"), width: 300, height: 300)]
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [L.tweet("100", media: shots)]))
        try await PhoneInboxTests.waitUntil {
            images.requests("/photo/320x200.jpg") == 3 && images.requests("/photo/300x300.jpg") == 4
        }
        await agent.downloaded()
        try await Task.sleep(for: .milliseconds(200))
        #expect(images.requests("/photo/300x300.jpg") == 4, "防：没有头地敲门")
        #expect(try agent.rows("SELECT state FROM files ORDER BY name").map { $0[0].text } == ["done", "failed"])
    }

    @Test("日志：开了才写，一天一份，只留最近七天，一天有上限；换行收成一行，密钥打码") func log() throws {
        let folder = TestTemp.root.appending(path: "himind-log-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let log = LogFile(most: 60), start = Date(timeIntervalSince1970: 1_794_000_000)
        log.add("还没开", at: start)
        #expect(!FileManager.default.fileExists(atPath: folder.path))
        log.open(folder)
        for day in 0..<9 { log.add("第 \(day) 天\n接口返回", at: start.addingTimeInterval(Double(day) * 86_400)) }
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
        #expect(names.count == LogFile.days && names.allSatisfy { $0.hasSuffix(".log") }, "\(names)")
        let last = folder.appending(path: try #require(names.last))
        #expect(try String(contentsOf: last, encoding: .utf8).hasSuffix(" 第 8 天 接口返回\n"))
        for _ in 0..<9 { log.add("又一行", at: start.addingTimeInterval(8 * 86_400)) }
        #expect(try Data(contentsOf: last).count < 100)

        for (raw, bare) in [("用 Bearer abcdef0123456789 问的", "用 Bearer *** 问的"), ("Incorrect API key: sk-proj-abcdef012345", "Incorrect API key: sk-***"),
                            ("https://a.example/v1?key=abcdef&x=1", "https://a.example/v1?key=***&x=1"), ("第 12 条没翻成", "第 12 条没翻成")] {
            #expect(LogFile.masked(raw) == bare)
        }
    }
}
