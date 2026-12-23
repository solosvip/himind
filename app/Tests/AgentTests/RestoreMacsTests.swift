import Foundation
import Shared
import Testing
@testable import Agent

// 从备份还原时那里有两个资料库的（备份整理第 02 张：两台 Mac 各用各的，用同一个备份密码备份到同一个位置）：
// 查找回两个，挑哪个还原哪个，还原来的资料库编号和它一样；不挑的还原那里最近那一份。真的 restic、真的整套还原（RestoreTests 那一套）。
@Suite struct RestoreMacsTests {
    typealias R = RestoreTests

    static func libraryID(_ library: URL) throws -> String? {
        try SQLite(path: library.appending(path: "数据库/核心库.sqlite").path)
            .rows("SELECT value FROM settings WHERE key = ?", [.text(Library.idKey)]).first?[0].text
    }

    /// 另一个资料库：存 2 条，备份到同一个位置；回它的编号
    static func otherLibrary(_ destination: URL) async throws -> String {
        let agent = try await TestAgent.start(clock: TestClock(), backupSecrets: MemorySecrets(), restic: try BackupTests.restic())
        defer { agent.stop() }
        for handle in ["erin", "frank"] {
            let id = "9\(handle.count)"
            _ = try await agent.post("/v1/collect", FakeTweets.collect(root: id, [FakeTweets.tweet(id, handle: handle, text: "\(handle) 的")]))
        }
        _ = try await BackupTests.post(agent, BackupAPI.password, ["password": .string(BackupTests.password)])
        #expect(try await BackupTests.addFolder(agent, destination).status == 200)
        #expect(try await BackupTests.backUp(agent).destinations.first?.lastResult == .ok)
        return try #require(try Self.libraryID(agent.library))
    }

    /// 新 Mac 照 body 还原，等到做完
    static func restore(_ body: [String: JSONValue]) async throws -> TestAgent {
        let secrets = MemorySecrets(), restarts = R.Restarts()
        var agent = try await R.newMac(nil, secrets, restarts)
        let started = try await BackupTests.post(agent, RestoreAPI.start, body)
        #expect(started.status == 200, "\(started.body)")
        await agent.agent.restorer.finish()
        agent = try await R.reopen(agent, secrets, restarts)
        let state = try await R.wait(agent) { $0.phase == .done || $0.phase == .failed }
        #expect(state.phase == .done, "\(state)")
        return agent
    }

    @Test("那里有两个资料库的：查找回两个、最近备份的在前；挑了旧的还原旧的，编号和它一样，每个位置记成看到还原那一刻；不挑的还原最近那一份")
    func restoresChosen() async throws {
        let work = try BackupTests.temporary("还原")
        defer { try? FileManager.default.removeItem(at: work.deletingLastPathComponent()) }
        let (destination, files) = try await R.oldMac(work)
        let newer = try await Self.otherLibrary(destination)

        let finder = try await R.newMac(nil, MemorySecrets(), R.Restarts())
        let found = try await R.check(finder, R.folder(destination))
        finder.stop()
        let macs = try #require(found.macs, "防：两个资料库的只回最近那一份，用户不知道还有另一台的：\(found)")
        #expect(macs.count == 2 && macs[0].library == newer && macs[1].library != newer)
        #expect(found.time == macs[0].time && found.files == macs[0].files, "外面那几项照旧是最近那一份")
        let older = macs[1].library

        var chosen = R.folder(destination)
        chosen[RestoreAPI.library] = .string(older)
        let first = try await Self.restore(chosen)
        defer { first.stop() }
        #expect(try R.items(first.library).count == 4, "还原的是挑的那个（4 条），不是最近那个（2 条）")
        #expect(try BackupTests.files(first.library.appending(path: "收藏")) == files, "文件一字不差")
        #expect(try Self.libraryID(first.library) == older, "还原以后编号不变：接着往原来那份备份")
        let seen = try SQLite(path: first.library.appending(path: "数据库/核心库.sqlite").path).rows("SELECT seen_at FROM backup_destinations")
        #expect(!seen.isEmpty && seen.allSatisfy { $0[0].text != nil }, "每个位置记成看到还原那一刻：旧 Mac 还原以前写的不算另一台在写")

        let second = try await Self.restore(R.folder(destination))
        defer { second.stop() }
        #expect(try R.items(second.library).count == 2 && Self.libraryID(second.library) == newer, "不挑：还原那里最近那一份")

        var gone = R.folder(destination)
        gone[RestoreAPI.library] = .string("没有这个")
        let fresh = try await R.newMac(nil, MemorySecrets(), R.Restarts())
        defer { fresh.stop() }
        let refused = try await BackupTests.post(fresh, RestoreAPI.start, gone)
        #expect(refused.status == 400 && refused.body["error"].string == "此处已没有所选 Mac 的备份，请重新查找", "\(refused.body)")
    }
}
