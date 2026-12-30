import Foundation
import Shared
import Testing
@testable import Agent

// 比出备份和本机哪里不一样、把只剩备份里有的留住（备份整理第 03 张）：restic 是真的，备份到临时文件夹，删、备份、清旧版本走一遍，
// 用 restic 自己列出来、取回来核对。归类怎么算另有 BackupCompareTests。
@Suite struct BackupDifferenceTests {
    /// 走得快一点的真时钟：历史版本的时间是 restic 照真的时钟记的，核心库要和它对得上
    final class Clock: @unchecked Sendable {
        private let lock = NSLock()
        private var ahead: TimeInterval = 0
        var now: Date { lock.withLock { Date().addingTimeInterval(ahead) } }
        func pass(days: Double) { lock.withLock { ahead += days * 86_400 } }
    }

    struct Mac {
        let clock: Clock
        let library: Library
        let backups: Backups
        let secrets: MemorySecrets

        func backUp(_ only: String? = nil, ok: Bool = true) async throws {
            _ = try await backups.start(only: only.map { [$0] })
            await backups.finish()
            for row in try await backups.state().destinations where ok && (only ?? row.id) == row.id { #expect(row.lastResult == .ok, "\(row.lastMessage ?? "")") }
        }

        func add(_ disk: URL) async throws -> String {
            let before = Set(try await library.backupDestinations().map(\.id))
            let state = try await backups.addFolder(path: disk.path, name: disk.lastPathComponent)
            return try #require(state.destinations.map(\.id).first { !before.contains($0) })
        }

        var root: URL { library.folder(.cache).deletingLastPathComponent() }

        var database: SQLite {
            get throws {
                let database = try SQLite(path: library.folder(.database).appending(path: CoreDatabase.fileName).path)
                try database.execute("PRAGMA foreign_keys = ON")  // 和 himind 自己打开时一样：一行删了，在哪几个备份位置里跟着删
                return database
            }
        }

        /// 存一条收藏：几个文件都下好了，原始数据、内容.md 也有。回它的编号
        @discardableResult func save(_ name: String, _ files: [String], bytes: Int = 3000) async throws -> Int64 {
            let database = try database
            let folder = "收藏/X/@tester/\(name)"
            let at = CoreDatabase.timestamp(clock.now)
            try database.execute("""
                INSERT INTO items (source, source_id, url, author_id, author_handle, published_at, saved_at, updated_at, folder, read_state, lead)
                VALUES ('x', ?, 'https://x.com/tester/status/1', 'u-tester', 'tester', '2026-10-22T08:00:00Z', ?, ?, ?, 'unread', ?)
                """, [.text(name), .text(at), .text(at), .text(folder), .text(name)])
            let id = try database.rows("SELECT id FROM items WHERE folder = ?", [.text(folder)])[0][0].integer!
            for file in files {
                try database.execute("INSERT INTO files (item_id, name, url, kind, listed, state, updated_at) VALUES (?, ?, ?, ?, 0, 'done', ?)",
                                     [.integer(id), .text((file as NSString).lastPathComponent), .text("https://example.com/\(name)/\(file)"),
                                      .text(file.hasPrefix("视频") ? "video" : "image"), .text(at)])
                try write("\(folder)/\(file)", bytes)
            }
            try Data("{\"编造的\": \"\(String(repeating: "x", count: 183))\"}".utf8).write(to: root.appending(path: "\(folder)/.原始数据.json"))
            try write("\(folder)/内容.md", 200)
            return id
        }

        func write(_ path: String, _ bytes: Int) throws {
            let file = root.appending(path: path)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data((0..<bytes).map { _ in UInt8.random(in: 0...255) }).write(to: file)
        }

        func delete(_ path: String) throws { try FileManager.default.removeItem(at: root.appending(path: path)) }

        func data(_ path: String) throws -> Data { try Data(contentsOf: root.appending(path: path)) }

        /// 记着的差异：「条 文件」→ 种类
        func differences() async throws -> [String: String] {
            Dictionary(uniqueKeysWithValues: try await library.differences().map { ("\(($0.folder as NSString).lastPathComponent) \($0.file)", $0.kind.rawValue) })
        }
    }

