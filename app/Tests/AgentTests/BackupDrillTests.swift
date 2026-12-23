import Foundation
import Shared
import Testing
@testable import Agent

// 恢复演练真跑一遍（第 1 段第 30 张工单）：restic 是真的、备份到临时文件夹，资料库的时钟、这台电脑的样子是假的（BackupSchedulerTests.setup）。
// 看：点了演练抽查、随机还原来对，通过了记下结果；本机的文件和备份里的不一样时说是哪个、没通过；备份数据坏了抽查查得出来；
// 每月一回接在自动备份后面；自动做的没通过通知一回、点了才做的不通知；说备份怎样的那一句照它标黄；挑来对的不挑数据库快照、太大的、备份以后改过的；接口写错说哪一项。
@Suite struct BackupDrillTests {
    typealias Setup = BackupSchedulerTests.Setup

    /// 资料库里放几条收藏（核心库里一行、文件夹里一张 size 字节的乱码图），回那张图从资料库最外层算起的路径
    static func fill(_ library: Library, count: Int, size: Int = 2048) async throws -> [String] {
        let root = await library.root
        let database = try SQLite(path: root.appending(path: Library.Area.database.rawValue).appending(path: CoreDatabase.fileName).path)
        let start = Int(try database.rows("SELECT COALESCE(max(id), 0) FROM items")[0][0].integer ?? 0)
        return try (start + 1...start + count).map { index in
            let folder = "收藏/X/@tester/2026-11-0\(index % 9 + 1) 虚构推文 \(index)"
            try database.execute("""
                INSERT INTO items (source, source_id, url, author_id, author_handle, published_at, saved_at, updated_at, folder, read_state, lead)
                VALUES ('x', ?, 'https://x.com/tester/status/1', 'u-tester', 'tester',
                        '2026-10-22T08:00:00Z', '2026-11-10T01:00:00Z', '2026-11-10T01:00:00Z', ?, 'unread', '虚构推文')
                """, [.text("\(index)"), .text(folder)])
            let path = "\(folder)/图片/\(index).webp"
            let file = root.appending(path: path)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data((0..<size).map { _ in UInt8.random(in: 0...255) }).write(to: file)
            return path
        }
    }

    /// 点「恢复演练」，等它做完，回那个目的地
    static func drill(_ setup: Setup) async throws -> BackupAPI.Destination {
        let started = try await setup.backups.startDrill(id: setup.id)
        #expect(started.running == BackupAPI.Running(phase: .drill, destination: setup.id), "马上回：正在演练哪一个")
        await setup.backups.finish()
        return try await BackupSchedulerTests.only(setup)
    }

    static func backUp(_ setup: Setup) async throws {
        _ = try await setup.backups.start()
        await setup.backups.finish()
    }

