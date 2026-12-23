import Foundation
import Testing
@testable import Agent

@Suite struct ListAvatarTests {
    @Test("头像换好时通知这个作者的全部收藏，迟到的旧头像不覆盖新的") func sharedAvatar() async throws {
        let root = TestTemp.root.appending(path: "himind-list-avatar-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let library = try Library(root: root)
        for id in ["100", "200"] {
            let body = FakeTweets.collect(root: id, [ListFixtures.tweet(id, avatar: "https://images.example/old.jpg", media: [])])
            _ = try await library.collect(FakeTweets.capture(body))
        }
        let firstJob = try #require(try await library.pendingDownloads(limit: 1, skipping: []).first)
        let before = await library.changes.next(after: 0, instance: nil, hold: .zero)
        try await library.store(firstJob, file: Data([1]), thumbnail: nil, quality: 80)
        #expect(await library.changes.next(after: before.seq, instance: before.instance, hold: .zero).changed == [1, 2])
        let first = try #require(try await library.lookup([1]).first?.avatar)
        #expect(try await library.lookup([2]).first?.avatar == first)
        let changed = FakeTweets.collect("refresh", root: "100", [ListFixtures.tweet("100", avatar: "https://images.example/new.jpg", media: [])])
        _ = try await library.collect(FakeTweets.capture(changed))
        #expect(try await library.lookup([1, 2]).allSatisfy { $0.avatar == nil })
        #expect(try await library.store(firstJob, file: Data([9]), thumbnail: nil, quality: 80).isEmpty)
        let job = try #require(try await library.pendingDownloads(limit: 1, skipping: []).first)
        try await library.store(job, file: Data([2]), thumbnail: nil, quality: 80)
        let last = try #require(try await library.lookup([1]).first?.avatar)
        let other = try await library.lookup([2]).first?.avatar
        #expect(last != first && other == last)
    }
}
