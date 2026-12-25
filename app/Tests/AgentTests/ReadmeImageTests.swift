import Foundation
import ImageIO
import Shared
import Testing
import UniformTypeIdentifiers
@testable import Agent

/// 说明书里的图存到本机（GitHub这条线第 18 张）：不看「下载媒体」的总开关，矢量图原样存、动图存了还会动。项目和图全是编的。
@Suite struct ReadmeImageTests {
    typealias G = FakeGitHub

    static let vector = Data("""
        <?xml version="1.0"?><!-- 编的 -->
        <svg xmlns="http://www.w3.org/2000/svg" width="40" height="20"><rect width="40" height="20"/></svg>
        """.utf8)

    /// 说明书里三张：普通的、矢量的、地址像矢量图其实回了一张网页的
    private func project(_ images: FakeImageServer) -> JSONValue {
        images.put("/docs/flow.svg", Self.vector, type: "image/svg+xml")
        images.put("/docs/login.svg", Data("<!doctype html><html><body><svg></svg>请先登录</body></html>".utf8), type: "text/html")
        let pictures = ["/photo/640x360.jpg", "/docs/flow.svg", "/docs/login.svg"].map { "<p><img src=\"\(images.url($0))\"/></p>" }
        return G.project(readme: G.readme("<p>开灯的样子</p>" + pictures.joined()), without: ["cover"])
    }

    private func files(_ agent: TestAgent) throws -> [String] {
        try agent.rows("SELECT name, state FROM files ORDER BY name").map { ($0[0].text ?? "") + " " + ($0[1].text ?? "") }
    }

    @Test("总开关关着也存；矢量图原样存成 .svg，窗口照矢量图读；拿到的是网页就不存；关掉 GitHub 那一格以后不再下") func stores() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", G.collect(raw: project(images)))
        await agent.downloaded()
        #expect(try files(agent) == ["1.webp done", "2.svg done", "3.svg failed"])
        let folder = try #require(try agent.items().first?["folder"]?.text)
        #expect(try Data(contentsOf: agent.library.appending(path: "\(folder)/图片/2.svg")) == Self.vector)
        let text = try agent.contents(folder)
        #expect(text.contains("](图片/2.svg)") && text.contains("](\(images.url("/docs/login.svg")))"), "没存成的照旧从原网站看：\(text)")

        let address = try #require(ListImage(path: "/item/1/2.svg"))
        #expect(address.contentType == "image/svg+xml")
        let shown = try await agent.get(address.requestPath)
        #expect(shown.status == 200 && shown.data == Self.vector)