    static func mac(program: URL? = nil, root: URL? = nil) async throws -> Mac {
        let clock = Clock(), at = try root ?? BackupTests.temporary("资料库")
        if root == nil { try BlankLibrary.place(in: at) }
        let library = try Library(root: at, now: { clock.now })
        let secrets = MemorySecrets()
        try secrets.setKey(BackupTests.password, for: Backups.account)
        let backups = Backups(library: library, secrets: secrets, program: try program ?? BackupTests.restic(), machine: { .init(now: clock.now, idle: 0, onPower: true) })
        return Mac(clock: clock, library: library, backups: backups, secrets: secrets)
    }

    /// 那里的全部：时间、标签、里面的文件
    struct Version: Equatable { var id: String, time: String, tags: Set<String>, files: Set<String>
        var kept: Bool { tags.contains(Backups.keptTag) }
    }

    static func versions(_ disk: URL) async throws -> [Version] {
        let restic = Restic(program: try BackupTests.restic(), cache: try BackupTests.temporary("缓存"))
        let repository = disk.appending(path: BackupAPI.folderName).path
        let listed = try await restic.run(["snapshots"], repository: repository, password: BackupTests.password, keep: true)
        // 一趟列出全部几份里的：一份一份 ls，光核对密码每份就要半秒多
        struct Found: Decodable {
            struct Match: Decodable { var path: String, type: String }
            var matches: [Match]?, snapshot: String
        }
        let inside = try await restic.run(["find", "*"], repository: repository, password: BackupTests.password, keep: true)
        let files = try #require(inside.output.lazy.compactMap { try? JSONDecoder().decode([Found].self, from: Data($0.utf8)) }.first)
        return try #require(Restic.snapshots(listed.output)).sorted { ($0.date, $0.isKept ? 0 : 1) < ($1.date, $1.isKept ? 0 : 1) }.map { one in
            let matches = files.first { one.id.hasPrefix($0.snapshot) }?.matches ?? []
            return Version(id: one.id, time: one.time, tags: Set(one.tags ?? []), files: Set(matches.filter { $0.type == "file" }.map { String($0.path.dropFirst()) }))
        }
    }

    /// 造 32 个月的历史版本（时间往后写）：照清旧版本的规矩，现在这几份都该清掉
    static func history(_ mac: Mac, _ disk: URL) async throws {
        let restic = Restic(program: try BackupTests.restic(), cache: try BackupTests.temporary("缓存"))
        let tag = try await mac.backups.ownTag()
        let stamp = DateFormatter()
        stamp.dateFormat = "yyyy-MM-dd HH:mm:ss"
        for month in 1...32 {
            // 这台以后备份的：带着是哪台写的（备份整理第 02 张），清旧版本时和原来那几份算一串
            let time = stamp.string(from: Date().addingTimeInterval(Double(month) * 31 * 86_400))
            let arguments = ["backup", ".", "--host", Backups.host, "--tag", "himind", "--tag", tag, "--tag", mac.backups.mac.tag, "--time", time,
                             "--exclude", "数据库", "--exclude", "缓存"]
            let repository = disk.appending(path: BackupAPI.folderName).path
            let done = try await restic.run(arguments, repository: repository, password: BackupTests.password, in: mac.root)
            try #require(done.code == 0, "\(done.said)")
        }
    }

    /// 从 time 那一份留存版本里取回一个文件
    static func fetch(_ path: String, time: String, _ disk: URL) async throws -> Data? {
        guard let version = try await versions(disk).first(where: { $0.kept && $0.time == time }) else { return nil }
        let target = try BackupTests.temporary("取回")
        let restic = Restic(program: try BackupTests.restic(), cache: try BackupTests.temporary("缓存"))
        let done = try await restic.run(["restore", version.id, "--target", target.path, "--include", Backups.escaped("/" + path)],
                                        repository: disk.appending(path: BackupAPI.folderName).path, password: BackupTests.password)
        #expect(done.code == 0)
        return try? Data(contentsOf: target.appending(path: path))
    }

