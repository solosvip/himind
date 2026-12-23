import Foundation
import Shared
import Testing
@testable import Agent

// 从备份删除碰到难办的（备份整理第 06 张）：前面没做成的不删，半路停下的接得上、撤得了的撤得了，删不掉的如实说，没连上的等连上。顺的在 TidyEraseTests。
@Suite struct TidyEraseTroubleTests: TidyTesting {
    /// 一条收藏的图和视频备份过几回、删了、比过了
    private func ready(_ tool: Tool? = nil, names: [String] = ["一条"]) async throws -> (disk: URL, mac: D.Mac, items: [Int64]) {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac(program: tool?.program)
        _ = try await mac.add(disk)
        var items: [Int64] = []
        for name in names { items.append(try await mac.save(name, ["图片/1.webp", "视频/2.mp4"])) }
        try await mac.save("别的", ["图片/1.webp"])
        for _ in 0..<2 { try await mac.backUp() }
        for item in items { _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item])) }
        try await mac.backUp()
        return (disk, mac, items)
    }

    private func gone(_ disk: URL, _ name: String = "一条") async throws -> Bool {
        try await left(disk, name).allSatisfy { !$0.contains("图片/1.webp") && !$0.contains("视频/2.mp4") }
    }

    private func has(_ disk: URL, _ name: String = "一条") async throws -> Int {
        try await left(disk, name).filter { $0.contains("图片/1.webp") && $0.contains("视频/2.mp4") }.count
    }

    /// 等 restic 走到这一步
    private func reach(_ tool: Tool, _ step: String, _ times: Int = 1) async throws {
        for _ in Patience() { guard tool.count(step) < times else { break }; try await Task.sleep(for: .milliseconds(25)) }
        try #require(tool.count(step) >= times)
    }

    @Test("备份没成、有文件没读出来、没比成差异：不删，写明原因；过一小时自己再来，成了就删")
    func needsBackup() async throws {
        let tool = try Tool()
        let (disk, mac, _) = try await ready(tool)
        try await decide(mac, [(.only, Self.folder("一条"), .delete)])
        // 备份出错
        try tool.set(tool.broken, "backup")
        _ = try await mac.backups.eraseNow([Self.folder("一条")])
        await mac.backups.finish()
        #expect(try await has(disk) == 3)
        #expect(try await counts(mac)?.eraseMessage == "「T7」：备份未成功，暂不从备份删除")
        #expect(try await !mac.backups.continueTidy(), "每回都要先备份：不一分钟一回地来")
        // 有文件没读出来
        try tool.set(tool.broken, nil)
        let locked = mac.root.appending(path: "\(Self.folder("别的"))/内容.md")
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: locked.path)
        mac.clock.pass(days: 0.05)
        #expect(try await mac.backups.continueTidy())
        await mac.backups.finish()
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: locked.path)
        #expect(try await has(disk) == 3)
        #expect(try await counts(mac)?.eraseMessage == "「T7」：备份时有文件未能读取，暂不从备份删除")
        // 没比成差异
        try tool.set(tool.broken, "diff")
        mac.clock.pass(days: 0.05)
        #expect(try await mac.backups.continueTidy())
        await mac.backups.finish()
        #expect(try await has(disk) == 3)
        #expect(try await counts(mac)?.eraseMessage == "「T7」：未能比较备份与本机，暂不从备份删除")
        #expect(tool.count("rewrite") == 1, "只有比差异时建留存版本的那一回")
        // 都好了
        try tool.set(tool.broken, nil)
        mac.clock.pass(days: 0.05)
        #expect(try await mac.backups.continueTidy())
        await mac.backups.finish()
        #expect(try await gone(disk))
        #expect(try await counts(mac) == nil)
        try await intact(disk)
    }

    @Test("还有没恢复成的：不删，也不为它白备份一回；改了主意就删")
    func needsRestore() async throws {
        let (disk, mac, _) = try await ready(names: ["一条", "要恢复"])
        try mac.database.execute("UPDATE backup_differences SET bytes = 9 WHERE folder = ?", [.text(Self.folder("要恢复"))])
        try await decide(mac, [(.only, Self.folder("要恢复"), .restore), (.only, Self.folder("一条"), .delete)])
        #expect(try await counts(mac)?.failed == 1)
        let at = try await mac.library.backupDestinations().first?.lastAt
        _ = try await mac.backups.eraseNow([Self.folder("一条")])
        await mac.backups.finish()
        #expect(try await has(disk) == 3)
        #expect(try await counts(mac)?.eraseMessage == "「T7」：有 1 条收藏尚未恢复，恢复完成后再删除")
        #expect(try await mac.library.backupDestinations().first?.lastAt == at)
        // 平常那一回备份里也不删
        try await mac.backUp()
        #expect(try await has(disk) == 3)
        try await decide(mac, [(.only, Self.folder("要恢复"), .keep)])
        _ = try await mac.backups.eraseNow([Self.folder("一条")])
        await mac.backups.finish()
        #expect(try await gone(disk))
        #expect(try await has(disk, "要恢复") == 3)
    }

    @Test("恢复和删除一起定：先恢复，接着备份，最后删除，一回做完")
    func together() async throws {
        let tool = try Tool()
        let (disk, mac, items) = try await ready(tool, names: ["一条", "要恢复"])
        try await decide(mac, [(.only, Self.folder("一条"), .delete)])
        _ = try await mac.library.eraseNow([Self.folder("一条")])
        let before = ((try? String(contentsOf: tool.calls, encoding: .utf8)) ?? "").split(separator: "\n").count
        try await decide(mac, [(.only, Self.folder("要恢复"), .restore)])
        let steps = ((try? String(contentsOf: tool.calls, encoding: .utf8)) ?? "").split(separator: "\n").dropFirst(before).map(String.init).filter { ["restore", "backup", "rewrite", "prune"].contains($0) }
        #expect(steps.first == "restore" && steps.dropFirst().first == "backup" && steps.last == "prune", "\(steps)")
        #expect(try states(mac, items[1]) == ["1.webp done 1", "2.mp4 done 1"])
        #expect(try await gone(disk))
        #expect(try await counts(mac) == nil)
    }

    @Test("改普通的几份时停下（退后台）：留存版本里还在，改主意恢复得回来；接着删完，没有多出来的份")
    func stopped() async throws {
        let tool = try Tool()
        let (disk, mac, items) = try await ready(tool)
        let versions = try await D.versions(disk)
        try tool.set(tool.waiting, "rewrite 2")  // 第 1 回是比差异时建留存版本
        try await decide(mac, [(.only, Self.folder("一条"), .delete)])
        _ = try await mac.backups.eraseNow([Self.folder("一条")])
        try await reach(tool, "rewrite", 2)
        let state = try await mac.backups.state()
        #expect(state.running?.phase == .erase && state.tidy?.deleting == 1, "\(state)")
        // 正在删的不许改，别的照旧；备份、演练、换密码、移除都等它
        await refused("此收藏正在从备份删除，请在删除完成后再试") { _ = try await mac.backups.decide([(.only, Self.folder("一条"), nil)]) }
        _ = try await mac.backups.decide([(.only, Self.folder("没有这一条"), .keep)])
        await refused("正在备份，请在备份完成后再演练") { _ = try await mac.backups.startDrill(id: "没有") }
        #expect(try await !mac.backups.continueTidy())
        await mac.backups.stop()
        await mac.backups.finish()
        try tool.set(tool.waiting, nil)
        #expect(try await D.versions(disk).filter { !$0.kept }.dropLast().map { $0.files.sorted() } == versions.filter { !$0.kept }.map { $0.files.sorted() })
        #expect(try await counts(mac)?.deleting == 1)
        #expect(leftovers(mac).isEmpty)
        // 普通的改完、还没动留存版本时停下
        // 留存版本还没动：还能改主意（改回没决定，再选删除、立即删除）
        _ = try await mac.backups.decide([(.only, Self.folder("一条"), nil)])
        try await decide(mac, [(.only, Self.folder("一条"), .delete)])
        try tool.set(tool.waiting, "rewrite 4")
        _ = try await mac.backups.eraseNow([Self.folder("一条")])
        try await reach(tool, "rewrite", 4)
        await mac.backups.stop()
        await mac.backups.finish()
        try tool.set(tool.waiting, nil)
        #expect(try await left(disk, "一条").filter { $0.contains("图片/1.webp") }.count == 1, "只剩留存版本里那份")
        await refused("已开始从备份删除，无法撤销") { _ = try await mac.backups.decide([(.only, Self.folder("一条"), .restore)]) }
        // 期限改了也接着删完：已经开始的
        try mac.database.execute("UPDATE backup_differences SET due = '2099-01-01T00:00:00Z'")
        #expect(try await mac.backups.continueTidy())
        await mac.backups.finish()
        #expect(try await gone(disk))
        #expect(try await counts(mac) == nil)
        let times = try await D.versions(disk).map(\.time)
        #expect(Set(times).count == times.count && times.count == 6, "原来 3 份，三回各先备份了一回：\(times)")
        try await intact(disk)
        #expect(try states(mac, items[0]) == ["1.webp remote 0", "2.mp4 remote 0"])
    }

    @Test("改普通的几份时停下，改主意恢复：从留存版本取回来，逐字节一样")
    func undone() async throws {
        let tool = try Tool()
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac(program: tool.program)
        _ = try await mac.add(disk)
        let item = try await mac.save("一条", ["图片/1.webp", "视频/2.mp4"])
        let before = try ["图片/1.webp", "视频/2.mp4"].map { try mac.data("\(Self.folder("一条"))/\($0)") }
        for _ in 0..<2 { try await mac.backUp() }
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item]))
        try await mac.backUp()
        // 普通的那几份改完以后的那一步出错
        try tool.set(tool.broken, "rewrite 3")
        try await decide(mac, [(.only, Self.folder("一条"), .delete)])
        _ = try await mac.backups.eraseNow([Self.folder("一条")])
        await mac.backups.finish()
        #expect(try await counts(mac)?.eraseMessage == "「T7」：假装出错")
        #expect(try await left(disk, "一条").filter { $0.contains("图片/1.webp") }.count == 1)
        // 留存版本还没真改：当成没开始
        try mac.database.execute("UPDATE backup_places SET erasing = 0")
        try tool.set(tool.broken, nil)
        try await decide(mac, [(.only, Self.folder("一条"), .restore)])
        #expect(try ["图片/1.webp", "视频/2.mp4"].map { try mac.data("\(Self.folder("一条"))/\($0)") } == before)
        #expect(try await counts(mac) == nil)
    }

    @Test("断电、强行杀掉：锁着的先放掉，当回就从备份删除、清旧版本；新的写好、旧的没去掉的那份先去掉再重来")
    func crashed() async throws {
        let tool = try Tool()
        let (disk, mac, _) = try await ready(tool)
        let repository = disk.appending(path: BackupAPI.folderName).path
        let restic = Restic(program: try BackupTests.restic(), cache: try BackupTests.temporary("缓存"))
        // 像改到一半被杀掉：新的那份写好了（少一个不相干的文件，看得出后来用的是旧的那份重做的），旧的还在
        let all = try #require(Restic.snapshots(try await restic.run(["snapshots"], repository: repository, password: BackupTests.password, keep: true).output))
        let old = try #require(all.filter(\.isOrdinary).first)
        let snapshots = disk.appending(path: "\(BackupAPI.folderName)/snapshots")
        let saved = try Data(contentsOf: snapshots.appending(path: old.id))
        let rewritten = try await restic.run(["rewrite", "--forget", "--exclude", "/" + Self.folder("别的"), old.id], repository: repository, password: BackupTests.password)
        try #require(rewritten.code == 0)
        try saved.write(to: snapshots.appending(path: old.id))
        #expect(try await D.versions(disk).filter { $0.time == old.time && !$0.kept }.count == 2, "（检查自己的准备）")
        // 被杀掉的那回还留着独占的锁：趁 prune 拿着锁时把锁拷下来，它做完以后放回去
        let locks = disk.appending(path: "\(BackupAPI.folderName)/locks")
        let killed = Process()
        killed.executableURL = try BackupTests.restic()
        killed.arguments = ["prune", "--repo", repository, "--no-cache"]
        killed.environment = ["RESTIC_PASSWORD": BackupTests.password, "HOME": NSHomeDirectory(), "PATH": "/usr/bin:/bin"]
        killed.standardOutput = FileHandle.nullDevice
        try killed.run()
        var held: [(String, Data)] = []
        while held.isEmpty, killed.isRunning {
            // 只拷写好的锁：restic 先写成「编号-tmp-…」再改名，拷到临时的那个放回去它不认，等于没有锁、什么都没查到
            for name in (try? FileManager.default.contentsOfDirectory(atPath: locks.path)) ?? [] where name.count == 64 {
                if let data = try? Data(contentsOf: locks.appending(path: name)) { held.append((name, data)) }
            }
            try await Task.sleep(for: .milliseconds(1))
        }
        // 不用 waitUntilExit：上面 await 过，这里多半换了一条线程，它在这条线程上等「退出了」的消息，可能永远等不到（待定 80，本机卡过 40 分钟）
        while killed.isRunning { try await Task.sleep(for: .milliseconds(10)) }
        try #require(!held.isEmpty, "（检查自己的准备：没拷到锁）")
        for (name, data) in held { try data.write(to: locks.appending(path: name)) }
        let released = tool.count("unlock")
        try await erase(mac, ["一条"])
        #expect(tool.count("unlock") == released + 1, "真碰上了锁、放掉了一回")
        #expect(try await gone(disk), "防：备份成了，这一回却不从备份删除")
        let same = try await D.versions(disk).filter { $0.time == old.time && !$0.kept }
        #expect(same.count == 1 && same[0].files.contains("\(Self.folder("别的"))/图片/1.webp"), "防：留下的是改到一半的那份，里面少了不该少的")
        // 又留下一把旧锁，这回正好满一周：清旧版本照做
        #expect(try await mac.library.backupDestinations().first?.prunedAt == nil)
        for (name, data) in held { try data.write(to: locks.appending(path: name)) }
        mac.clock.pass(days: 8)
        try await mac.backUp()
        #expect(tool.count("unlock") == released + 2)
        #expect(try await mac.library.backupDestinations().first?.prunedAt != nil, "防：备份成了，这一回却不清旧版本")
        try await intact(disk)
    }

    @Test("数据删不掉（防删除、硬盘锁住）：restic 说成了也不算，如实说、账不改；能删了接着删掉")
    func undeletable() async throws {
        let (disk, mac, _) = try await ready()
        func lock(_ folder: String, _ on: Bool) throws {
            let change = Process()
            change.executableURL = URL(filePath: "/usr/bin/chflags")
            change.arguments = ["-R", on ? "uchg" : "nouchg"] + ((FileManager.default.enumerator(at: disk.appending(path: "\(BackupAPI.folderName)/\(folder)"), includingPropertiesForKeys: nil)?.allObjects as? [URL]) ?? [])
                .filter { !$0.hasDirectoryPath }.map(\.path)
            try change.run()
            change.waitUntilExit()
        }
        try await decide(mac, [(.only, Self.folder("一条"), .delete)])
        try lock("snapshots", true)
        let count = try await D.versions(disk).count
        for round in 1...3 {
            _ = try await mac.backups.eraseNow([Self.folder("一条")])
            await mac.backups.finish()
            #expect(try await counts(mac)?.eraseMessage == "「T7」：此位置不允许删除文件，可能已开启防删除保护")
            #expect(try await D.versions(disk).count <= count + round + 1, "每回只多先备份的那一份，不越攒越多")
        }
        #expect(try await has(disk) == 3)
        try lock("snapshots", false)
        try lock("data", true)
        _ = try await mac.backups.eraseNow([Self.folder("一条")])
        await mac.backups.finish()
        #expect(try await counts(mac)?.eraseMessage == "「T7」：此位置不允许删除文件，可能已开启防删除保护")
        #expect(try await counts(mac)?.deleting == 1, "防：数据还在，却说删了")
        #expect(try await mac.backups.state().destinations.first?.erased == nil)
        try lock("data", false)
        _ = try await mac.backups.eraseNow([Self.folder("一条")])
        await mac.backups.finish()
        #expect(try await gone(disk))
        #expect(try await counts(mac) == nil)
        #expect(try await mac.backups.state().destinations.first?.erased?.files == 2)
        try await intact(disk)
    }

    @Test("restic 说改好了、其实没改：核对得出来，账不改")
    func verified() async throws {
        let tool = try Tool()
        let (disk, mac, _) = try await ready(tool)
        try await decide(mac, [(.only, Self.folder("一条"), .delete)])
        try tool.set(tool.idle, "rewrite")
        _ = try await mac.backups.eraseNow([Self.folder("一条")])
        await mac.backups.finish()
        #expect(try await counts(mac)?.eraseMessage == "「T7」：核对未通过，仍有 4 个文件在备份中")
        #expect(try await has(disk) == 3)
        #expect(tool.count("prune") == 0)
        #expect(try await counts(mac)?.deleting == 1)
        // 列不出来也不算核对过
        try tool.set(tool.idle, nil)
        try tool.set(tool.broken, "ls")
        _ = try await mac.backups.eraseNow([Self.folder("一条")])
        await mac.backups.finish()
        #expect(try await counts(mac)?.eraseMessage?.contains("未能核对是否已删除") == true)
        try tool.set(tool.broken, nil)
        _ = try await mac.backups.eraseNow([Self.folder("一条")])
        await mac.backups.finish()
        #expect(try await gone(disk))
        #expect(try await counts(mac) == nil)
    }

    @Test("一回删除少叫几次 restic 列旧版本：比差异时列的那份删除接着用，核对时列的那份清留存版本接着用；核对照旧另列（待定第 82 张）")
    func fewerLists() async throws {
        let tool = try Tool()
        let (disk, mac, _) = try await ready(tool)
        try await decide(mac, [(.only, Self.folder("一条"), .delete)])
        let before = (lists: tool.count("snapshots"), backups: tool.count("backup"))
        _ = try await mac.backups.eraseNow([Self.folder("一条")])
        await mac.backups.finish()
        #expect(try await gone(disk))
        #expect(try await counts(mac) == nil)
        #expect(tool.count("backup") - before.backups == 1, "检查自己的准备：这一回先备份了一份")
        // 备份前看一眼另一台 Mac 在不在写一回（备份整理第 02 张）、比差异前列一回、核对时另列一回；删除前、清没人要的留存版本前不再列（改前是 4 回）
        #expect(tool.count("snapshots") - before.lists == 3, "实际 \(tool.count("snapshots") - before.lists) 回")
        try await intact(disk)
    }

    @Test("两个备份位置，一个没连上：连着的先删；没连上的连上了自己删，不用再定一回")
    func unplugged() async throws {
        let disks = [try BackupTests.temporary("T7"), try BackupTests.temporary("T8")]
        let mac = try await D.mac()
        for disk in disks { _ = try await mac.add(disk) }
        let item = try await mac.save("一条", ["图片/1.webp", "视频/2.mp4"])
        try await mac.backUp()
        let away = disks[1].deletingLastPathComponent().appending(path: "拔了")
        try FileManager.default.moveItem(at: disks[1], to: away)
        // T8 拔着的时候删的：那里还没比过
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item]))
        try await mac.backUp(ok: false)
        try await erase(mac, ["一条"])
        try await mac.backUp(ok: false)
        #expect(try await counts(mac)?.eraseMessage == nil, "没连上不是没做成")
        #expect(try await gone(disks[0]))
        #expect(try await counts(mac)?.deleting == 1, "还有一个位置没删，留着这一条")
        #expect(try await mac.library.tidyList(.only).first?.choice == .delete)
        #expect(try await !mac.backups.continueTidy(), "连着的已经删完了")
        try FileManager.default.moveItem(at: away, to: disks[1])
        try await mac.backUp()
        #expect(try await gone(disks[1]), "连上以后备份的那一回里就删了")
        #expect(try await counts(mac) == nil)
        for disk in disks { try await intact(disk) }
        // 两边都比过了、到期时 T8 拔着：T7 照删，T8 不算没做成，连上了再删
        let other = try await mac.save("另一条", ["图片/1.webp", "视频/2.mp4"])
        try await mac.backUp()
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [other]))
        try await mac.backUp()
        try FileManager.default.moveItem(at: disks[1], to: away)
        try await erase(mac, ["另一条"])
        try await mac.backUp(ok: false)
        #expect(try await counts(mac)?.eraseMessage == nil, "没连上不是没做成")
        #expect(try await gone(disks[0], "另一条"))
        try FileManager.default.moveItem(at: away, to: disks[1])
        try await mac.backUp()
        #expect(try await gone(disks[1], "另一条"))
        #expect(try await counts(mac) == nil)
    }

    @Test("一个位置删不成，另一个照样删；没删成的那个另记原因，过一会儿再来")
    func partly() async throws {
        let tool = try Tool()
        let disks = [try BackupTests.temporary("T7"), try BackupTests.temporary("T8")]
        let mac = try await D.mac(program: tool.program)
        for disk in disks { _ = try await mac.add(disk) }
        let item = try await mac.save("一条", ["图片/1.webp", "视频/2.mp4"])
        try await mac.backUp()
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item]))
        try await mac.backUp()
        try tool.set(tool.broken, "rewrite 3")  // 前两回是两个位置比差异时建留存版本；第 3 回是 T7 删
        try await erase(mac, ["一条"])
        #expect(try await !gone(disks[0]))
        #expect(try await gone(disks[1]))
        #expect(try await counts(mac)?.eraseMessage == "「T7」：假装出错", "防：后一个删成了，把前一个没删成的原因冲掉")
        try tool.set(tool.broken, nil)
        #expect(try await !mac.backups.continueTidy())
        mac.clock.pass(days: 0.05)
        #expect(try await mac.backups.continueTidy())
        await mac.backups.finish()
        #expect(try await gone(disks[0]))
        #expect(try await counts(mac) == nil)
    }

    @Test("正在从备份还原、没设密码：不删；改了密码、位置还是旧密码的照样删得了")
    func passwords() async throws {
        let tool = try Tool()
        let (disk, mac, _) = try await ready(tool)
        try await decide(mac, [(.only, Self.folder("一条"), .delete)])
        _ = try await mac.library.eraseNow([Self.folder("一条")])
        try mac.secrets.removeKey(for: Backups.account)
        #expect(try await !mac.backups.continueTidy())
        try mac.secrets.setKey("编造的新密码 123", for: Backups.account)
        try mac.secrets.setKey(BackupTests.password, for: Backups.oldAccount(try await mac.library.backupDestinations()[0].id))
        // 那里换成新密码这一下没成：照旧密码备份，也照旧密码删
        try tool.set(tool.broken, "key")
        #expect(try await mac.backups.continueTidy())
        await mac.backups.finish()
        #expect(try await counts(mac) == nil)
        #expect(try await gone(disk))
        try tool.set(tool.broken, nil)
        try await mac.backUp()
        let restic = Restic(program: try BackupTests.restic(), cache: try BackupTests.temporary("缓存"))
        let listed = try await restic.run(["snapshots"], repository: disk.appending(path: BackupAPI.folderName).path, password: "编造的新密码 123", keep: true)
        #expect(listed.code == 0)
    }

    @Test("被别的程序锁着：说清楚，过一会儿再来；连得不稳、重试一回删掉了的，不当成不许删")
    func locked() async throws {
        let tool = try Tool()
        let (disk, mac, _) = try await ready(tool)
        try await decide(mac, [(.only, Self.folder("一条"), .delete)])
        try tool.set(tool.locked, "rewrite")
        _ = try await mac.backups.eraseNow([Self.folder("一条")])
        await mac.backups.finish()
        #expect(try await counts(mac)?.eraseMessage == "「T7」：此位置正被其他程序使用，稍后将再次尝试")
        #expect(try await has(disk) == 3)
        try tool.set(tool.locked, nil)
        try tool.set(tool.retried, "prune")
        _ = try await mac.backups.eraseNow([Self.folder("一条")])
        await mac.backups.finish()
        #expect(try await gone(disk))
        #expect(try await counts(mac) == nil)
    }

    @Test("设了仅在连接电源时备份：用着电池不自己开始删，用户点了立即删除才删")
    func battery() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        let backups = Backups(library: mac.library, secrets: mac.secrets, program: try BackupTests.restic(), machine: { .init(now: mac.clock.now, idle: 0, onPower: false) })
        _ = try await mac.add(disk)
        let item = try await mac.save("一条", ["图片/1.webp", "视频/2.mp4"])
        try await mac.backUp()
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item]))
        try await mac.backUp()
        var schedule = BackupAPI.Schedule.standard
        schedule.onlyOnPower = true
        _ = try await backups.setSchedule(schedule)
        _ = try await backups.decide([(.only, Self.folder("一条"), .delete)])
        mac.clock.pass(days: 8)
        #expect(try await !backups.continueTidy())
        _ = try await backups.eraseNow([Self.folder("一条")])
        await backups.finish()
        #expect(try await gone(disk))
        // 没设的，用着电池也自己删
        let other = try await mac.save("另一条", ["图片/1.webp", "视频/2.mp4"])
        try await mac.backUp()
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [other]))
        try await mac.backUp()
        schedule.onlyOnPower = false
        _ = try await backups.setSchedule(schedule)
        _ = try await backups.decide([(.only, Self.folder("另一条"), .delete)])
        mac.clock.pass(days: 8)
        #expect(try await backups.continueTidy())
        await backups.finish()
        #expect(try await gone(disk, "另一条"))
    }

    @Test("记决定和挑要删的撞在一起：等挑完再记，挑中的当场说不行")
    func racing() async throws {
        let tool = try Tool()
        let (disk, mac, _) = try await ready(tool, names: (1...12).map { "第\($0)条" })
        let names = (1...12).map { "第\($0)条" }
        try await decide(mac, names.map { (.only, Self.folder($0), .delete) })
        _ = try await mac.library.eraseNow(names.map(Self.folder))
        _ = try await mac.backups.start()
        // 删到一半以前一直改主意：说成了的一个都不能删，说不行的照定的删
        var undone: [String] = []
        for name in names {
            try await Task.sleep(for: .milliseconds(Int.random(in: 20...120)))
            do {
                _ = try await mac.backups.decide([(.only, Self.folder(name), nil)])
                undone.append(name)
            } catch { #expect((error as? Rejection)?.status == 409) }
        }
        await mac.backups.finish()
        for name in names {
            let still = try await has(disk, name) > 0
            #expect(still == undone.contains(name), "\(name)：\(undone)")
        }
    }
}