    /// 把备份里的数据包都改坏几个字节（树也在包里：抽查多少都会读到）
    static func corrupt(_ setup: Setup) throws {
        let data = setup.disk.appending(path: BackupAPI.folderName).appending(path: "data")
        let walker = FileManager.default.enumerator(at: data, includingPropertiesForKeys: [.isRegularFileKey])
        while let pack = walker?.nextObject() as? URL {
            guard try pack.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { continue }
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: pack.path)
            let handle = try FileHandle(forUpdating: pack)
            try handle.seek(toOffset: 40)
            try handle.write(contentsOf: Data("坏了坏了".utf8))
            try handle.close()
        }
    }

    @Test("点了演练：抽查、随机还原 20 个文件和本机的对，通过了记下结果；备份以后改过的不拿来对；临时还原的文件删掉了")
    func passes() async throws {
        let setup = try await BackupSchedulerTests.setup()
        let paths = try await Self.fill(setup.library, count: 25)
        try await Self.backUp(setup)
        // 备份以后改了一个：内容变了，改的时间晚于那一份
        try Data(repeating: 7, count: 2048).write(to: await setup.library.root.appending(path: paths[0]))

        let row = try await Self.drill(setup)
        let drill = try #require(row.drill, "\(row)")
        #expect(drill == BackupAPI.Drill(at: setup.fake.time, ok: true, files: BackupAPI.drillFiles), "防：演练了却没记下、或者把改过的那个算成对不上")
        #expect(try await setup.backups.state().running == nil)
        let left = (try? FileManager.default.contentsOfDirectory(atPath: setup.library.backupDrillFolder.path)) ?? []
        #expect(left.isEmpty, "防：还原来对的文件留在资料库里占地方：\(left)")
        let reopened = try await BackupSchedulerTests.only(setup)
        #expect(reopened.drill == drill)
    }

    @Test("本机的文件和备份里的不一样：说是哪个、没通过；那一句标黄；点了才做的不再发通知")
    func mismatch() async throws {
        let setup = try await BackupSchedulerTests.setup()
        let paths = try await Self.fill(setup.library, count: 2)
        try await Self.backUp(setup)
        // 一个文件悄悄变了（大小、改的时间都和备份时一样）：备份里的和本机的对不上
        let file = await setup.library.root.appending(path: paths[1])
        let when = try #require(try FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date)
        try Data(repeating: 1, count: 2048).write(to: file)
        try FileManager.default.setAttributes([.modificationDate: when], ofItemAtPath: file.path)

        let drill = try #require(try await Self.drill(setup).drill)
        #expect(!drill.ok && drill.files == 2)
        #expect(drill.message == "随机还原的 2 个文件中，有 1 个与本机不一致：\(paths[1])", "\(drill)")
        _ = await setup.scheduler.tick()
        #expect(setup.notes.all.isEmpty, "点了才做的：窗口里已经说了，不再发系统通知")
    }

    @Test("备份数据坏了：抽查查得出来；每月一回接在自动备份后面，自动做的没通过通知一回")
    func monthly() async throws {
        let setup = try await BackupSchedulerTests.setup()
        // 只看演练的通知（一下过 30 天，「3 天没备份成」那一条照第 29 张的规矩也会来）
        let drillNotes = { setup.notes.all.filter { $0.contains("恢复演练") } }
        _ = try await Self.fill(setup.library, count: 3)
        setup.fake.pass(hours: 1.1)
        #expect(await BackupSchedulerTests.tick(setup) == [setup.id])
        #expect(try await BackupSchedulerTests.only(setup).drill == nil, "刚加的：不到一个月不演练")

        setup.fake.pass(hours: 30 * 24)
        #expect(await BackupSchedulerTests.tick(setup) == [setup.id])
        let first = try #require(try await BackupSchedulerTests.only(setup).drill, "加上以后过了一个月：备份完接着演练")
        #expect(first.ok && first.at == setup.fake.time && first.files == 3, "\(first)")
        setup.fake.pass(hours: 2)
        #expect(await BackupSchedulerTests.tick(setup) == [setup.id])
        #expect(try await BackupSchedulerTests.only(setup).drill == first, "演练过了：下个月再演练")
        #expect(drillNotes().isEmpty)

        // 备份数据坏了：自动做的演练（照备份后面那一步直接叫）没通过，下一回看的时候通知一回（改成只手动：看的时候不再去备份）
        _ = try await setup.backups.setSchedule(.init(mode: .manual))
        try Self.corrupt(setup)
        let record = try #require(try await setup.library.backupDestinations().first)
        await setup.backups.drill(record, password: BackupTests.password)
        let broken = try #require(try await BackupSchedulerTests.only(setup).drill)
        #expect(!broken.ok && broken.files == 0 && (broken.message ?? "").hasPrefix("抽查备份数据时发现"), "\(broken)")
        _ = await setup.scheduler.tick()
        #expect(drillNotes() == ["「T7」恢复演练未通过：\(broken.message ?? "")"], "\(setup.notes.all)")
        _ = await setup.scheduler.tick()
        #expect(drillNotes().count == 1, "一回只通知一次")
    }

    @Test("挑来对的：数据库快照、太大的、空的、本机没有的、大小不一样的、备份以后改过的不挑；最多挑 20 个，照随机挑")
    func pick() throws {
        let root = try BackupTests.temporary("资料库")
        let taken = Date()
        func put(_ path: String, size: Int, changed: Date = Date().addingTimeInterval(-60)) throws -> Backups.Listed {
            let file = root.appending(path: path)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(count: size).write(to: file)
            try FileManager.default.setAttributes([.modificationDate: changed], ofItemAtPath: file.path)
            return .init(path: path, size: Int64(size))
        }
        let good = try (1...30).map { try put("收藏/a/\($0).webp", size: 10) }
        let skipped = [
            try put(Library.backupSnapshot + "/核心库.sqlite", size: 10),
            try put("收藏/大视频.mp4", size: Int(BackupAPI.drillMaxBytes) + 1),
            try put("收藏/空的.md", size: 0),
            try put("收藏/后来改了.md", size: 10, changed: taken.addingTimeInterval(60)),
            Backups.Listed(path: "收藏/本机没了.md", size: 10),
            Backups.Listed(path: "收藏/a/1.webp", size: 11),
        ]
        var random = SystemRandomNumberGenerator()
        let picked = Backups.pick(skipped + good, taken: taken, root: root, using: &random)
        #expect(picked.count == BackupAPI.drillFiles && Set(picked).count == picked.count)
        #expect(Set(picked).isSubset(of: Set(good.map(\.path))), "\(picked)")
        #expect(Backups.pick(skipped + Array(good.prefix(3)), taken: taken, root: root) .sorted() == good.prefix(3).map(\.path).sorted(), "不够 20 个：能对的都挑上")
        let rounds = Set((0..<5).map { _ in Backups.pick(good, taken: taken, root: root) })
        #expect(rounds.count > 1, "每回随机挑：不总是同几个")
    }

    @Test("只列抽到的文件夹（第 44 张）：真 restic 只回这几条收藏里的文件（连同「图片」子文件夹），别的收藏一个不回；备份里没有的文件夹不出错")
    func listsOnlyPicked() async throws {
        let setup = try await BackupSchedulerTests.setup()
        let paths = try await Self.fill(setup.library, count: 60)
        try await Self.backUp(setup)
        let picked = [paths[3], paths[41]].map { String($0.prefix(upTo: $0.range(of: "/图片/")!.lowerBound)) }
        let restic = Restic(program: try BackupTests.restic(), cache: try BackupTests.temporary("缓存"))
        let arguments = Backups.listArguments(picked + ["收藏/X/@tester/还没备份的那条"], own: Backups.everyLibrary)
        let listed = try await restic.run(arguments, repository: setup.disk.appending(path: BackupAPI.folderName).path, password: BackupTests.password, keep: true)
        #expect(listed.code == 0, "\(listed.said)")
        let read = try #require(Backups.listing(listed.output))
        #expect(read.files.map(\.path).sorted() == [paths[3], paths[41]].sorted(), "防：列了整份备份（百万条时几百万行）：\(read.files.count) 个")
        #expect(listed.output.count < 10, "回的行数只和抽到的条数有关：\(listed.output.count)")
    }

    @Test("restic ls 的结果：头一行是哪一份、什么时候的，后面只要文件、去掉开头的 /；读不出那一份回 nil")
    func listing() throws {
        let lines = [
            #"{"time":"2026-11-20T06:24:11.087637-08:00","tree":"1d","paths":["/x"],"hostname":"himind","id":"9cd274c1f0","short_id":"9cd274c1","struct_type":"snapshot","message_type":"snapshot"}"#,
            #"{"name":"收藏","type":"dir","path":"/收藏","message_type":"node","struct_type":"node"}"#,
            #"{"name":"1.webp","type":"file","path":"/收藏/a/1.webp","size":300000,"message_type":"node","struct_type":"node"}"#,
        ]
        let read = try #require(Backups.listing(lines))
        #expect(read.id == "9cd274c1f0" && read.files == [.init(path: "收藏/a/1.webp", size: 300_000)])
        #expect(read.time == Restic.time("2026-11-20T06:24:11.087637-08:00"))
        #expect(Backups.listing(Array(lines.dropFirst())) == nil)
    }

    @Test("接口：开始演练马上回、在做的时候再点说正在演练；没有这个、还没备份成过、硬盘没连上说为什么") func routes() async throws {
        let agent = try await BackupTests.start()
        defer { agent.stop() }
        _ = try await BackupTests.post(agent, BackupAPI.password, ["password": .string(BackupTests.password)])
        let disk = try BackupTests.temporary("T7")
        let id = try #require(try WindowAPI.decoder.decode(BackupAPI.Backup.self, from: try await BackupTests.addFolder(agent, disk, name: "T7").data).destinations.first?.id)
        let early = try await BackupTests.post(agent, BackupAPI.drill, ["id": .string(id)])
        #expect(early.status == 400 && early.body["error"].string == "「T7」尚未成功备份，请先点「立即备份」", "\(early.body)")
        _ = try await BackupTests.backUp(agent)

        let started = try await BackupTests.post(agent, BackupAPI.drill, ["id": .string(id)])
        #expect(started.status == 200 && started.body["running"]["phase"].string == "drill", "\(started.body)")
        let again = try await BackupTests.post(agent, BackupAPI.drill, ["id": .string(id)])
        #expect(again.status == 409 && again.body["error"].string == "正在进行恢复演练，请在演练完成后再试", "\(again.body)")
        let backing = try await BackupTests.post(agent, BackupAPI.run)
        #expect(backing.status == 200, "立即备份照旧回现在怎样（正在演练也算在忙）")
        await agent.agent.backups.finish()
        #expect(try await BackupTests.state(agent).destinations.first?.drill?.ok == true)

        let refused: [([String: JSONValue], Int, String)] = [
            (["id": .string("nope")], 404, "此备份位置不存在"),
            (["id": .int(1)], 400, "id 要写成一段字"),
            (["id": .string(id), "now": .bool(true)], 400, "不认识的一项：now"),
        ]
        for (body, status, said) in refused {
            let reply = try await BackupTests.post(agent, BackupAPI.drill, body)
            #expect(reply.status == status && reply.body["error"].string == said, "\(body) → \(reply.body)")
        }
        try FileManager.default.moveItem(at: disk.appending(path: BackupAPI.folderName), to: disk.appending(path: "挪开"))
        let unplugged = try await BackupTests.post(agent, BackupAPI.drill, ["id": .string(id)])
        #expect(unplugged.status == 400 && (unplugged.body["error"].string ?? "").contains("外接硬盘未连接"), "\(unplugged.body)")
    }
}
