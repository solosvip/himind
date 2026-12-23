import Foundation
import ImageIO
import Shared
import Testing
@testable import Agent

// 看大图里存只记了原地址的图和动图（Shared 的 OriginalAPI，待定第 42 张）：后台只下自己记着的地址，下回来转好交给外框，资料库一个字节不动。
@Suite struct OriginalRoutesTests {
    private struct Answer {
        let status: Int
        let body: Data
        let type: String?
        var error: String? { (try? JSONValue.parse(body))?["error"].string }
    }

    private func ask(_ agent: TestAgent, _ src: String, origin: String? = nil) async throws -> Answer {
        var request = URLRequest(url: URL(string: "http://127.0.0.1:\(agent.agent.port)\(OriginalAPI.path)")!)
        request.httpMethod = "POST"
        request.httpBody = try JSONEncoder().encode(OriginalAPI.Request(src: src))
        if let origin { request.setValue(origin, forHTTPHeaderField: "Origin") }
        let (data, response) = try await TestHTTP.session.data(for: request)
        let http = try #require(response as? HTTPURLResponse)
        return Answer(status: http.statusCode, body: data, type: http.value(forHTTPHeaderField: "Content-Type"))
    }

    @Test("只记了原地址的图：下原尺寸那张、转成 WebP 回过来（和资料库里的同一种）；动图原样回 MP4；资料库里还是只记地址、什么都没多") func downloads() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        let photo = images.url("/photo/1600x900.jpg"), clip = images.url("/clip.mp4")
        let tweet = ListFixtures.tweet("100", media: [ListFixtures.photo(photo, width: 1600, height: 900), ListFixtures.gif(clip, width: 320, height: 180)])
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [tweet]))
        await agent.downloaded()
        #expect(try agent.rows("SELECT state FROM files ORDER BY name") == [[.text("remote")], [.text("remote")]])
        let folder = try #require(try agent.items().first?["folder"]?.text)
        let before = try FileManager.default.subpathsOfDirectory(atPath: agent.library.appending(path: folder).path).sorted()

        let image = try await ask(agent, photo)
        #expect(image.status == 200 && image.type == "image/webp")
        #expect(image.body.prefix(4) == Data("RIFF".utf8) && image.body.dropFirst(8).prefix(4) == Data("WEBP".utf8))
        // 防：存出来是缩略图（原尺寸 1600×900）
        let source = try #require(CGImageSourceCreateWithData(image.body as CFData, nil))
        let size = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        #expect(size[kCGImagePropertyPixelWidth] as? Int == 1600 && size[kCGImagePropertyPixelHeight] as? Int == 900)

        let gif = try await ask(agent, clip)
        #expect(gif.status == 200 && gif.type == "video/mp4" && gif.body.dropFirst(4).prefix(4) == Data("ftyp".utf8))

        // 防：存一张图顺手把它下进了资料库、改了「只记地址」
        #expect(try agent.rows("SELECT state FROM files ORDER BY name") == [[.text("remote")], [.text("remote")]])
        #expect(try FileManager.default.subpathsOfDirectory(atPath: agent.library.appending(path: folder).path).sorted() == before)
    }

    @Test("只下记着的地址：不是哪条收藏里的图、带 Origin 的不理；原网站说没有了、连不上都说「原图已无法访问」") func refuses() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        let missing = images.url("/missing.jpg"), offline = "http://127.0.0.1:9/offline.jpg"
        let tweet = ListFixtures.tweet("100", media: [ListFixtures.photo(missing, width: 640, height: 480), ListFixtures.photo(offline, width: 640, height: 480)])
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [tweet]))
        await agent.downloaded()

        // 防：网页里混进来的脚本借后台去下任意地址
        let stranger = try await ask(agent, images.url("/photo/40x40.png"))
        #expect(stranger.status == 404 && stranger.error == "收藏中没有此图片")
        #expect(images.requests("/photo/40x40.png") == 0)
        #expect(try await ask(agent, missing, origin: "chrome-extension://abc").status == 403)

        let gone = try await ask(agent, missing)
        #expect(gone.status == 410 && gone.error == OriginalAPI.unavailable)
        let down = try await ask(agent, offline)
        #expect(down.status == 502 && down.error == OriginalAPI.unavailable)
    }
}
