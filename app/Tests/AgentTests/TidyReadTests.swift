import Foundation
import Shared
import Testing
@testable import Agent

// 从备份恢复拖进来的原件时，大文件在资料库外面读好再回来写（备份整理待定第 209、211 张）。restic 是真的。
@Suite struct TidyReadTests: TidyTesting {
    /// 这一处定成恢复（只记账，不叫后台去取），回它的编号
    private func chooseRestore(_ mac: D.Mac, _ kind: String) throws -> Int64 {
        let id = try #require(try mac.database.rows("SELECT id FROM backup_differences WHERE kind = ?", [.text(kind)]).first?[0].integer)
        try mac.database.execute("UPDATE backup_differences SET decision = 'restore' WHERE id = ?", [.integer(id)])
        return id
    }

    private func chosen(_ mac: D.Mac, _ id: Int64) throws -> String? {
        try mac.database.rows("SELECT decision FROM backup_differences WHERE id = ? AND problem IS NULL", [.integer(id)]).first?[0].text
    }

    /// 装样子的取回来：照现在本机这份（修改时间一起）拷到暂存处
    private func taken(_ source: URL) throws -> URL {
        let staged = try BackupTests.temporary("取回").appending(path: source.lastPathComponent)
        try FileManager.default.copyItem(at: source, to: staged)
        return staged
    }

    @Test("读过以后本机那份又变了：这一回不动它，下一回照新的办")
    func changedAfterRead() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        _ = try await mac.add(disk)
        let one = try await drag(mac, "笔记.md", Data("# 好的那一版\n".utf8))
        try await mac.backUp()
        let file = mac.root.appending(path: one.path)
        let staged = try taken(file)
        // 坏了：内容变了，修改时间没动
        let modified = try #require(try FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date)
        var broken = one.data
        broken[broken.count / 2] ^= 0xff
        try broken.write(to: file)
        try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: file.path)
        try await mac.backUp()
        let id = try chooseRestore(mac, "damaged")
        let reads = try await mac.library.readStaged([(id, staged)])
        let edited = Data("读过以后自己又改了".utf8)
        try edited.write(to: file)
        #expect(try await mac.library.putTaken([(id, staged)], reads: reads) == 0)
        #expect(try Data(contentsOf: file) == edited, "盖掉了刚改的")
        #expect(try chosen(mac, id) == "restore", "还要接着办")
    }

    @Test("整条恢复：读过以后又收进来一个一模一样的，这一回不放回；下一回认出来，说资料库中已有")
    func addedAfterRead() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        _ = try await mac.add(disk)
        let data = Data("# 删了又拖进来的\n".utf8)
        let one = try await drag(mac, "笔记.md", data)
        try await mac.backUp()
        let staged = try taken(mac.root.appending(path: one.folder))
        try await purge(mac, [one])
        try await mac.backUp()
        let id = try chooseRestore(mac, "purged")
        let reads = try await mac.library.readStaged([(id, staged)])
        _ = try await drag(mac, "又收一回.md", data)
        #expect(try await mac.library.putTaken([(id, staged)], reads: reads) == 0, "多放回了一条一样的")
        #expect(try chosen(mac, id) == "restore")
        #expect(try await mac.library.takeBack([(id, staged)]) == 0)
        #expect(try mac.database.rows("SELECT problem FROM backup_differences WHERE id = ?", [.integer(id)]).first?[0].text == "此收藏已重新收藏，资料库中已有")
    }

    @Test("按块比两个文件：一样的认得出；大小不一样、最后一个字节不一样、没有这个文件都算不一样")
    func comparesByChunk() throws {
        let folder = try BackupTests.temporary("比")
        let write = { (name: String, data: Data) throws -> URL in
            let file = folder.appending(path: name)
            try data.write(to: file)
            return file
        }
        // 跨三块：8 MB 一块
        var data = Data(repeating: 7, count: 20 << 20)
        let one = try write("一", data), same = try write("同", data), short = try write("短", data.dropLast())
        data[data.count - 1] = 8
        let other = try write("异", data), empty = try write("空", Data())
        #expect(FileContents.equal(one, same))
        #expect(!FileContents.equal(one, other))
        #expect(!FileContents.equal(one, short))
        #expect(!FileContents.equal(one, folder.appending(path: "没有")))
        #expect(!FileContents.equal(folder.appending(path: "没有"), folder.appending(path: "也没有")))
        #expect(FileContents.equal(empty, empty))
    }
}
