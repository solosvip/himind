import Foundation
import Shared
import Testing
import UniformTypeIdentifiers
@testable import Agent

// 拖进来的图片在资料库里（电脑上的文件第 02 张）：列表的小图、点开的详情、按画面搜。图全用代码现造。
// 防：小图没人做（图墙一片空）、缓存清掉以后再也出不来、点开什么都没有、按画面里有什么搜不到、单张菜单里出现能删掉原件的那一项。
@Suite struct LocalImagesTests {
    static func photo(_ width: Int, _ height: Int, orientation: Int? = nil) throws -> Data {
        try Data(contentsOf: try ImageReaderTests.make(width, height, .jpeg, orientation: orientation, in: try ImageReaderTests.folder()))
    }

    static func thumb(_ item: Int64, _ data: Data) -> String { "/v1/files/thumb/\(item)/1.webp?v=local-\(data.count)" }

    @Test("收一张竖拍的照片：进「图片」、原件一个字节不动、旁边写 内容.md；列表给转正后的宽高和小图地址")
    func add() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        #if os(macOS)
        let (data, width, height) = (try Self.photo(1600, 900, orientation: 6), 900, 1600)
        #else
        // 照片里记的方向只在 Mac 上查：Linux 上顶替系统读图的那份不认它，这里收一张不用转的，别的照查
        let (data, width, height) = (try Self.photo(1600, 900), 1600, 900)
        #endif
        let added = try await LocalFilesTests.added(agent, "照片 1.jpg", data)
        #expect(added.source == "image" && !added.existed)
        let folder = try await LocalFilesTests.folder(agent, of: added.id)
        #expect(folder.path.hasSuffix("收藏/图片/2026-11-10 照片 1"))
        #expect(try Data(contentsOf: folder.appending(path: "照片 1.jpg")) == data)
        #expect(try String(contentsOf: folder.appending(path: "内容.md"), encoding: .utf8).contains("画面: \(width) × \(height)"))
        let reply = try await agent.get(WindowAPI.items + "?source=image")
        let item = try #require(try WindowAPI.decoder.decode(WindowAPI.Page.self, from: reply.data).items.first)
        #expect(item.lead == "照片 1" && item.media.count == 1 && item.media.first?.width == width && item.media.first?.height == height)
        #expect(item.media.first?.thumb == "himind://files/thumb/\(added.id)/1.webp?v=local-\(data.count)")
    }

    @Test("小图取的时候才现做、存进缓存；整个缓存清掉以后再取照样有；版本对不上的不给")
    func thumbnail() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let data = try Self.photo(1600, 900)
        let added = try await LocalFilesTests.added(agent, "风景.jpg", data)
        let cached = agent.library.appending(path: "缓存/缩略图/\(added.id)/1.webp")
        #expect(!FileManager.default.fileExists(atPath: cached.path))
        let first = try await agent.get(Self.thumb(added.id, data))
        #expect(first.status == 200 && first.headers["content-type"] == "image/webp")
        #expect(try ImageReaderTests.size(first.data) == (640, 360))
        #expect(FileManager.default.fileExists(atPath: cached.path))
        try FileManager.default.removeItem(at: agent.library.appending(path: "缓存/缩略图"))
        #expect(try await agent.get(Self.thumb(added.id, data)).status == 200)
        #expect(try await agent.get("/v1/files/thumb/\(added.id)/1.webp?v=local-1").status == 404)
    }

    @Test("图片墙上格子大时要大一档的（2.webp）：一样是要到了才做、另存一份；没有第三档")
    func large() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let data = try Self.photo(2400, 1350)
        let added = try await LocalFilesTests.added(agent, "海报.jpg", data)
        let large = Self.thumb(added.id, data).replacingOccurrences(of: "/1.webp", with: "/2.webp")
        let reply = try await agent.get(large)
        #expect(reply.status == 200 && reply.headers["content-type"] == "image/webp")
        #expect(try ImageReaderTests.size(reply.data) == (1920, 1080))
        #expect(!FileManager.default.fileExists(atPath: agent.library.appending(path: "缓存/缩略图/\(added.id)/1.webp").path), "没要小的就不做")
        #expect(try ImageReaderTests.size(try await agent.get(Self.thumb(added.id, data)).data) == (640, 360))
        #expect(try await agent.get(large.replacingOccurrences(of: "/2.webp", with: "/3.webp")).status == 404)
    }

    @Test("动图：列表里带一句会动，别的图片不带")
    func moving() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        // 一格的 GIF，1 × 1
        let gif = try #require(Data(base64Encoded: "R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7"))
        let turning = try await LocalFilesTests.added(agent, "转圈.GIF", gif)
        let still = try await LocalFilesTests.added(agent, "静止.jpg", try Self.photo(800, 600))
        let page = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get(WindowAPI.items + "?source=image").data)
        #expect(page.items.first { $0.id == turning.id }?.media.first?.moving == true)
        #expect(page.items.first { $0.id == still.id }?.media.first?.moving == false)
    }

    @Test("点开是图文那一页：原文件一张、没有正文和文件名；原件读得出来")
    func detail() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let data = try Self.photo(800, 600)
        let added = try await LocalFilesTests.added(agent, "照片.jpg", data)
        let note = try JSONDecoder().decode(NoteAPI.Reply.self, from: try await agent.get(NoteAPI.path + "?id=\(added.id)").data)
        #expect(note.text.isEmpty && note.images.count == 1 && note.video == nil)
        let image = try #require(note.images.first)
        #expect(image.src == "himind://files/local/\(added.id)/original" && image.file == nil && image.state == .done)
        #expect(image.width == 800 && image.height == 600)
        let original = try await agent.get("/v1/files/local/\(added.id)/original")
        #expect(original.status == 200 && original.data == data && original.headers["content-type"] == "image/jpeg")
    }

    @Test("按画面搜得到：要算的段落里有原件那一张；命中处带列表里的小图")
    func search() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let data = try Self.photo(800, 600)
        let added = try await LocalFilesTests.added(agent, "照片.jpg", data)
        let folder = try await LocalFilesTests.folder(agent, of: added.id)
        let raw = try JSONValue.parse(Data(contentsOf: folder.appending(path: Library.rawDataFile)))
        let contents = try LocalFileAdapter().contents(raw, saved: Date(), timeZone: .current, annotations: Annotations())
        #expect(contents.passages.contains { $0.media == Contents.Media(kind: .image, path: "照片.jpg") })
        let place = try await agent.agent.library.semanticHitPlace(item: added.id, media: .init(kind: .image, path: "照片.jpg"))
        #expect(place.tile == 0 && place.thumb == "himind://files/thumb/\(added.id)/1.webp?v=local-\(data.count)")
    }
}

extension DownloadTests {
    @Test("整个缓存清掉以后先看到的是本机图片：下载的那些缩略图照样记着要重做") func cacheClearedThenLocalThumbnail() async throws {
        let (agent, images) = try await start()
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [tweet("100", [photo(images.url("/photo/1600x900.jpg"))])]))
        await agent.downloaded()
        let data = try LocalImagesTests.photo(800, 600)
        let added = try await LocalFilesTests.added(agent, "照片.jpg", data)
        try FileManager.default.removeItem(at: agent.library.appending(path: "缓存/缩略图"))
        #expect(try await agent.get(LocalImagesTests.thumb(added.id, data)).status == 200)
        agent.stop(keepLibrary: true)
        let again = try await TestAgent.start(library: agent.library)
        defer { stop(again, images) }
        // 开后台以后过一小会儿才去补做，等到它出来
        let redone = thumbnail(again, item: 1, "1.webp").path
        try await waitUntil { FileManager.default.fileExists(atPath: redone) }
        #expect(FileManager.default.fileExists(atPath: redone))
    }
}
