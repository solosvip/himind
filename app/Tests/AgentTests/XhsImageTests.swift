import Foundation
import Shared
import Testing
@testable import Agent

// 小红书的图片照设置「下载媒体」下到资料库（小红书这条线第 03 张）：勾着的存的时候下，没勾的只记原图地址、看的时候去取；
// 补下载、单独下一张、删掉已下载的、导出和推文、公众号一样。原图从检查自己的假图片服务取（FakeXhs.sources）。
// 防：勾了不下、没勾偷偷下；内容.md、图文详情还指原网站，或者指一张不在的本地图；删了的重新抓取又下回来；导出拿不到图。
@Suite struct XhsImageTests {
    typealias F = FakeXhs
    static let fileIds = ["photo/1080x1440", "photo/900x1200"]
    static let folder = XhsCollectTests.folder

    static func start(_ images: FakeImageServer) async throws -> TestAgent {
        try await TestAgent.start(downloadMedia: false, sources: F.sources(imageHost: images.url("/")))
    }

    static func save(_ agent: TestAgent, _ action: String = "save") async throws -> Int64 {
        #expect(try await agent.post("/v1/collect", F.collect(action, raw: F.note(images: fileIds.map { F.image($0) }))).status == 200)
        await agent.downloaded()
        return try #require(try agent.rows("SELECT id FROM items").first?.first?.integer)
    }

    @Test("勾着小红书的图片：存的时候下到资料库，内容.md、图文详情、卡片墙的封面都指本机那一份")
    func downloads() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await Self.start(images)
        defer { agent.stop() }
        try await agent.agent.library.setMediaDownload(.init(enabled: true, sources: [Source.xhs.id]))
        let id = try await Self.save(agent)
        #expect(Self.fileIds.map { images.requests("/" + $0) } == [1, 1])
        #expect(try files(agent, id) == ["1.webp done", "2.webp done"])
        for path in ["图片/1.webp", "图片/2.webp"] { #expect(exists(agent, path), "\(path)") }
        let text = try agent.contents(Self.folder)
        #expect(text.contains("![](图片/1.webp)\n![](图片/2.webp)") && !text.contains("127.0.0.1"), "内容.md 指本地")
        #expect(try await sources(agent, id) == ["himind://files/item/\(id)/1.webp", "himind://files/item/\(id)/2.webp"])
        let list = try #require(String(data: try await agent.get("/v1/items?source=xhs&limit=10").data, encoding: .utf8))
        #expect(!list.contains(images.url("/photo/")), "卡片墙的封面也是本机那一份：\(list)")
    }

    @Test("没勾：只记原图地址、不去取；单独下一张、补下载以后在本机；删掉已下载的改回原图地址，重新抓取也不自己下回来")
    func onDemand() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await Self.start(images)
        defer { agent.stop() }
        let id = try await Self.save(agent)
        let originals = Self.fileIds.map { images.url("/" + $0) }
        #expect(Self.fileIds.map { images.requests("/" + $0) } == [0, 0], "没勾不去取")
        #expect(try files(agent, id) == ["1.webp remote", "2.webp remote"])
        #expect(try agent.contents(Self.folder).contains("![](\(originals[0]))\n![](\(originals[1]))"))
        #expect(try await sources(agent, id) == originals)

        // 看大图、详情里单独下这一张
        #expect(try await post(agent, MediaAPI.download, id, file: "2.webp").status == 200)
        await agent.downloaded()
        #expect(try files(agent, id) == ["1.webp remote", "2.webp done"])
        #expect(try agent.contents(Self.folder).contains("![](\(originals[0]))\n![](图片/2.webp)"))
        // 详情「⋯」、几条一起的下载
        #expect(try await post(agent, MediaAPI.download, id).status == 200)
        await agent.downloaded()
        #expect(try files(agent, id) == ["1.webp done", "2.webp done"])
        #expect(Self.fileIds.map { images.requests("/" + $0) } == [1, 1], "下过的那张不再下")
        #expect(try await sources(agent, id) == ["himind://files/item/\(id)/1.webp", "himind://files/item/\(id)/2.webp"])

        let removed = try WindowAPI.decoder.decode(Undoable<MediaAPI.Removed>.self, from: try await post(agent, MediaAPI.remove, id).data)
        #expect(removed.value.files == 2 && removed.value.bytes > 0)
        #expect(try files(agent, id) == ["1.webp remote", "2.webp remote"])
        for path in ["图片/1.webp", "图片/2.webp"] { #expect(!exists(agent, path), "\(path)") }
        #expect(try agent.contents(Self.folder).contains("![](\(originals[0]))\n![](\(originals[1]))"), "内容.md 指回原图地址")
        #expect(try await sources(agent, id) == originals)

        _ = try await Self.save(agent, "refresh")
        #expect(try files(agent, id) == ["1.webp remote", "2.webp remote"], "防：删了的，重新抓取又自己下回来")
        #expect(Self.fileIds.map { images.requests("/" + $0) } == [1, 1])
    }

    @Test("导出成 MD：没下的图从原图地址取进 图片/，MD 里写本地路径；资料库不动")
    func export() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await Self.start(images)
        defer { agent.stop() }
        let id = try await Self.save(agent)
        let out = TestTemp.root.appending(path: "himind-xhs-export-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: out) }
        _ = try await agent.agent.exporter.start(ExportAPI.Request(ids: [id], format: .markdown, folder: out.path))
        await agent.agent.exporter.idle()
        let state = await agent.agent.exporter.state()
        #expect(state.phase == .done && state.done == 1 && state.missing == 0 && state.failures.isEmpty, "\(state)")
        let name = URL(filePath: Self.folder).lastPathComponent
        let text = try String(contentsOf: out.appending(path: name).appending(path: "\(name).md"), encoding: .utf8)
        #expect(text.hasPrefix("---\n来源: 小红书\n") && text.contains("![](图片/1.webp)\n![](图片/2.webp)"))
        let exported = try FileManager.default.contentsOfDirectory(atPath: out.appending(path: name).appending(path: "图片").path).sorted()
        #expect(exported == ["1.webp", "2.webp"])
        #expect(try files(agent, id) == ["1.webp remote", "2.webp remote"], "导出不写资料库")
    }

    // MARK: - 小工具

    /// 「1.webp done」：文件名、状态
    private func files(_ agent: TestAgent, _ item: Int64) throws -> [String] {
        try agent.rows("SELECT name || ' ' || state FROM files WHERE item_id = \(item) ORDER BY CAST(name AS INTEGER)").compactMap { $0[0].text }
    }

    private func exists(_ agent: TestAgent, _ path: String) -> Bool {
        FileManager.default.fileExists(atPath: agent.library.appending(path: Self.folder).appending(path: path).path)
    }

    /// 图文详情里一张张图的地址（本机那一份去掉后面防缓存的版本号）
    private func sources(_ agent: TestAgent, _ id: Int64) async throws -> [String] {
        let note = try NoteAPI.Reply.decoded(try await agent.get("\(NoteAPI.path)?id=\(id)").data)
        return note.images.compactMap { $0.src.split(separator: "?").first.map(String.init) }
    }

    private func post(_ agent: TestAgent, _ path: String, _ id: Int64, file: String? = nil) async throws -> TestAgent.Reply {
        let body = "{\"ids\": [\(id)]\(file.map { ", \"file\": \"\($0)\"" } ?? "")}"
        return try await agent.send("POST", path, body: Data(body.utf8), origin: nil)
    }
}
