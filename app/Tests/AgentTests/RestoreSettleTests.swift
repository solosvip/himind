import Foundation
import Shared
import Testing
@testable import Agent

// 还原以后核对（备份整理第 09 张，RestoreSettle）：核心库写着存好了、硬盘上没有的改成从原网站看。
// 头一条用真的 restic 从旧 Mac 备份、往新 Mac 还原走一遍；别的直接在资料库上看。
@Suite struct RestoreSettleTests {
    typealias S = SingleDownloadTests
    typealias R = RestoreTests
    typealias D = BackupDifferenceTests

    @Test("还原出来缺的：改成只记地址，内容.md 指向原地址，窗口拿到原地址；不缺的、别的收藏不动；下回备份归「本机异常」、留得住，单独下载还能下回来")
    func restoresThenSettles() async throws {
        let work = try BackupTests.temporary("还原核对")
        defer { try? FileManager.default.removeItem(at: work.deletingLastPathComponent()) }
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let destination = work.appending(path: "T7", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        let old = try await TestAgent.start(clock: TestClock(), backupSecrets: MemorySecrets(), restic: try BackupTests.restic())
        defer { old.stop() }
        _ = try await old.send("PUT", SettingsAPI.settings, body: Data(#"{"media_download": {"enabled": true, "images": ["x"], "videos": ["x"]}}"#.utf8), origin: nil)
        for id in ["100", "200"] { _ = try await old.post("/v1/collect", FakeTweets.collect(root: id, [S.tweet(images, id)])) }
        await old.downloaded()
        #expect(try Self.files(old, 1) == ["1.webp done", "2.webp done", "3.webp done", "4.webp done", "5.mp4 done"], "（检查自己的准备）")
        _ = try await BackupTests.post(old, BackupAPI.password, ["password": .string(BackupTests.password)])
        #expect(try await BackupTests.addFolder(old, destination).status == 200)
        #expect(try await BackupTests.backUp(old).destinations.first?.lastResult == .ok)
        // 拍第二份以前，访达里删了一张图、一个视频：核心库还写着存好了
        let folder = try #require(try R.items(old.library).first { $0.id == 1 }?.folder)
        let lost = try Data(contentsOf: old.library.appending(path: "\(folder)/视频/5.mp4"))
        for place in ["图片/2.webp", "视频/5.mp4"] { try FileManager.default.removeItem(at: old.library.appending(path: "\(folder)/\(place)")) }
        #expect(try await BackupTests.backUp(old).destinations.first?.lastResult == .ok)
        old.stop(keepLibrary: true)

        let secrets = MemorySecrets(), restarts = R.Restarts()
        var agent = try await R.newMac(nil, secrets, restarts)
        defer { agent.stop() }
        _ = try await BackupTests.post(agent, RestoreAPI.start, R.folder(destination))
        await agent.agent.restorer.finish()
        agent = try await R.reopen(agent, secrets, restarts)
        // 重开以后「接着还原」要一会儿才起头，这时 finish 会当成没在做（防：机器忙时没等就看）
        let state = try await R.wait(agent) { $0.phase == .done }
        #expect(state.phase == .done && state.mismatched == 0 && state.message == nil, "备份里本来就没有，不算没还原好：\(state)")

        #expect(try Self.files(agent, 1) == ["1.webp done", "2.webp remote", "3.webp done", "4.webp done", "5.mp4 remote"], "防：缺的还写着存好了，窗口里是坏图")
        #expect(try Self.files(agent, 2) == ["1.webp done", "2.webp done", "3.webp done", "4.webp done", "5.mp4 done"])
        let text = try agent.contents(folder)
        #expect(text.contains("](\(images.url(S.photos[1])))") && text.contains("](\(images.url("/vid/1280x720/a.mp4")))"), "\(text)")
        #expect(text.contains("](图片/1.webp)") && text.contains("](图片/3.webp)"))
        let other = try #require(try R.items(agent.library).first { $0.id == 2 }?.folder)
        #expect(try agent.contents(other).contains("](图片/2.webp)"))
        let detail = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await agent.get("\(ItemDetail.path)?id=1").data)
        #expect(detail.root.media.map(\.state) == [.done, .remote, .done, .done] && detail.root.media[1].src == images.url(S.photos[1]), "视频那一格的 state 是封面，封面没缺：\(detail.root.media)")
        let video = try #require(detail.root.media[3].video)
        #expect(video.state == .remote && video.src == images.url("/vid/1280x720/a.mp4"), "防：视频没了还说存着，点开放不出来：\(video)")

        // 第二份里没有、第一份里有：下回备份归「本机异常」，不归到能从备份删除的那一类
        let backedUp = try await BackupTests.backUp(agent)
        #expect(backedUp.destinations.first?.lastResult == .ok, "\(backedUp)")
        let rows = try await agent.agent.library.differences()
        #expect(rows.map { "\($0.kind.rawValue) \($0.file)" }.sorted() == ["missing 图片/2.webp", "missing 视频/5.mp4"], "\(rows)")
        let time = try #require(rows.first { $0.file == "视频/5.mp4" }?.places.values.first)
        #expect(try await D.fetch("\(folder)/视频/5.mp4", time: time, destination) == lost, "取得回来")

        // 单独下载：下得回来，差异当场去掉
        _ = try await agent.send("POST", MediaAPI.download, body: Data(#"{"ids": [1]}"#.utf8), origin: nil)
        await agent.downloaded()
        #expect(try Self.files(agent, 1).allSatisfy { $0.hasSuffix("done") })
        #expect(try await agent.agent.library.differences().isEmpty)
    }

    @Test("一批批看：几批都看到、废纸篓里的也看；缩略图、语义搜索里的画面跟着清，文字留着；再看一遍没有可改的", arguments: [1, 3, 500])
    func batches(size: Int) async throws {
        let mac = try await D.mac()
        _ = try await mac.add(try BackupTests.temporary("T7"))
        var items: [Int64] = []
        for number in 1...4 { items.append(try await mac.save("第 \(number) 条", ["图片/1.webp", "图片/2.webp", "视频/3.mp4"])) }
        let index = try SemanticIndex(folder: mac.library.folder(.database).appending(path: SemanticIndex.folderName))
        let passages = [("字", nil), ("一", "图片/1.webp"), ("二", "图片/2.webp")].map { text, path in
            (passage: Contents.Passage(text: text, comment: false, media: path.map { Contents.Media(kind: .image, path: $0) }), vector: Data([1, 2]))
        }
        for item in items {
            try index.enqueue([item], urgent: true)
            #expect(try index.store(try #require(try index.next()), passages))
        }
        let database = try mac.database
        try database.execute("UPDATE files SET thumbnail = 1, single = 1, quality = 80")
        for item in items { for name in ["1", "2"] { try mac.write("缓存/缩略图/\(item)/\(name).webp", 10) } }
        _ = try await mac.library.trash(TrashAPI.Trash(ids: [items[3]], trashed: true))
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [items[0]], file: "3.mp4"))
        for (item, place) in [(1, "图片/2.webp"), (3, "视频/3.mp4"), (4, "图片/2.webp")] { try mac.delete("收藏/X/@tester/第 \(item) 条/\(place)") }

        let settle = RestoreSettle(library: mac.library)
        let before = await mac.library.changes.next(after: 0, instance: nil, hold: .zero)
        #expect(try await settle.run(batch: size) == 3)
        let told = await mac.library.changes.next(after: before.seq, instance: before.instance, hold: .zero).changed
        #expect(told.map(Set.init) == [items[0], items[2], items[3]], "防：窗口开着，列表、详情还照旧画坏图")
        let remote = try database.rows("SELECT item_id || ' ' || name || ' ' || single || thumbnail || COALESCE(quality, '') FROM files WHERE state = 'remote' AND NOT (item_id = \(items[0]) AND name = '3.mp4') ORDER BY item_id").compactMap { $0[0].text }
        #expect(remote == ["\(items[0]) 2.webp 00", "\(items[2]) 3.mp4 00", "\(items[3]) 2.webp 00"])
        #expect(try database.rows("SELECT COUNT(*) FROM files WHERE state = 'done' AND thumbnail = 1 AND single = 1 AND quality = 80")[0][0].integer == 8, "不缺的一样不动")
        let thumbnails = items.map { item in ["1", "2"].map { FileManager.default.fileExists(atPath: mac.root.appending(path: "缓存/缩略图/\(item)/\($0).webp").path) } }
        #expect(thumbnails == [[true, false], [true, true], [true, true], [true, false]])
        #expect(try items.map { try index.passages(of: $0).map(\.text) } == [["字", "一"], ["字", "一", "二"], ["字", "一", "二"], ["字", "一"]])
        let expected = ["第 1 条 图片/2.webp": "missing", "第 1 条 视频/3.mp4": "gone", "第 3 条 视频/3.mp4": "missing", "第 4 条 图片/2.webp": "missing"]
        #expect(try await mac.differences() == expected, "防：还原时缺的归到用户删的那一类，能从备份里删掉；或者把用户真删的也改成缺的")
        #expect(try await settle.run(batch: size) == 0)
    }

    @Test("读不了的不算没有：没有权限读那个文件夹、资料库整个读不到（外接硬盘拔了），一个都不改；看完又有了的也不改")
    func unreadable() async throws {
        let mac = try await D.mac()
        _ = try await mac.add(try BackupTests.temporary("T7"))
        try await mac.save("一条", ["图片/1.webp", "图片/2.webp"])
        let folder = mac.root.appending(path: "收藏/X/@tester/一条/图片").path
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: folder)
        let settle = RestoreSettle(library: mac.library)
        let denied = try await settle.run()
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder)
        #expect(denied == 0, "防：一时读不到就当成没有，把好好的图全改成从原网站看")

        let stored = try await mac.library.restoreStored(after: 0, limit: 10)
        #expect(stored.map(\.place) == ["图片/1.webp", "图片/2.webp"])
        #expect(stored.allSatisfy { !RestoreSettle.absent($0, in: URL(filePath: "/Volumes/没插的硬盘-\(UUID().uuidString)/himind资料库")) }, "防：外接硬盘拔了，整个资料库当成没有图")
        #expect(try await mac.library.unloadAbsent(stored) == 0, "防：看的时候没有、这会儿下好了的又改回去")
        #expect(try mac.database.rows("SELECT COUNT(*) FROM files WHERE state = 'done'")[0][0].integer == 2)
        #expect(try await mac.library.differences().isEmpty)

        // 看硬盘的当中用户在 himind 里删了：照旧是用户删的
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [stored[0].item], file: "1.webp"))
        mac.clock.pass(days: 0.01)
        _ = try await mac.library.unloadAbsent(stored)
        #expect(try await mac.differences() == ["一条 图片/1.webp": "gone"], "防：用户真删的改成了文件丢失")
        let at = Date(timeIntervalSince1970: 1_800_000_000)
        try mac.database.execute("UPDATE backup_differences SET at = ?", [.text(CoreDatabase.timestamp(at))])
        try RestoreQueue(mac.database).unload([stored[1]], at: at)
        #expect(try await mac.differences() == ["一条 图片/1.webp": "gone", "一条 图片/2.webp": "missing"], "同一时刻、同一条里的别的文件也不动")
    }

    @Test("核对以后、备份以前又重新抓取过（编号可能排过）：照样归「本机异常」，不另记一笔用户删的")
    func refetchedBeforeBackup() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        _ = try await mac.add(disk)
        let item = try await mac.save("一条", ["图片/1.webp", "图片/2.webp"])
        try await mac.backUp()
        try mac.delete("收藏/X/@tester/一条/图片/2.webp")
        #expect(try await RestoreSettle(library: mac.library).run() == 1)
        try mac.database.execute("UPDATE items SET updated_at = ? WHERE id = ?", [.text(CoreDatabase.timestamp(mac.clock.now.addingTimeInterval(60))), .integer(item)])
        #expect(try await mac.library.differenceFacts(["收藏/X/@tester/一条"]).values.first?.removed.map(\.missing) == [true])
        try await mac.backUp()
        let rows = try await mac.library.differences()
        #expect(rows.map { "\($0.kind.rawValue) \($0.file) \($0.places.count) \($0.url)" } == ["missing 图片/2.webp 1 https://example.com/一条/图片/2.webp"], "\(rows)")
    }

    /// 「1.webp done」：文件名、状态
    private static func files(_ agent: TestAgent, _ item: Int) throws -> [String] {
        try agent.rows("SELECT name || ' ' || state FROM files WHERE item_id = \(item) ORDER BY CAST(name AS INTEGER)").compactMap { $0[0].text }
    }
}
