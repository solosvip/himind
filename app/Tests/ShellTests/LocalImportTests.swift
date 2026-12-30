import Foundation
import Shared
import Testing
@testable import Shell

// 拖进来的文件拷进资料库的暂存处（第 01 张，FileCopier、LocalImport）。
// 防：原来那个文件被改了或挪走了、点了取消或盘满了留个半截在资料库里、锁着的文件拷过去后台挪不动、收不了的混进去、
// 上回中途退出留下的半截越攒越多、后台没开时说成收好了。
@Suite struct LocalImportTests {
    private static func temporary() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "himind-import-test-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private static func write(_ folder: URL, _ name: String, bytes: Int = 9 << 20) throws -> URL {
        let file = folder.appending(path: name)
        var data = Data(count: bytes)
        for index in stride(from: 0, to: bytes, by: 4096) { data[index] = UInt8(truncatingIfNeeded: index >> 12) }
        try data.write(to: file)
        return file
    }

    private static func untouched(_ file: URL, _ before: Data, _ changed: Date?) throws {
        #expect(try Data(contentsOf: file) == before)
        #expect(try file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate == changed)
    }

    private static func changed(_ file: URL) -> Date? {
        (try? URL(filePath: file.path(percentEncoded: false)).resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
    }

    @Test("别的盘上的：一块一块拷、报到几成、和原来一样大一样内容，原来那个不动")
    func copies() throws {
        let folder = try Self.temporary()
        defer { try? FileManager.default.removeItem(at: folder) }
        let source = try Self.write(folder, "a.mp4")
        let before = try Data(contentsOf: source), when = Self.changed(source)
        var steps: [Double] = []
        let target = folder.appending(path: "b.mp4")
        let size = try FileCopier.copy(source, to: target, clone: { _, _ in false }, progress: { steps.append($0) })
        #expect(size == Int64(before.count))
        #expect(try Data(contentsOf: target) == before)
        #expect(steps.count == 3 && steps == steps.sorted() && steps.last == 1)
        try Self.untouched(source, before, when)
    }

    @Test("中途点了取消、盘快满了：半截删掉，原来那个不动")
    func interrupted() throws {
        let folder = try Self.temporary()
        defer { try? FileManager.default.removeItem(at: folder) }
        let source = try Self.write(folder, "a.mp4")
        let before = try Data(contentsOf: source), when = Self.changed(source)
        let target = folder.appending(path: "b.mp4")
        var stop = false
        #expect(throws: FileCopier.Failure.cancelled) {
            try FileCopier.copy(source, to: target, clone: { _, _ in false }, isCancelled: { stop }) { _ in stop = true }
        }
        #expect(!FileManager.default.fileExists(atPath: target.path))
        #expect(throws: FileCopier.Failure.full) {
            try FileCopier.copy(source, to: target, clone: { _, _ in false }, available: { _ in 100 })
        }
        #expect(!FileManager.default.fileExists(atPath: target.path))
        #expect(throws: FileCopier.Failure.unreadable) { try FileCopier.copy(folder.appending(path: "没有.mp4"), to: target) }
        try Self.untouched(source, before, when)
    }

    @Test("锁着的文件拷过来的那份不锁（后台要挪它）；拖进来的是替身的，拷它指着的那个")
    func lockedAndLinked() throws {
        let folder = try Self.temporary()
        defer {
            chflags(folder.appending(path: "锁着.mp4").path, 0)
            try? FileManager.default.removeItem(at: folder)
        }
        let source = try Self.write(folder, "锁着.mp4", bytes: 100)
        chflags(source.path, UInt32(UF_IMMUTABLE))
        let target = folder.appending(path: "b.mp4")
        _ = try FileCopier.copy(source, to: target)
        try FileManager.default.moveItem(at: target, to: folder.appending(path: "挪得动.mp4"))
        let link = folder.appending(path: "替身.mp4")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: source)
        _ = try FileCopier.copy(link, to: target)
        #expect(try FileManager.default.attributesOfItem(atPath: target.path)[.type] as? FileAttributeType == .typeRegular)
    }

    /// 一批收完时外框说了什么
    @MainActor
    private final class Heard {
        var messages: [[String: Any]] = []
        var added: [String: Any] { messages.last { $0["type"] as? String == "added" } ?? [:] }
        func names(_ key: String) -> [String] { (added[key] as? [[String: Any]])?.compactMap { $0["name"] as? String } ?? [] }
    }

    @MainActor
    private static func start(clone: @escaping @Sendable (URL, URL) -> Bool = { _, _ in false }) throws -> (LocalImport, FakeAgent, Heard, URL) {
        let folder = try temporary()
        let staging = folder.appending(path: "缓存/添加中", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        let agent = FakeAgent()
        agent.setKinds(.init(staging: staging.path, kinds: [.init(source: "video", label: "视频", name: "视频", extensions: ["mp4", "mov"])],
                             hints: ["doc": "老的 .doc 收不了"]))
        let heard = Heard()
        let importer = LocalImport(client: AgentClient(port: agent.port, configuration: agent.configuration), clone: clone) { heard.messages.append($0) }
        return (importer, agent, heard, folder)
    }

    private static func staged(_ folder: URL) -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: folder.appending(path: "缓存/添加中").path)) ?? []
    }

    @MainActor @Test("一批：收得了的拷进暂存处叫后台收，文件夹和别的类型说收不了；收完暂存处清空（上回留下的半截也清掉）")
    func batch() async throws {
        let (importer, agent, heard, folder) = try Self.start()
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder.appending(path: "缓存/添加中/上回的"), withIntermediateDirectories: true)
        let first = try Self.write(folder, "a.mp4"), second = try Self.write(folder, "b.MOV", bytes: 10)
        let zip = try Self.write(folder, "素材.zip", bytes: 3)
        let box = folder.appending(path: "文件夹.mp4")
        try FileManager.default.createDirectory(at: box, withIntermediateDirectories: true)
        importer.add([first, zip, second, box])
        await importer.running?.value
        #expect(agent.adds.map(\.bytes) == [Int64(9 << 20), 10])
        #expect(agent.adds.allSatisfy { $0.staged.split(separator: "/").count == 2 })
        #expect(heard.names("added") == ["a.mp4", "b.MOV"])
        #expect(heard.added["unsupported"] as? [String] == ["素材.zip", "文件夹.mp4"])
        #expect(heard.added["accepts"] as? [String] == ["视频"] && heard.added["cancelled"] as? Bool == false)
        let progress = heard.messages.filter { $0["type"] as? String == "adding" }
        // 只认拷到头那一下，它一定送得到；中间几下机器忙时会合成最后这一下（见下一条）
        #expect(progress.first?["total"] as? Int == 4 && progress.contains { $0["progress"] as? Double == 1 })
        #expect(Self.staged(folder).isEmpty)
        #expect(FileManager.default.fileExists(atPath: first.path) && FileManager.default.fileExists(atPath: zip.path))
    }

    // 进度只留最新一下。拷贝已经开工、主线程还没开始等的那一瞬，机器忙得把主线程挤下去，9 MB 的三下就合成最后一下，看不到中间的
    // （2026-12-23 量过：处理器占满时 150 回里 1 回）。这不算错，所以一遍遍拷，看到一回中间的就算过
    @MainActor @Test("拷到一半也报到几成，不是等拷完才动")
    func halfway() async throws {
        let (importer, _, heard, folder) = try Self.start()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = try Self.write(folder, "a.mp4")
        for _ in Patience() {  // 空等例外：每一圈都等一个文件拷完
            importer.add([file])
            await importer.running?.value
            if heard.messages.contains(where: { 0.01..<1 ~= $0["progress"] as? Double ?? 0 }) { return }
        }
        Issue.record("一次中间的进度都没报：\(Patience.ranOut)")
    }

    @MainActor @Test("老的 .doc：单独说那一句（几个也只说一回），不叫后台收；和别的收不了的混着各说各的")
    func oldDoc() async throws {
        let (importer, agent, heard, folder) = try Self.start()
        defer { try? FileManager.default.removeItem(at: folder) }
        let files = [try Self.write(folder, "a.DOC", bytes: 3), try Self.write(folder, "b.doc", bytes: 3), try Self.write(folder, "c.zip", bytes: 3)]
        importer.add(files)
        await importer.running?.value
        #expect(heard.added["hints"] as? [String] == ["老的 .doc 收不了"] && heard.added["unsupported"] as? [String] == ["c.zip"])
        #expect(agent.adds.isEmpty)
    }

    @MainActor @Test("点了「取消添加」：手上这个停下、后面的不做，后台没被叫过，暂存处不留东西")
    func cancelled() async throws {
        let (importer, agent, heard, folder) = try Self.start()
        defer { try? FileManager.default.removeItem(at: folder) }
        let files = [try Self.write(folder, "a.mp4"), try Self.write(folder, "b.mp4")]
        importer.add(files)
        importer.cancel()
        await importer.running?.value
        #expect(heard.added["cancelled"] as? Bool == true && heard.names("added").isEmpty)
        #expect(agent.adds.isEmpty && Self.staged(folder).isEmpty)
        // 取消过以后照样能再收
        importer.add([files[0]])
        await importer.running?.value
        #expect(heard.names("added") == ["a.mp4"] && heard.added["cancelled"] as? Bool == false)
    }

    @MainActor @Test("后台说不行的照原话说；后台没开说连不上，都不当收好了")
    func refused() async throws {
        let (importer, agent, heard, folder) = try Self.start()
        defer { try? FileManager.default.removeItem(at: folder) }
        agent.setAddReply { _ in (415, Data(#"{"error":"打不开这个文件，可能已损坏"}"#.utf8)) }
        let file = try Self.write(folder, "a.mp4", bytes: 10)
        importer.add([file])
        await importer.running?.value
        #expect((heard.added["failed"] as? [[String: Any]])?.first?["reason"] as? String == "打不开这个文件，可能已损坏")
        #expect(heard.names("added").isEmpty && Self.staged(folder).isEmpty)
        agent.setDown(true)
        importer.add([file])
        await importer.running?.value
        #expect((heard.added["failed"] as? [[String: Any]])?.first?["reason"] as? String == "无法连接后台")
    }

    @MainActor @Test("后台回的暂存处不像暂存处（空的、相对的、别的文件夹、绕出去的）：一个文件也不删，照连不上说")
    func staging() async throws {
        let (importer, agent, heard, folder) = try Self.start()
        defer { try? FileManager.default.removeItem(at: folder) }
        let other = folder.appending(path: "别的文件夹", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        let kept = try Self.write(other, "要紧的.mov", bytes: 10)
        let file = try Self.write(folder, "a.mp4", bytes: 10)
        for bad in ["", "缓存/添加中", other.path, folder.path, folder.appending(path: "缓存").path, other.path + "/缓存/添加中/.."] {
            agent.setKinds(.init(staging: bad, kinds: [.init(source: "video", label: "视频", name: "视频", extensions: ["mp4"])], hints: [:]))
            importer.add([file])
            await importer.running?.value
            #expect((heard.added["failed"] as? [[String: Any]])?.first?["reason"] as? String == "无法连接后台", "\(bad)")
            #expect(FileManager.default.fileExists(atPath: kept.path), "防：清掉了别处的文件（\(bad)）")
            #expect(FileManager.default.fileExists(atPath: file.path), "\(bad)")
        }
    }
}
