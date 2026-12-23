import Foundation
import Shared
import Testing
@testable import Agent

// 电脑上的文件收进资料库（第 01 张）：外框把文件拷到暂存处以后，后台认重复、挪进「收藏/视频/日期 文件名/」、写 内容.md、列表和详情给得出。
// 防：同一份拖两回存两份、在废纸篓里的收不回来、资料库里那份丢了还说已添加、没拷全的当整份收了、给个绕出去的路径就把别处的文件挪走、
// 建到一半后台没了留个半截文件夹、放不了的格式当坏文件拒收、原文件叫 内容.md 时被 himind 自己那份盖掉。
@Suite struct LocalFilesTests {
    /// 2 秒、64×48 的小视频（现造）
    private static func clip() async throws -> Data { try await FakeImageServer.makeClip(frames: 20) }

    /// 照外框的做法：拷到暂存处的一个单独文件夹里，回它在暂存处里的写法
    static func stage(_ agent: TestAgent, _ name: String, _ data: Data) throws -> String {
        let token = UUID().uuidString
        let folder = agent.agent.library.staging.appending(path: token)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: folder.appending(path: name))
        return token + "/" + name
    }

    static func add(_ agent: TestAgent, _ staged: String, bytes: Int, origin: String? = nil) async throws -> TestAgent.Reply {
        let body = try JSONEncoder().encode(LocalFilesAPI.Add(staged: staged, bytes: Int64(bytes)))
        return try await agent.send("POST", LocalFilesAPI.add, body: body, origin: origin)
    }

    static func added(_ agent: TestAgent, _ name: String, _ data: Data) async throws -> LocalFilesAPI.Added {
        let reply = try await add(agent, try stage(agent, name, data), bytes: data.count)
        #expect(reply.status == 200, "\(reply.body)")
        return try JSONDecoder().decode(LocalFilesAPI.Added.self, from: reply.data)
    }

    private static func items(_ agent: TestAgent) async throws -> [WindowAPI.Item] {
        let reply = try await agent.get(WindowAPI.items + "?source=video")
        return try WindowAPI.decoder.decode(WindowAPI.Page.self, from: reply.data).items
    }

    static func folder(_ agent: TestAgent, of item: Int64) async throws -> URL {
        let reply = try await agent.get(ContentPaths.path + "?ids=\(item)")
        let paths = try WindowAPI.decoder.decode(ContentPaths.Paths.self, from: reply.data).paths
        return URL(filePath: try #require(paths.first).path).deletingLastPathComponent()
    }

    @Test("现在能收哪几种、暂存处在资料库的缓存里")
    func kinds() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let reply = try await agent.get(LocalFilesAPI.kinds)
        let kinds = try JSONDecoder().decode(LocalFilesAPI.Kinds.self, from: reply.data)
        #expect(kinds.kinds.map(\.source) == ["video", "image", "file", "file", "file", "file"])
        #expect(kinds.kinds.map(\.label) == ["视频", "图片", "文件", "文件", "文件", "文件"] && kinds.kinds.map(\.name) == ["视频", "图片", "PDF", "MD", "Word", "TXT"])
        #expect(kinds.kinds.first?.extensions.contains("mov") == true)
        #expect(kinds.staging.hasPrefix(agent.library.appending(path: "缓存/添加中").path))
    }

    @Test("收一个视频：挪进「收藏/视频/日期 文件名/」、原名不改，旁边写 内容.md；列表写类型、大小、时长，详情给本机的地址、按段读得出来")
    func video() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let data = try await Self.clip()
        let added = try await Self.added(agent, "旅行 vlog.mp4", data)
        #expect(added.source == "video" && !added.existed)
        let folder = try await Self.folder(agent, of: added.id)
        #expect(folder.path.hasSuffix("收藏/视频/2026-11-10 旅行 vlog"))
        #expect(try Data(contentsOf: folder.appending(path: "旅行 vlog.mp4")) == data)
        let text = try String(contentsOf: folder.appending(path: "内容.md"), encoding: .utf8)
        #expect(text.contains("来源: 电脑上的文件") && text.contains("文件: \"旅行 vlog.mp4\"") && text.contains("时长: 0:02"))
        #expect(text.contains("画面: 64 × 48") && text.contains("[旅行 vlog.mp4](<旅行 vlog.mp4>)"))
        let item = try #require(try await Self.items(agent).first)
        #expect(item.lead == "旅行 vlog" && item.authorName.isEmpty && item.duration == "0:02")
        #expect(item.file == .init(name: "旅行 vlog.mp4", ext: "MP4", size: LocalFileRecord.sizeText(Int64(data.count))))
        let detail = try JSONDecoder().decode(MediaDetail.Video.self, from: try await agent.get(MediaDetail.path + "?id=\(added.id)").data)
        #expect(detail.play == "himind://files/local/\(added.id)/original" && detail.ratio == .init(width: 64, height: 48))
        // 列表那一行和样例一样的几项、一样的写法（网页那边照同一份读，app/Tests/Samples/WindowMessages.json）
        let sample = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../Samples/WindowMessages.json").standardizedFileURL
        let expected = try #require((try JSONSerialization.jsonObject(with: Data(contentsOf: sample)) as? [String: Any])?["localVideoItem"] as? [String: Any])
        let body = try await agent.get(WindowAPI.items + "?source=video").data
        let row = try #require(((try JSONSerialization.jsonObject(with: body) as? [String: Any])?["items"] as? [[String: Any]])?.first)
        #expect(Set(row.keys) == Set(expected.keys))
        #expect(Set((row["file"] as? [String: Any] ?? [:]).keys) == ["ext", "name", "size"])

        let whole = try await agent.get("/v1/files/local/\(added.id)/original")
        #expect(whole.status == 200 && whole.data == data && whole.headers["content-type"] == "video/mp4")
        #expect(try await agent.get("/v1/files/local/999/original").status == 404)
    }

    @Test("同一份再拖一回（改了名也算）：不存第二份、回原来那一条；在废纸篓里的放回来；资料库里那份丢了的用这次的补上")
    func duplicate() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let data = try await Self.clip()
        let first = try await Self.added(agent, "a.mp4", data)
        // 一样大、内容不一样的另算一份
        var changed = data
        changed[changed.count - 1] ^= 1
        #expect(try await Self.added(agent, "b.mp4", changed).existed == false)
        let again = try await Self.added(agent, "改过名字.mp4", data)
        #expect(again == LocalFilesAPI.Added(id: first.id, source: "video", existed: true))
        #expect(try await Self.items(agent).count == 2)

        #expect(try await agent.post(TrashAPI.trash, .object(["ids": .array([.int(first.id)]), "trashed": .bool(true)]), origin: nil).status == 200)
        #expect(try await Self.added(agent, "a.mp4", data).id == first.id)
        #expect(try await Self.items(agent).count == 2)

        let stored = try await Self.folder(agent, of: first.id).appending(path: "a.mp4")
        try FileManager.default.removeItem(at: stored)
        #expect(try await Self.added(agent, "a.mp4", data).existed)
        #expect(try Data(contentsOf: stored) == data)
    }

    @Test("苹果系统放不了的格式照收，写明放不了，详情不给播放地址")
    func unplayable() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let added = try await Self.added(agent, "老电影.mkv", Data("不是苹果认得的容器".utf8))
        let folder = try await Self.folder(agent, of: added.id)
        #expect(try String(contentsOf: folder.appending(path: "内容.md"), encoding: .utf8).contains(VideoFileReader.cannotPlay))
        let detail = try JSONDecoder().decode(MediaDetail.Video.self, from: try await agent.get(MediaDetail.path + "?id=\(added.id)").data)
        #expect(detail.play.isEmpty && detail.ratio == nil)
        #expect(try await Self.items(agent).first?.duration == nil)
    }

    @Test("收不了的类型、没拷全的、绕出暂存处的、网页和插件来的：都不收，资料库里什么也不多")
    func refused() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let zip = try Self.stage(agent, "素材.zip", Data("zip".utf8))
        #expect(try await Self.add(agent, zip, bytes: 3).status == 415)
        // 老的 .doc 说怎么办
        let doc = try await Self.add(agent, try Self.stage(agent, "合同.DOC", Data("doc".utf8)), bytes: 3)
        #expect(doc.status == 415 && doc.body["error"].string == "不支持旧版 .doc 格式，请用 Word 另存为 .docx 后重新添加")
        let half = try Self.stage(agent, "半截.mp4", Data("123".utf8))
        #expect(try await Self.add(agent, half, bytes: 9).status == 409)
        try Data("外面的".utf8).write(to: agent.library.appending(path: "缓存/外面.mp4"))
        for outside in ["../外面.mp4", "x/../../外面.mp4", "/etc/hosts", "外面.mp4"] {
            #expect(try await Self.add(agent, outside, bytes: 9).status == 400, "\(outside)")
        }
        let link = try Self.stage(agent, "真的.mp4", Data("1".utf8))
        let linked = agent.agent.library.staging.appending(path: link).deletingLastPathComponent().appending(path: "链接.mp4")
        try FileManager.default.createSymbolicLink(at: linked, withDestinationURL: agent.library.appending(path: "缓存/外面.mp4"))
        #expect(try await Self.add(agent, link.replacingOccurrences(of: "真的.mp4", with: "链接.mp4"), bytes: 9).status == 409)
        #expect(try await Self.add(agent, link, bytes: 1, origin: TestAgent.pluginOrigin).status == 403)
        #expect(try await Self.items(agent).isEmpty)
        #expect((try? FileManager.default.contentsOfDirectory(atPath: agent.library.appending(path: "收藏/视频").path)) ?? [] == [])
    }

    @Test("建到一半后台没了：下次开后台把那个文件夹删掉；记进了核心库的不动")
    func unfinished() async throws {
        let agent = try await TestAgent.start()
        let data = try await Self.clip()
        let kept = try await Self.added(agent, "收好的.mp4", data)
        let keptFolder = try await Self.folder(agent, of: kept.id)
        let half = "收藏/视频/2026-11-10 半截"
        try FileManager.default.createDirectory(at: agent.library.appending(path: half), withIntermediateDirectories: true)
        try Data("半".utf8).write(to: agent.library.appending(path: half + "/半截.mp4"))
        agent.stop(keepLibrary: true)
        // 后台没了以前记着「在建哪个」
        let core = agent.library.appending(path: "数据库/\(CoreDatabase.fileName)").path
        try CoreDatabase(path: core).setSetting("local_file_adding", half)
        let again = try await TestAgent.start(library: agent.library)
        defer { again.stop() }
        #expect(!FileManager.default.fileExists(atPath: agent.library.appending(path: half).path))
        #expect(FileManager.default.fileExists(atPath: keptFolder.appending(path: "收好的.mp4").path))
    }

    @Test("原文件叫 内容.md、原版.html、点开头的，换个名字放，不和 himind 自己那几份撞上")
    func names() {
        #expect(Library.storedName("内容.md") == "原件 内容.md")
        #expect(Library.storedName("内容.MD") == "原件 内容.MD")
        #expect(Library.storedName("原版.html") == "原件 原版.html")
        #expect(Library.storedName(".隐藏.mp4") == "原件 隐藏.mp4")
        #expect(Library.storedName("旅行.mp4") == "旅行.mp4")
    }
}
