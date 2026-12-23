import Foundation
import Shared
import Testing
@testable import Agent

// 「整理备份」的后台（备份整理第 05 张）：列出来、记决定、从备份取回来。restic 是真的，备份到临时文件夹，取回来的逐字节对。
// 怎么比出差异另有 BackupDifferenceTests；经本地接口从头走一遍的在最后一条。
@Suite struct TidyTests: TidyTesting {
    @Test("恢复到本机：逐字节一样、记成单独下载、不再是差异，做完接着备份一回；没选的不动；暂存的清干净")
    func restores() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        let id = try await mac.add(disk)
        let names = ["图片/1.webp", "图片/2.webp", "视频/3.mp4"]
        let one = try await mac.save("一条", names), other = try await mac.save("别的", names)
        let before = try names.map { try mac.data("\(Self.folder("一条"))/\($0)") }
        try await mac.backUp()
        #expect(try await counts(mac) == nil)
        for item in [one, other] { _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item])) }
        #expect(try await counts(mac) == TidyAPI.Counts(only: 2), "删了马上就有，不等下回备份")
        try await mac.backUp()

        let listed = try await mac.library.tidyList(.only)
        #expect(listed.map(\.title) == ["别的", "一条"], "后删的在前")
        let row = try #require(listed.last)
        #expect(row == TidyAPI.Item(kind: .only, folder: Self.folder("一条"), id: one, source: "x", title: "一条", images: 2, videos: 1, bytes: 9000, at: row.at, places: [id]))
        let versions = try await mac.backups.history(id: id).versions.count
        try await decide(mac, [(.only, Self.folder("一条"), .restore)])
        #expect(try names.map { try mac.data("\(Self.folder("一条"))/\($0)") } == before)
        #expect(try states(mac, one) == ["1.webp done 1", "2.webp done 1", "3.mp4 done 1"], "算单独下载：以后关来源、整批删都不动它")
        #expect(try states(mac, other) == ["1.webp remote 0", "2.webp remote 0", "3.mp4 remote 0"])
        #expect(try await counts(mac) == TidyAPI.Counts(only: 1))
        #expect(try await mac.backups.history(id: id).versions.count == versions + 1, "恢复完接着备份一回")
        #expect(leftovers(mac).isEmpty)
        #expect(try await mac.backups.state().running == nil)
    }

    @Test("删了还没备份过一回就恢复：到最近一份里找；同一张图有两个名字的两个都回来")
    func restoresBeforeCompared() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        _ = try await mac.add(disk)
        let item = try await mac.save("一条", ["图片/1.webp", "图片/2.webp"])
        try mac.database.execute("UPDATE files SET url = 'https://example.com/同一张' WHERE item_id = ?", [.integer(item)])
        try mac.write("\(Self.folder("一条"))/图片/2.webp", 1)
        try FileManager.default.removeItem(at: mac.root.appending(path: "\(Self.folder("一条"))/图片/2.webp"))
        try FileManager.default.copyItem(at: mac.root.appending(path: "\(Self.folder("一条"))/图片/1.webp"), to: mac.root.appending(path: "\(Self.folder("一条"))/图片/2.webp"))
        let before = try mac.data("\(Self.folder("一条"))/图片/1.webp")
        try await mac.backUp()
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item]))
        #expect(try await mac.library.tidyList(.only).map(\.places) == [[]])
        #expect(try await mac.library.tidyList(.only).map(\.images) == [1], "一张图在对话里出现两次只算一张")
        try await decide(mac, [(.only, Self.folder("一条"), .restore)])
        #expect(try states(mac, item) == ["1.webp done 1", "2.webp done 1"])
        for name in ["1", "2"] { #expect(try mac.data("\(Self.folder("一条"))/图片/\(name).webp") == before) }
        #expect(try await counts(mac) == nil)
    }

    @Test("只留在备份：不再算在要决定的里面，25 个月后清旧版本还在，还能改主意恢复；后来这一条又删了别的，重新算没定")
    func keeps() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        _ = try await mac.add(disk)
        let item = try await mac.save("一条", ["图片/1.webp", "图片/2.webp"])
        let before = try mac.data("\(Self.folder("一条"))/图片/1.webp")
        try await mac.backUp()
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item], file: "1.webp"))
        try await mac.backUp()
        try await decide(mac, [(.only, Self.folder("一条"), .keep)])
        #expect(try await counts(mac) == TidyAPI.Counts(kept: 1))
        #expect(try await mac.library.tidyList(.only).map(\.choice) == [.keep], "还列着，随时能改主意")
        // 过了 25 个月：清一回旧版本，再照那时的样子把普通的几份都清掉，只剩最近一份和留存版本（照规矩清不清留存版本另有 BackupDifferenceTests）
        mac.clock.pass(days: 25 * 31)
        try await mac.backUp()
        #expect(try await mac.library.backupDestinations().first?.prunedAt != nil)
        let restic = Restic(program: try BackupTests.restic(), cache: try BackupTests.temporary("缓存"))
        let repository = disk.appending(path: BackupAPI.folderName).path
        let ordinary = try await D.versions(disk).filter { !$0.kept }.dropLast().map(\.id)
        let expired = try await restic.run(["forget", "--prune"] + ordinary, repository: repository, password: BackupTests.password)
        try #require(expired.code == 0 && !ordinary.isEmpty, "\(expired.said)")
        try await mac.backUp()
        #expect(try await counts(mac) == TidyAPI.Counts(kept: 1))

        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item], file: "2.webp"))
        #expect(try await mac.library.tidyList(.only).map(\.choice) == [nil], "又删了一张：这一条算还没定")
        #expect(try await counts(mac)?.only == 1)
        try await decide(mac, [(.only, Self.folder("一条"), .restore)])
        #expect(try states(mac, item) == ["1.webp done 1", "2.webp done 1"])
        #expect(try mac.data("\(Self.folder("一条"))/图片/1.webp") == before)
        #expect(try await counts(mac) == nil)
    }

    @Test("本机异常：丢的、坏的、原始数据没了，恢复后逐字节一样；单独下载的记号照旧；下回备份不再算异常")
    func broken() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        let id = try await mac.add(disk)
        let item = try await mac.save("一条", ["图片/1.webp", "图片/2.webp", "图片/3.webp"])
        let places = ["图片/1.webp", "图片/2.webp", "图片/3.webp", ".原始数据.json"]
        let before = try places.map { try mac.data("\(Self.folder("一条"))/\($0)") }
        try await mac.backUp()
        // 缩略图可能是照坏了的那份做的：恢复以后重做
        try mac.database.execute("UPDATE files SET thumbnail = 1, thumbnail_version = '旧的' WHERE item_id = ?", [.integer(item)])
        try mac.delete("\(Self.folder("一条"))/图片/1.webp")
        try mac.write("\(Self.folder("一条"))/图片/2.webp", 3000)
        try mac.delete("\(Self.folder("一条"))/.原始数据.json")
        mac.clock.pass(days: 0.1)
        try await mac.backUp()
        #expect(try await counts(mac) == TidyAPI.Counts(broken: 1), "一条收藏算一处")
        let row = try #require(try await mac.library.tidyList(.broken).first)
        #expect(row.images == 2 && row.places == [id] && row.bytes == 6000 + Int64(before[3].count), "\(row)")
        #expect(try await mac.library.tidyList(.only).isEmpty)
        mac.clock.pass(days: 0.1)
        try await decide(mac, [(.broken, Self.folder("一条"), .restore)])
        #expect(try places.map { try mac.data("\(Self.folder("一条"))/\($0)") } == before)
        #expect(try states(mac, item) == ["1.webp done 0", "2.webp done 0", "3.webp done 0"])
        #expect(try mac.database.rows("SELECT name, thumbnail, thumbnail_version FROM files WHERE item_id = ? ORDER BY name", [.integer(item)]).map { [$0[0].text, $0[2].text, "\($0[1].integer ?? 9)"] }
            == [["1.webp", nil, "0"], ["2.webp", nil, "0"], ["3.webp", "旧的", "1"]])
        #expect(try await counts(mac) == nil)
        mac.clock.pass(days: 0.1)
        try await mac.backUp()
        #expect(try await mac.library.differences().isEmpty, "防：刚恢复的又当成坏了")
    }

    @Test("恢复到一半后台被关掉：再开接着做，不留半个文件、不留暂存的")
    func interrupted() async throws {
        let disk = try BackupTests.temporary("T7")
        let tool = try Tool()
        let mac = try await D.mac(program: tool.program)
        _ = try await mac.add(disk)
        let item = try await mac.save("一条", ["图片/1.webp", "视频/2.mp4"])
        let before = try mac.data("\(Self.folder("一条"))/视频/2.mp4")
        try await mac.backUp()
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item]))
        try await mac.backUp()
        try tool.set(tool.waiting)
        let started = try await mac.backups.decide([(.only, Self.folder("一条"), .restore)])
        #expect(started.running?.phase == .restore && started.tidy == TidyAPI.Counts(restoring: 1), "\(started)")
        for _ in Patience() { guard tool.count("restore") == 0 else { break }; try await Task.sleep(for: .milliseconds(25)) }
        try #require(tool.count("restore") > 0, "\(Patience.ranOut)")
        // 正忙着：备份、演练、换密码、移除都等它
        #expect(try await mac.backups.start().running?.phase == .restore)
        await refused("正在从备份恢复，请在恢复完成后再演练") { _ = try await mac.backups.startDrill(id: "没有") }
        await refused("正在从备份恢复，请在恢复完成后再移除") { _ = try await mac.backups.remove(id: "没有") }
        await refused("正在从备份恢复，请在恢复完成后再更改密码") { _ = try await mac.backups.changePassword(old: BackupTests.password, new: "编造的新密码 123") }
        #expect(try await !mac.backups.continueTidy(), "已经在做了，不再开一个")
        await mac.backups.stop()
        await mac.backups.finish()
        #expect(try states(mac, item) == ["1.webp remote 0", "2.mp4 remote 0"])
        let left = try FileManager.default.subpathsOfDirectory(atPath: mac.root.appending(path: Self.folder("一条")).path).filter { $0.hasSuffix(".webp") || $0.hasSuffix(".mp4") }
        #expect(left.isEmpty && leftovers(mac).isEmpty, "\(left) \(leftovers(mac))")

        // 后台重开：照核心库里记的接着做
        try tool.set(tool.waiting, nil)
        let again = Backups(library: mac.library, secrets: mac.secrets, program: tool.program, machine: { .init(now: mac.clock.now, idle: 0, onPower: true) })
        let scheduler = BackupScheduler(backups: again, notifier: BackupSchedulerTests.Notes(), every: .seconds(3600))
        await scheduler.tick()
        await again.finish()
        #expect(try mac.data("\(Self.folder("一条"))/视频/2.mp4") == before)
        #expect(try await again.state().tidy == nil)
    }

    @Test("取的当中改了主意、收藏彻底删了：不放进资料库；选不了的（异常的只留在备份、不用决定的那几类）一条也不记；正在还原时不做")
    func changes() async throws {
        let disk = try BackupTests.temporary("T7")
        let tool = try Tool()
        let mac = try await D.mac(program: tool.program)
        _ = try await mac.add(disk)
        var items: [Int64] = []
        for name in ["改主意", "改主意又不对", "彻底删", "异常"] { items.append(try await mac.save(name, ["图片/1.webp"])) }
        let before = try mac.data("\(Self.folder("异常"))/图片/1.webp")
        try await mac.backUp()
        for item in items.dropLast() { _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item])) }
        try mac.delete("\(Self.folder("异常"))/图片/1.webp")
        try await mac.backUp()
        try mac.database.execute("UPDATE backup_differences SET bytes = 9 WHERE folder = ?", [.text(Self.folder("改主意又不对"))])
        try tool.set(tool.waiting)
        _ = try await mac.backups.decide([(.only, Self.folder("改主意"), .restore), (.only, Self.folder("改主意又不对"), .restore), (.only, Self.folder("彻底删"), .restore), (.broken, Self.folder("异常"), .restore)])
        for _ in Patience() { guard tool.count("restore") == 0 else { break }; try await Task.sleep(for: .milliseconds(25)) }
        try #require(tool.count("restore") > 0, "\(Patience.ranOut)")
        _ = try await mac.backups.decide([(.only, Self.folder("改主意"), .keep), (.only, Self.folder("改主意又不对"), .keep)])
        _ = try await mac.library.trash(TrashAPI.Trash(ids: [items[2]], trashed: true))
        _ = try await mac.library.purge(TrashAPI.Purge(ids: [items[2]]))
        try tool.set(tool.waiting, nil)
        await mac.backups.finish()
        #expect(try states(mac, items[0]) == ["1.webp remote 0"] && !FileManager.default.fileExists(atPath: mac.root.appending(path: "\(Self.folder("改主意"))/图片/1.webp").path))
        #expect(!FileManager.default.fileExists(atPath: mac.root.appending(path: Self.folder("彻底删")).path), "防：彻底删了的收藏，文件夹又冒出来")
        #expect(try mac.data("\(Self.folder("异常"))/图片/1.webp") == before)
        #expect(try await mac.library.tidyList(.only).first { $0.title == "改主意又不对" }?.problem == nil, "改了主意的不写没做成")
        let whole = try #require(try await mac.library.tidyList(.only).first { $0.title == "彻底删" })
        #expect(whole.whole && whole.id == nil && whole.source == "x" && whole.images == 1, "\(whole)")

        for refused: [Decision] in [[(.only, Self.folder("改主意"), .restore), (.broken, Self.folder("异常"), .keep)],
                                    [(.only, Self.folder("改主意"), .restore), (.local, Self.folder("改主意"), .keep)]] {
            await #expect(throws: Rejection.self) { _ = try await mac.backups.decide(refused) }
            #expect(try await mac.library.tidyList(.only).first { $0.title == "改主意" }?.choice == .keep, "有一条选不了，一条也不记")
        }
        try RestoreRecord(phase: .files, source: .init(kind: .folder, location: disk.path), snapshot: "a", snapshotTime: Date()).write(mac.root)
        _ = try await mac.backups.decide([(.only, Self.folder("改主意"), .restore)])
        #expect(try await mac.backups.state().running == nil, "正在从备份还原：等它做完")
    }

    @Test("仅在本机、本机已更新：照最近一次备份成功以后才存的、才换的现算；一回都没备份过的不列")
    func localOnly() async throws {
        let mac = try await D.mac()
        _ = try await mac.add(try BackupTests.temporary("T7"))
        try await mac.save("没备份过", ["图片/1.webp"])
        #expect(try await mac.library.tidyList(.local).isEmpty)
        mac.clock.pass(days: 0.01)
        try await mac.backUp()
        for kind in [TidyAPI.Kind.local, .updated] { #expect(try await mac.library.tidyList(kind).isEmpty, "\(kind)") }
        mac.clock.pass(days: 0.01)
        try await mac.save("新的", ["图片/1.webp", "视频/2.mp4"])
        try mac.database.execute("UPDATE files SET updated_at = ? WHERE item_id = (SELECT id FROM items WHERE lead = '没备份过')", [.text(CoreDatabase.timestamp(mac.clock.now))])
        let local = try await mac.library.tidyList(.local), updated = try await mac.library.tidyList(.updated)
        #expect(local.map { [$0.title, "\($0.images)", "\($0.videos)"] } == [["新的", "1", "1"]])
        #expect(updated.map(\.title) == ["没备份过"])
    }

    @Test("经本地接口走一遍：列、定、取回来，内容.md 和详情改回本地，缩略图跟着做；写错的说哪里不对，带 Origin 的不收")
    func routes() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let disk = try BackupTests.temporary("T7")
        let agent = try await TestAgent.start(backupSecrets: MemorySecrets(), restic: try BackupTests.restic())
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [SingleDownloadTests.tweet(images, "100")]))
        _ = try await agent.send("POST", MediaAPI.download, body: Data(#"{"ids": [1]}"#.utf8), origin: nil)
        await agent.downloaded()
        _ = try await BackupTests.post(agent, BackupAPI.password, ["password": .string(BackupTests.password)])
        _ = try await BackupTests.addFolder(agent, disk)
        _ = try await BackupTests.backUp(agent)
        let folder = try #require(try agent.items().first?["folder"]?.text)
        let before = try ["图片/1.webp", "图片/4.webp", "视频/5.mp4"].map { try Data(contentsOf: agent.library.appending(path: "\(folder)/\($0)")) }
        _ = try await agent.send("POST", MediaAPI.remove, body: Data(#"{"ids": [1]}"#.utf8), origin: nil)
        #expect(try agent.contents(folder).contains(images.url(SingleDownloadTests.photos[0])))
        #expect(try await BackupTests.backUp(agent).tidy == TidyAPI.Counts(only: 1))

        func list(_ kind: String) async throws -> [TidyAPI.Item] {
            try WindowAPI.decoder.decode(TidyAPI.List.self, from: try await agent.get("\(TidyAPI.list)?kind=\(kind)").data).items
        }
        let row = try #require(try await list("only").first)
        #expect(row.folder == folder && row.images == 2 && row.videos == 1 && (row.bytes ?? 0) > 0, "视频封面不算一张图，出现两次的只算一张：\(row)")
        for kind in ["broken", "local", "updated"] { #expect(try await list(kind).isEmpty) }
        #expect(try await agent.get("\(TidyAPI.list)?kind=all").status == 400)
        for (body, why) in [(#"{"decisions": [{"kind": "only", "folder": "a", "choice": "burn"}]}"#, "choice 要是 restore、keep、delete 或者 null"),
                            (#"{"decisions": [{"kind": "only", "folder": "a"}]}"#, "choice 要是 restore、keep、delete 或者 null"),
                            (#"{"decisions": [{"kind": "only", "choice": null}]}"#, "folder 要写收藏的文件夹"),
                            (#"{"decisions": [{"kind": "what", "folder": "a", "choice": null}]}"#, "kind 要是 only 或者 broken"),
                            (#"{"decisions": [1]}"#, "decisions 里每一条要写成 kind、folder、choice"), (#"{}"#, "decisions 要写成一列"),
                            (#"{"decisions": [{"kind": "only", "folder": "a", "choice": null, "more": 1}]}"#, "不认识的一项：more")] {
            let reply = try await agent.send("POST", TidyAPI.decide, body: Data(body.utf8), origin: nil)
            #expect(reply.status == 400 && reply.body["error"].string == why, "\(reply.body)")
        }
        #expect(try await agent.send("POST", TidyAPI.decide, body: Data(#"{"decisions": []}"#.utf8), origin: "https://x.com").status == 403)
        #expect(try await agent.send("PUT", TidyAPI.list, body: Data(), origin: nil).status == 405)

        let gone = agent.library.appending(path: "缓存/缩略图/1/1.webp")
        #expect(!FileManager.default.fileExists(atPath: gone.path))
        let body = try JSONValue.object(["decisions": .array([.object(["kind": .string("only"), "folder": .string(folder), "choice": .string("restore")])])]).encoded()
        #expect(try await agent.send("POST", TidyAPI.decide, body: body, origin: nil).status == 200)
        await agent.agent.backups.finish()
        await agent.downloaded()
        #expect(try ["图片/1.webp", "图片/4.webp", "视频/5.mp4"].map { try Data(contentsOf: agent.library.appending(path: "\(folder)/\($0)")) } == before)
        let text = try agent.contents(folder)
        #expect(text.contains("](图片/1.webp)") && text.contains("](图片/3.webp)") && text.contains("](视频/5.mp4)") && !text.contains("127.0.0.1"), "\(text)")
        #expect(FileManager.default.fileExists(atPath: gone.path), "缩略图跟着做好")
        #expect(try await BackupTests.state(agent).tidy == nil)
        #expect(images.requests(SingleDownloadTests.photos[0]) == 1, "从备份取的，没有再上网下")
    }

    @Test("网页发的样例请求后台都读得懂（app/Tests/Samples/WindowMessages.json 的 requestTidy、decideTidy、eraseTidy，备份整理第 04 张）")
    func samplesFromWeb() async throws {
        let agent = try await TestAgent.start(backupSecrets: MemorySecrets(), restic: try BackupTests.restic())
        defer { agent.stop() }
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Samples/WindowMessages.json")
        let samples = try JSONValue.parse(Data(contentsOf: file))["webToShell"]
        for name in ["requestTidy", "decideTidy", "eraseTidy"] {
            let sample = samples[name]
            let method = try #require(sample["method"].string, "样例里没有 \(name)")
            let reply = try await agent.send(method, try #require(sample["path"].string), body: Data((sample["body"].string ?? "").utf8), origin: nil)
            // 防：网页改了正文的写法（字段名、类型），后台不认，用户定了怎么办却没记下
            #expect(reply.status == 200, "\(name)：\(reply.body)")
        }
    }
}