    @Test("各归哪一类：删已下载的、关掉来源并删除、彻底删除是「仅在备份」；访达里删、文件变了、原始数据没了是「本机异常」；重新下过、重新排过、内容.md 不算")
    func kinds() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await Self.mac()
        let id = try await mac.add(disk)
        let single = try await mac.save("单独删", ["图片/1.webp", "图片/2.webp"])
        let purged = try await mac.save("彻底删除", ["图片/1.webp", "视频/2.mp4"], bytes: 4000)
        try await mac.save("访达里删", ["图片/1.webp", "图片/2.webp"])
        try await mac.save("文件变了", ["图片/1.webp"])
        let better = try await mac.save("重新下过", ["图片/1.webp"])
        let renumbered = try await mac.save("重新排过", ["图片/1.webp", "图片/2.webp"])
        try await mac.save("原始数据没了", ["图片/1.webp"])
        try await mac.save("手改过", ["图片/1.webp"])
        try await mac.save("关掉来源", ["视频/1.mp4"])
        try await mac.backUp()
        #expect(try await mac.library.differences().isEmpty)
        #expect(try await Self.versions(disk).count == 1, "没有不同：不建留存版本")

        let lost = try mac.data("收藏/X/@tester/单独删/图片/1.webp")
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [single], file: "1.webp"))
        _ = try await mac.library.trash(TrashAPI.Trash(ids: [purged], trashed: true))
        _ = try await mac.library.purge(TrashAPI.Purge(ids: [purged]))
        try mac.delete("收藏/X/@tester/访达里删/图片/2.webp")
        try mac.write("收藏/X/@tester/文件变了/图片/1.webp", 3000)
        try mac.write("收藏/X/@tester/重新下过/图片/1.webp", 5000)
        try mac.delete("收藏/X/@tester/重新排过/图片/1.webp")
        try mac.delete("收藏/X/@tester/原始数据没了/.原始数据.json")
        try mac.write("收藏/X/@tester/手改过/内容.md", 300)
        let database = try mac.database
        let now = SQLite.Value.text(CoreDatabase.timestamp(mac.clock.now))
        try database.execute("UPDATE files SET updated_at = ? WHERE item_id = ?", [now, .integer(better)])
        try database.execute("DELETE FROM files WHERE item_id = ? AND name = '1.webp'", [.integer(renumbered)])
        _ = try await mac.library.removeDownloaded(.init(videos: ["x"]), singles: true)
        try await mac.backUp()

        let expected = ["单独删 图片/1.webp": "gone", "彻底删除 ": "purged", "访达里删 图片/2.webp": "missing", "文件变了 图片/1.webp": "damaged",
                        "原始数据没了 .原始数据.json": "missing", "关掉来源 视频/1.mp4": "gone"]
        #expect(try await mac.differences() == expected)
        let rows = try await mac.library.differences()
        let versions = try await Self.versions(disk)
        let first = try #require(versions.first { !$0.kept })
        #expect(rows.allSatisfy { $0.places == [id: first.time] }, "都记着最后有它的是哪一份")
        #expect(rows.first { $0.file == "图片/1.webp" && $0.folder.hasSuffix("单独删") }?.bytes == 3000)
        #expect(rows.first { $0.kind == .purged }?.bytes == 8400, "整条的大小是里面几个文件加起来")
        let kept = try #require(versions.first { $0.kept })
        #expect(versions.filter(\.kept).count == 1 && kept.time == first.time)
        let purgedFiles = ["图片/1.webp", "视频/2.mp4", ".原始数据.json", "内容.md"].map { "收藏/X/@tester/彻底删除/\($0)" }
        let others = expected.keys.filter { !$0.hasPrefix("彻底删除") }.map { "收藏/X/@tester/" + $0.replacingOccurrences(of: " ", with: "/") }
        #expect(kept.files == Set(purgedFiles + others), "只留要留的，不留数据库的快照：\(kept.files)")
        #expect(try await Self.fetch("收藏/X/@tester/单独删/图片/1.webp", time: first.time, disk) == lost)

        // 没有新的不同：不再建留存版本，历史版本里也看不到它
        try await mac.backUp()
        #expect(try await Self.versions(disk).filter(\.kept).count == 1)
        #expect(try await mac.backups.history(id: id).versions.count == 3)
        #expect(try await mac.differences() == expected)
        // 彻底删除时核心库的记录另存了一份
        let records = try database.rows("SELECT record FROM backup_differences WHERE kind = 'purged'")
        let record = try #require(records.first?[0].text)
        let saved = try JSONValue.parse(Data(record.utf8))
        #expect(saved["items"].array?.first?["source_id"].string == "彻底删除" && saved["files"].array?.count == 2)
        // 用户把误删的放回来了：下一次备份完就不算异常
        try mac.write("收藏/X/@tester/访达里删/图片/2.webp", 3000)
        try await mac.backUp()
        #expect(try await mac.differences() == expected.filter { !$0.key.hasPrefix("访达里删") })
        // 只剩留存版本时没有东西可还原：不能把它当成最近一份（它不带数据库的快照）
        let restic = Restic(program: try BackupTests.restic(), cache: try BackupTests.temporary("缓存"))
        let repository = disk.appending(path: BackupAPI.folderName).path
        _ = try await restic.run(["forget"] + (try await Self.versions(disk)).filter { !$0.kept }.map(\.id), repository: repository, password: BackupTests.password)
        let source = RestoreSource(record: .init(kind: .folder, location: repository), target: .init(repository: repository), place: nil, account: .init())
        await #expect(throws: BackupRemote.Invalid.self) { _ = try await mac.backups.latest(source, password: BackupTests.password) }
    }

    @Test("过了 25 个月清旧版本：只剩备份里有的还取得回来，逐字节一样；又下回来的跟着清掉")
    func survivesPruning() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await Self.mac()
        _ = try await mac.add(disk)
        let item = try await mac.save("一条", ["图片/1.webp"]), back = try await mac.save("下回来的", ["图片/1.webp"]), other = try await mac.save("又一条", ["图片/1.webp"])
        let last = try await mac.save("再一条", ["图片/1.webp"])
        let lost = try mac.data("收藏/X/@tester/一条/图片/1.webp")
        try await mac.backUp()
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item]))
        try await mac.backUp()
        let rows = try await mac.library.differences()
        let first = try #require(rows.first?.places.values.first)
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [back]))
        try await mac.backUp()
        // 同一个小时里有三份要留的：照清旧版本的规矩只会留最早和最晚的，中间那份会清掉
        for one in [other, last] {
            _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [one]))
            try await mac.backUp()
        }
        let later = try await mac.library.differences().compactMap { $0.places.values.first }.filter { $0 != first }.sorted().suffix(2)
        #expect(try await Self.versions(disk).filter(\.kept).count == 4)
        try mac.write("收藏/X/@tester/下回来的/图片/1.webp", 3000)
        try mac.database.execute("UPDATE files SET state = 'done' WHERE item_id = ?", [.integer(back)])

        try await Self.history(mac, disk)
        mac.clock.pass(days: 8)
        try await mac.backUp()
        let left = try await Self.versions(disk)
        #expect(!left.contains { !$0.kept && $0.time <= first }, "防检查空转：原来那几份真的清掉了")
        #expect(try await Self.fetch("收藏/X/@tester/一条/图片/1.webp", time: first, disk) == lost, "只剩备份里有的还在")
        #expect(left.filter(\.kept).map(\.time) == [first] + later, "又下回来的那份留存版本没人要了，跟着清掉")
        #expect(try await mac.differences() == ["一条 图片/1.webp": "gone", "又一条 图片/1.webp": "gone", "再一条 图片/1.webp": "gone"])
    }

    @Test("好几个备份位置：没连上的先不记，连上后补齐；撤销删除、又下回来的当场不算")
    func places() async throws {
        let near = try BackupTests.temporary("近"), far = try BackupTests.temporary("远")
        let mac = try await Self.mac()
        let a = try await mac.add(near), b = try await mac.add(far)
        let item = try await mac.save("一条", ["图片/1.webp"])
        try await mac.backUp()
        let removed = try await mac.library.removeMedia(MediaAPI.Target(ids: [item]))
        #expect(try await mac.differences() == ["一条 图片/1.webp": "gone"], "删的时候就记下了")
        #expect(try await mac.library.differences().first?.places == [:])
        try await mac.backUp(a)
        #expect(Set(try #require(try await mac.library.differences().first).places.keys) == [a])
        try await mac.backUp(b)
        #expect(Set(try #require(try await mac.library.differences().first).places.keys) == [a, b])
        _ = try await mac.library.undo(TrashAPI.Undo(undo: try #require(removed.undo)))
        #expect(try await mac.library.differences().isEmpty, "撤销了：当场不算")

        // 还没备份就删了的：两个位置都比过以后去掉
        let new = try await mac.save("没备份过", ["图片/1.webp"])
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [new]))
        try await mac.backUp(a)
        #expect(try await mac.differences() == ["没备份过 图片/1.webp": "gone"], "那边还没比过，先留着")
        try await mac.backUp(b)
        #expect(try await mac.library.differences().isEmpty)
        // 移除一个位置，它那边的账跟着去掉
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item]))
        try await mac.backUp()
        _ = try await mac.backups.remove(id: b)
        #expect(Set(try #require(try await mac.library.differences().first).places.keys) == [a])
    }

    @Test("升级以前删的、彻底删除的：头一回备份以后认得出是「仅在备份」，不当成异常；从哪一份里没的就留哪一份")
    func upgrade() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await Self.mac()
        let id = try await mac.add(disk)
        try await mac.save("早删的", ["图片/1.webp"])
        try await mac.save("早彻底删除", ["图片/1.webp"])
        try await mac.save("后删的", ["图片/1.webp"])
        try await mac.save("好好的", ["图片/1.webp"])
        try await mac.save("早换过", ["图片/1.webp"])
        try await mac.backUp()
        let database = try mac.database
        try mac.write("收藏/X/@tester/早换过/图片/1.webp", 3000)
        // 升级以前：没有记录，只有核心库里的状态
        try mac.delete("收藏/X/@tester/早删的/图片/1.webp")
        try mac.delete("收藏/X/@tester/早彻底删除")
        try database.script("""
            DELETE FROM files WHERE item_id = (SELECT id FROM items WHERE source_id = '早彻底删除'); DELETE FROM items WHERE source_id = '早彻底删除';
            UPDATE files SET state = 'remote' WHERE item_id = (SELECT id FROM items WHERE source_id = '早删的');
            """)
        try await mac.backUp()
        try mac.delete("收藏/X/@tester/后删的/图片/1.webp")
        try database.script("UPDATE files SET state = 'remote' WHERE item_id = (SELECT id FROM items WHERE source_id = '后删的')")
        try await mac.backUp()
        // 回到升级那一刻：什么都没记、没比过
        let restic = Restic(program: try BackupTests.restic(), cache: try BackupTests.temporary("缓存"))
        for one in try await Self.versions(disk) where one.kept {
            _ = try await restic.run(["forget", one.id], repository: disk.appending(path: BackupAPI.folderName).path, password: BackupTests.password)
        }
        try database.script("DELETE FROM backup_differences; DELETE FROM backup_kept; UPDATE backup_destinations SET compared = NULL, compared_at = NULL")
        try await mac.backUp()
        #expect(try await mac.differences() == ["早删的 图片/1.webp": "gone", "早彻底删除 ": "purged", "后删的 图片/1.webp": "gone"])
        let times = try await Self.versions(disk).filter { !$0.kept }.map(\.time)
        let rows = try await mac.library.differences()
        #expect(rows.allSatisfy { $0.places[id] == ($0.folder.hasSuffix("后删的") ? times[1] : times[0]) }, "\(rows) \(times)")
        #expect(try await Self.versions(disk).filter(\.kept).count == 2)
    }

    @Test("没比成：不清旧版本、不往后走，下回从原来那份接着比；建到一半的留存版本清掉")
    func failure() async throws {
        let disk = try BackupTests.temporary("T7")
        let tools = try BackupTests.temporary("工具")
        let program = tools.appending(path: "restic"), broken = tools.appending(path: "坏了")
        try "#!/bin/sh\n[ -e '\(broken.path)' ] && [ \"$1\" = \"$(cat '\(broken.path)')\" ] && { echo 假装出错 >&2; exit 1; }\n[ -e '\(broken.path)' ] && [ \"空$1\" = \"$(cat '\(broken.path)')\" ] && exit 0\nexec '\(try BackupTests.restic().path)' \"$@\"\n"
            .write(to: program, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: program.path)
        let mac = try await Self.mac(program: program)
        _ = try await mac.add(disk)
        let item = try await mac.save("一条", ["图片/1.webp"])
        for _ in 0..<2 { try await mac.backUp() }
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item]))
        mac.clock.pass(days: 8)
        for step in ["diff", "rewrite", "tag", "ls", "空ls"] {  // 空ls：留存版本里其实没有要留的那个文件
            try step.write(to: broken, atomically: true, encoding: .utf8)
            try await mac.backUp()
            #expect(try await mac.library.differences().first?.places == [:], "\(step) 没成")
            #expect(try await mac.library.backupDestinations().first?.prunedAt == nil, "没比成就不清旧版本（\(step)）")
        }
        #expect(try await Self.versions(disk).filter { !$0.kept && !$0.tags.contains("rewrite") }.count == 7)
        try FileManager.default.removeItem(at: broken)
        try await mac.backUp()
        #expect(try await mac.library.differences().first?.places.count == 1)
        #expect(try await mac.library.backupDestinations().first?.prunedAt != nil)
        let versions = try await Self.versions(disk)
        #expect(!versions.contains { $0.tags.contains("rewrite") })
        #expect(versions.contains { $0.kept && $0.files == ["收藏/X/@tester/一条/图片/1.webp"] })
    }

    @Test("移除这个位置又加回来、换 Mac 还原到旧一点的核心库：那里的留存版本认得回来，里面只剩备份里有的不会被清掉")
    func adopts() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await Self.mac()
        let id = try await mac.add(disk)
        let item = try await mac.save("一条", ["图片/1.webp"])
        let lost = try mac.data("收藏/X/@tester/一条/图片/1.webp")
        try await mac.backUp()
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item]))
        try await mac.backUp()
        let rows = try await mac.library.differences()
        let time = try #require(rows.first?.places[id])
        // 平常那一份已经过期清掉了，只剩留存版本；核心库里的账都没了
        let restic = Restic(program: try BackupTests.restic(), cache: try BackupTests.temporary("缓存"))
        let before = try await Self.versions(disk)
        let old = try #require(before.first { !$0.kept && $0.time == time })
        _ = try await restic.run(["forget", old.id], repository: disk.appending(path: BackupAPI.folderName).path, password: BackupTests.password)
        _ = try await mac.backups.remove(id: id)
        try mac.database.script("DELETE FROM backup_differences")
        let again = try await mac.add(disk)
        try await mac.backUp()
        #expect(try await mac.library.differences().first?.places == [again: time])
        mac.clock.pass(days: 8)
        try await mac.backUp()
        #expect(try await mac.library.backupDestinations().first?.prunedAt != nil)
        #expect(try await Self.fetch("收藏/X/@tester/一条/图片/1.webp", time: time, disk) == lost)
        #expect(try await Self.versions(disk).filter(\.kept).count == 1, "认下来就行，不另建一份")
    }

    @Test("另一台用同一个编号写过的：那边有、这边没有的收藏不当成这里删的，留存版本也不清")
    func stranger() async throws {
        let disk = try BackupTests.temporary("T7")
        let mine = try await Self.mac()
        _ = try await mine.add(disk)
        try await mine.save("这边的", ["图片/1.webp"])
        try await mine.backUp()
        let other = try await Self.mac()
        _ = try await other.library.id()
        try other.database.execute("UPDATE settings SET value = ? WHERE key = 'library_id'", [.text(try await mine.library.id())])
        _ = try await other.add(disk)
        let item = try await other.save("那边的", ["图片/1.webp"])
        try await other.backUp()
        _ = try await other.library.removeMedia(MediaAPI.Target(ids: [item]))
        try await other.backUp()
        mine.clock.pass(days: 8)
        try await mine.backUp()
        #expect(try await mine.library.differences().isEmpty)
        #expect(try await Self.versions(disk).filter { $0.files.contains("收藏/X/@tester/那边的/图片/1.webp") && $0.kept }.count == 1)
    }

    @Test("名字里有括号、星号、美元号、带音标的字：归得对、留得住")
    func names() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await Self.mac()
        _ = try await mac.add(disk)
        let names = ["[方括号] 100* $HOME 问?号", "がぎぐ café", "反\\斜杠"]
        var items: [Int64] = []
        for name in names { items.append(try await mac.save(name, ["图片/1.webp", "图片/2.webp"])) }
        try await mac.backUp()
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: Array(items.prefix(2)), file: nil))
        _ = try await mac.library.trash(TrashAPI.Trash(ids: [items[2]], trashed: true))
        _ = try await mac.library.purge(TrashAPI.Purge(ids: [items[2]]))
        try await mac.backUp()
        let rows = try await mac.library.differences()
        #expect(rows.count == 5 && rows.allSatisfy { $0.places.count == 1 && ($0.bytes ?? 0) > 0 }, "\(rows)")
        #expect(try await Self.versions(disk).first(where: \.kept)?.files.count == 8)
    }

    @Test("要留的太多：整个「收藏」留一份，照样不带数据库的快照")
    func many() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await Self.mac()
        _ = try await mac.add(disk)
        let item = try await mac.save("很多", (1...(Backups.maxKeptPaths + 1)).map { "图片/\($0).webp" }, bytes: 20)
        try await mac.backUp()
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item]))
        try await mac.backUp()
        let versions = try await Self.versions(disk)
        let kept = try #require(versions.first { $0.kept })
        #expect(kept.files.count == Backups.maxKeptPaths + 3 && !kept.files.contains { $0.hasPrefix(Library.backupSnapshot) })
        #expect(try await mac.library.differences().allSatisfy { $0.places.count == 1 && $0.bytes == 20 })
    }

    @Test("归类以后、记下以前又变了的不记：又下回来了、收藏又回来了；收藏已经没了的异常也不记")
    func changedMeanwhile() async throws {
        let mac = try await Self.mac()
        let id = try await mac.add(try BackupTests.temporary("T7"))
        try await mac.save("一条", ["图片/1.webp"])
        let folder = "收藏/X/@tester/一条", path = "/收藏/X/@tester/一条/图片/1.webp"
        let file = BackupCompare.Place(folder: folder, file: "图片/1.webp"), url = "https://example.com/一条/图片/1.webp"
        let snapshot = Restic.Snapshot(time: "2026-12-01T05:00:00Z", id: "s", tags: [])
        let record = { (found: BackupCompare.Found) in
            try await mac.library.recordCompared(destination: id, snapshot: snapshot, found: [found], bytes: [found.path: 1], healed: [], kept: [])
        }
        try await record(.init(place: file, kind: .gone, url: url, path: path, from: snapshot.time))
        try await record(.init(place: file, kind: .gone, path: path, from: snapshot.time))
        try await record(.init(place: .init(folder: folder, file: ""), kind: .purged, path: "/" + folder, from: snapshot.time))
        #expect(try await mac.library.differences().isEmpty)
        try mac.database.execute("UPDATE files SET state = 'remote'")
        try await record(.init(place: file, kind: .gone, url: url, path: path, from: snapshot.time))
        #expect(try await mac.differences() == ["一条 图片/1.webp": "gone"], "防检查空转：真没下回来的记得上")
        try mac.database.script("DELETE FROM backup_differences; DELETE FROM files; DELETE FROM items")
        try await record(.init(place: file, kind: .missing, url: url, path: path, from: snapshot.time))
        #expect(try await mac.library.differences().isEmpty)
    }

    @Test("升级前的几份还没认领成：这回不算比过，认领以后照样看得到它们")
    func unclaimed() async throws {
        let disk = try BackupTests.temporary("T7")
        let tools = try BackupTests.temporary("工具")
        let program = tools.appending(path: "restic"), broken = tools.appending(path: "坏了")
        try "#!/bin/sh\n[ -e '\(broken.path)' ] && [ \"$1\" = tag ] && { echo 假装出错 >&2; exit 1; }\nexec '\(try BackupTests.restic().path)' \"$@\"\n"
            .write(to: program, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: program.path)
        let mac = try await Self.mac(program: program)
        _ = try await mac.add(disk)
        let item = try await mac.save("一条", ["图片/1.webp"])
        try await mac.backUp()
        // 回到升级以前：那一份没有资料库编号、核心库里什么都没记
        let restic = Restic(program: try BackupTests.restic(), cache: try BackupTests.temporary("缓存"))
        _ = try await restic.run(["tag", "--set", "himind"], repository: disk.appending(path: BackupAPI.folderName).path, password: BackupTests.password)
        try mac.database.script("UPDATE backup_destinations SET unclaimed = 1, compared = NULL, compared_at = NULL")
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item]))
        try "".write(to: broken, atomically: true, encoding: .utf8)
        try await mac.backUp()
        #expect(try await mac.library.backupDestinations().first?.unclaimed == true, "防检查空转")
        #expect(try await mac.library.differences().first?.places == [:])
        try FileManager.default.removeItem(at: broken)
        try await mac.backUp()
        #expect(try await mac.library.differences().first?.places.count == 1)
    }

    @Test("没有备份位置时不记；彻底删除、备份里还有的文件夹，新存的不再用同一个")
    func records() async throws {
        let mac = try await Self.mac()
        let item = try await mac.save("一条", ["图片/1.webp"])
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item]))
        _ = try await mac.library.trash(TrashAPI.Trash(ids: [item], trashed: true))
        _ = try await mac.library.purge(TrashAPI.Purge(ids: [item]))
        #expect(try await mac.library.differences().isEmpty)
        _ = try await mac.add(try BackupTests.temporary("T7"))
        let other = try await mac.save("另一条", ["图片/1.webp"])
        _ = try await mac.library.trash(TrashAPI.Trash(ids: [other], trashed: true))
        _ = try await mac.library.purge(TrashAPI.Purge(ids: [other]))
        #expect(try await mac.differences() == ["另一条 ": "purged"])
        #expect(try CoreDatabase(path: mac.root.appending(path: "数据库/核心库.sqlite").path).folderIsTaken("收藏/X/@tester/另一条"))
        #expect(try !CoreDatabase(path: mac.root.appending(path: "数据库/核心库.sqlite").path).folderIsTaken("收藏/X/@tester/一条"))
    }
}