        var off = try await agent.agent.library.mediaDownload()
        off.images.removeAll { $0 == Source.github.id }
        try await agent.agent.library.setMediaDownload(off)
        let other = G.project(name: "desk-fan", id: "900100201", readme: G.readme("<p><img src=\"\(images.url("/photo/300x200.jpg"))\"/></p>"),
                              extra: ["cover": .string(images.url("/photo/1280x640.jpg"))])
        _ = try await agent.post("/v1/collect", G.collect(id: "900100201", raw: other))
        await agent.downloaded()
        let second = try agent.rows("SELECT listed, state FROM files WHERE item_id = 2 ORDER BY listed").map { [$0[0], $0[1]] }
        #expect(second == [[.integer(0), .text("remote")], [.integer(1), .text("done")]], "封面照下，说明书里的只记地址")
    }

    @Test("以前存的：开后台时把矢量图的名字改对、排进慢慢下，只排一回；不要 GitHub 图片的不排", arguments: [true, false])
    func catchesUp(wanted: Bool) async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let old = try await TestAgent.start(downloadMedia: false)
        await old.agent.oldCovers.value
        if !wanted { try await old.agent.library.setMediaDownload(.init(enabled: false, sources: [])) }
        _ = try await old.post("/v1/collect", G.collect(raw: project(images)))
        await old.downloaded()
        try old.sql("DELETE FROM settings WHERE key = 'github_readme_images'")
        try old.sql("UPDATE files SET state = 'remote', error = NULL, name = replace(name, '.svg', '.webp')")
        old.stop(keepLibrary: true)

        let agent = try await TestAgent.start(library: old.library)
        await agent.agent.oldCovers.value
        await agent.backfilled()
        #expect(try files(agent) == (wanted ? ["1.webp done", "2.svg done", "3.svg failed"] : ["1.webp remote", "2.webp remote", "3.webp remote"]))
        let folder = try #require(try agent.items().first?["folder"]?.text)
        #expect(try agent.contents(folder).contains("](图片/2.svg)") == wanted)
        try agent.sql("UPDATE files SET state = 'remote' WHERE name = '1.webp'")
        agent.stop(keepLibrary: true)

        let again = try await TestAgent.start(library: agent.library)
        defer { again.stop() }
        await again.agent.oldCovers.value
        await again.backfilled()
        #expect(try files(again).first == "1.webp remote", "用户删掉已下载的以后，重开不会又下回来")
    }

    @Test("排到一半用户去掉了 GitHub 的勾：不排（防：刚说不要，几百张图照样下回来）") func changedMind() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        await agent.agent.oldCovers.value
        try agent.sql("DELETE FROM settings WHERE key = 'github_readme_images'")
        let library = agent.agent.library
        #expect(try await library.wantsReadmeImages())
        try await library.setMediaDownload(.init(enabled: false, sources: []))
        _ = try await agent.post("/v1/collect", G.collect(raw: project(images)))
        await agent.downloaded()
        try await library.queueReadmeImages()
        #expect(try files(agent).suffix(2) == ["2.svg remote", "3.svg remote"], "头一张当了封面，照存")
    }

    @Test("矢量图照地址认，内容也要真是；按画面搜的里面没有矢量图和头像") func tells() throws {
        #expect(VectorPicture.named("https://a.example/x/Flow.SVG?raw=true") && !VectorPicture.named("https://a.example/svg/flow.png"))
        #expect(VectorPicture.isOne(Self.vector) && VectorPicture.isOne(Data("\u{FEFF}\n<svg viewBox='0 0 1 1'/>".utf8)))
        #expect(!VectorPicture.isOne(Data("<!DOCTYPE html><html><svg/></html>".utf8)) && !VectorPicture.isOne(Data("说一说 <svg>".utf8)))
        let plain = NumberedImages(), vectors = NumberedImages(vectors: true)
        let addresses = ["https://a.example/1.png", "https://a.example/2.svg", "https://a.example/1.png"]
        #expect(addresses.map(plain.name) == ["1.webp", "2.webp", "1.webp"] && addresses.map(vectors.name) == ["1.webp", "2.svg", "1.webp"])

        let readme = ["https://img.example.com/shot.png", "https://img.example.com/flow.svg", "https://avatars.githubusercontent.com/u/1"]
            .map { "<p><img src=\"\($0)\"/></p>" }.joined()
        let project = try GitHubProject(G.project(readme: G.readme(readme), without: ["cover"]))
        let contents = try GitHubContents.render(project, saved: Date(timeIntervalSince1970: 0), timeZone: .gmt)
        #expect(contents.files.map(\.name) == ["1.webp", "2.svg", "3.webp"])
        #expect(contents.passages.compactMap { $0.media?.path } == ["图片/1.webp"])
    }

    // Linux 上的替身只读得到动图的第一帧
    #if os(macOS)
    /// 编一张动图，每帧一个颜色；waits 是每帧停几秒
    private func animation(_ type: UTType, _ size: (Int, Int), waits: [Double]) throws -> Data {
        let data = NSMutableData()
        let made = try #require(CGImageDestinationCreateWithData(data, type.identifier as CFString, waits.count, nil))
        let isGIF = type == .gif
        let place = isGIF ? kCGImagePropertyGIFDictionary : kCGImagePropertyPNGDictionary
        CGImageDestinationSetProperties(made, [place: [isGIF ? kCGImagePropertyGIFLoopCount : kCGImagePropertyAPNGLoopCount: 0]] as CFDictionary)
        for (index, wait) in waits.enumerated() {
            let color = [FakeImageServer.colors["red"]!, FakeImageServer.colors["green"]!, FakeImageServer.colors["blue"]!][index % 3]
            let picture = try #require(FakeImageServer.solid(color, size.0, size.1, .png))
            let source = try #require(CGImageSourceCreateWithData(picture as CFData, nil))
            let delay = isGIF ? kCGImagePropertyGIFDelayTime : kCGImagePropertyAPNGDelayTime
            CGImageDestinationAddImageFromSource(made, source, 0, [place: [delay: wait]] as CFDictionary)
        }
        #expect(CGImageDestinationFinalize(made))
        return data as Data
    }

    /// 每一帧停几毫秒，和头一帧、最后一帧中间那个点的颜色
    private func frames(_ webp: Data) throws -> (waits: [Int], first: String, last: String, width: Int) {
        let source = try #require(CGImageSourceCreateWithData(webp as CFData, nil))
        let waits = (0..<CGImageSourceGetCount(source)).map { index -> Int in
            let about = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            let own = about?[kCGImagePropertyWebPDictionary] as? [CFString: Any]
            return Int(((own?[kCGImagePropertyWebPUnclampedDelayTime] as? Double ?? 0) * 1000).rounded())
        }
        func color(_ index: Int) throws -> String {
            let image = try #require(CGImageSourceCreateImageAtIndex(source, index, nil))
            let pixels = try ImageCoder.pixels(of: image, width: 1, height: 1)
            return pixels[0] > 150 ? "红" : pixels[1] > 150 ? "绿" : pixels[2] > 150 ? "蓝" : "\(pixels)"
        }
        return (waits, try color(0), try color(waits.count - 1), try #require(CGImageSourceCreateImageAtIndex(source, 0, nil)).width)
    }

    @Test("动图存了还会动：帧数、每帧停多久照原来的，写 0 的照浏览器算十分之一秒；太宽的缩一缩；不会动的照旧存一张", arguments: [UTType.gif, .png])
    func moves(type: UTType) throws {
        let moving = try animation(type, (40, 20), waits: [0, 0.2, 0.3])
        let stored = try ImageCoder.webp(moving, quality: 80, thumbnail: true, moves: true)
        let got = try frames(stored.file)
        #expect(got.waits == [100, 200, 300] && got.first == "红" && got.last == "蓝" && got.width == 40, "\(got)")
        let small = try #require(stored.thumbnail), still = try ImageCoder.webp(moving, quality: 80, thumbnail: false).file
        #expect(!ImageCoder.isMoving(small) && !ImageCoder.isMoving(still), "缩略图和头像都不动")
        #expect(try ImageCoder.moving(stored.file, quality: 80) == stored.file, "本来就是会动的 WebP：原样留着")

        let wide = try ImageCoder.webp(try animation(type, (2400, 100), waits: [0.1, 0.1]), quality: 80, thumbnail: false, moves: true)
        #expect(try frames(wide.file).width == ImageCoder.movingWidth)
        let one = try animation(type, (40, 20), waits: [0.1])
        let kept = try ImageCoder.webp(one, quality: 80, thumbnail: false, moves: true).file
        #expect(!ImageCoder.isMoving(one) && !ImageCoder.isMoving(kept))
    }

    @Test("说明书里的动图下到本机还会动") func storesMoving() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        images.put("/docs/demo.gif", try animation(.gif, (60, 40), waits: [0.1, 0.1, 0.1]), type: "image/gif")
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        let raw = G.project(readme: G.readme("<p><img src=\"\(images.url("/docs/demo.gif"))\"/></p>"), without: ["cover"])
        _ = try await agent.post("/v1/collect", G.collect(raw: raw))
        await agent.downloaded()
        let folder = try #require(try agent.items().first?["folder"]?.text)
        #expect(ImageCoder.isMoving(try Data(contentsOf: agent.library.appending(path: "\(folder)/图片/1.webp"))))
    }
    #endif
}
